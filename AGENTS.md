# dotfiles

macOS and Linux machines on Nix: nix-darwin, home-manager and NixOS. `README.md` has the overview,
`docs/new-host-setup.md` how to set up a host, `agents/README.md` how the agent skills are linked.

## Commands

```sh
nix develop        # dev shell: nixfmt, deadnix, statix, pre-commit
nix flake check    # evaluates and lints every host; CI runs it on Linux and macOS
nix fmt
```

## Conventions

- `git add` a new file before you build or check: the flake only sees tracked files.
- Commit messages are Conventional Commits, `type(scope): subject`.
- Secrets go through sops (`.sops.yaml`), never in plain text.
- Colours and fonts come from `lib/theme`, and the preferred terminal and browser from `lib/apps`.
  Change them there, not in one app's config.
- `agents/skills/`, `agents/claude/` and most of `config/` are linked from the live checkout: an edit
  applies at once on this machine, with no rebuild.

## Skills (`agents/skills/`)

- Before you add or change one, read "Writing a skill" in `agents/README.md`.
- `simple-english` and `socratic-tutor` are vendored: update them from upstream as `agents/README.md`
  says, never by hand.
