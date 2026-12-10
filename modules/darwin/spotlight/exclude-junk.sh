# Keep generated junk out of Spotlight (and so out of Raycast and Finder
# search, which read Spotlight's index) and out of Time Machine.
#
# Usage: spotlight-exclude-junk <home> [--dry-run]
#
# Why the Privacy list: on macOS 26 a `.metadata_never_index` file inside a
# folder and the UF_HIDDEN flag are both ignored. Only a dot-prefixed name, a
# `.noindex` suffix, or the Search Privacy list keep a folder out, and we can't
# rename node_modules. The list lives in a root-owned plist that mds reads at
# start, so new entries apply after the next restart.
#
# Hidden folders (~/.claude, .venv, .git, ~/.cache) are already skipped by
# Spotlight and are not scanned.

home=${1:?usage: spotlight-exclude-junk <home> [--dry-run]}
dry_run=false
[[ ${2:-} == --dry-run ]] && dry_run=true

plist=/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist
state_dir=/var/db/spotlight-exclude-junk
state=$state_dir/managed
# A folder with fewer files than this is not worth a Privacy list entry.
min_files=${SPOTLIGHT_JUNK_MIN_FILES:-200}

# Folders that are junk wherever they are, whatever their size. Spotlight
# already skips the dot folders; they are listed for Time Machine.
fixed=(
  "$home/Library/Caches"
  "$home/Library/pnpm"
  "$home/Library/Application Support/Claude"
  "$home/Library/Application Support/Codex"
  "$home/Library/Application Support/Cursor"
  "$home/Library/Application Support/Antigravity"
  "$home/go/pkg/mod"
  "$home/Backups"
  "$home/.claude"
  "$home/.codex"
  "$home/.cursor"
  "$home/.gemini"
  "$home/.grok"
)
while IFS= read -r p; do [[ -n $p ]] && fixed+=("$p"); done <<<"${SPOTLIGHT_JUNK_EXTRA:-}"

# A build-output name counts only next to the file that makes it one, so a
# folder of your own called "build" or "dist" stays searchable.
is_junk() {
  local d=$1 parent=${1%/*}
  case ${d##*/} in
    node_modules | __pycache__ | site-packages) return 0 ;;
    target) [[ -e $parent/Cargo.toml ]] ;;
    dist | build | coverage | .next | out)
      [[ -e $parent/package.json || -e $parent/pyproject.toml || -e $parent/setup.py ]] ;;
    venv | env) [[ -e $d/pyvenv.cfg ]] ;;
    *) return 1 ;;
  esac
}

big_enough() {
  local n
  n=$(find "$1" -type f 2>/dev/null | head -n "$min_files" | wc -l || true)
  ((n >= min_files))
}

candidates=()

# Dev junk anywhere in the home folder, outside Library. Dot folders and
# bundles (Photos library, apps) are pruned; a match is not descended into.
while IFS= read -r -d '' d; do
  is_junk "$d" && big_enough "$d" && candidates+=("$d")
done < <(find "$home" -xdev \
  \( -path "$home/Library" -o -name '.*' -o -name '*.photoslibrary' -o -name '*.app' \) -prune -o \
  -type d \( -name node_modules -o -name __pycache__ -o -name site-packages -o -name target \
  -o -name dist -o -name build -o -name coverage -o -name out -o -name venv -o -name env \) \
  -print0 -prune 2>/dev/null)

# Electron and Chromium caches, plus tool-installed node_modules (Zed's
# language servers), under Application Support.
while IFS= read -r -d '' d; do
  big_enough "$d" && candidates+=("$d")
done < <(find "$home/Library/Application Support" -xdev -maxdepth 6 \
  -type d \( -name Cache -o -name 'Code Cache' -o -name 'Service Worker' -o -name GPUCache \
  -o -name CacheStorage -o -name node_modules \) -print0 -prune 2>/dev/null)

# Drop scan hits that sit inside a fixed folder: the parent entry covers them.
scanned=("${candidates[@]}")
candidates=()
for d in "${scanned[@]}"; do
  for f in "${fixed[@]}"; do [[ $d == "$f"/* ]] && continue 2; done
  candidates+=("$d")
done
for d in "${fixed[@]}"; do [[ -d $d ]] && candidates+=("$d"); done

if $dry_run; then
  printf '%s\n' "${candidates[@]}"
  exit 0
fi

if [[ ! -r $plist ]]; then
  echo "spotlight-exclude-junk: cannot read $plist (needs root and Full Disk Access); skipping" >&2
  exit 0
fi

mkdir -p "$state_dir"
touch "$state"

pb() { /usr/libexec/PlistBuddy -c "$1" "$plist" >/dev/null 2>&1; }
current=$(/usr/libexec/PlistBuddy -c 'Print :Exclusions' "$plist" 2>/dev/null |
  sed -n 's/^ *\(\/.*\)$/\1/p' || true)
pb 'Print :Exclusions' || pb 'Add :Exclusions array'

listed() { grep -qxF -e "$1" -e "/System/Volumes/Data$1" <<<"$current"; }

changed=0
for d in "${candidates[@]}"; do
  # Time Machine: a sticky xattr on the folder, harmless when no backup is set.
  tmutil addexclusion "$d" 2>/dev/null || true
  listed "$d" && continue
  pb "Add :Exclusions: string \"$d\""
  echo "$d" >>"$state"
  echo "excluded: $d" >&2
  changed=1
done

# Drop entries this script added for folders that no longer exist. Entries
# added by hand in System Settings are never touched.
keep=$(mktemp)
while IFS= read -r d; do
  if [[ -e $d ]]; then
    echo "$d" >>"$keep"
    continue
  fi
  i=0
  while e=$(/usr/libexec/PlistBuddy -c "Print :Exclusions:$i" "$plist" 2>/dev/null); do
    if [[ $e == "$d" ]]; then
      pb "Delete :Exclusions:$i"
      echo "removed stale: $d" >&2
      changed=1
      break
    fi
    i=$((i + 1))
  done
done < <(sort -u "$state")
mv "$keep" "$state"

if ((changed)); then
  echo "spotlight-exclude-junk: Privacy list updated; Spotlight applies it after the next restart" >&2
fi
