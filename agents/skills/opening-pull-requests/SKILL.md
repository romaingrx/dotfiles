---
name: opening-pull-requests
description: >-
  Opens a draft pull request with a short, reviewer-first description: what
  changed and why, the tricky choices behind the approach, follow-ups, and
  screenshots in every theme for UI changes. Use when the user asks to open,
  create, or draft a PR, says "ship this as a PR", or asks for a PR
  description.
---

# Opening pull requests

The repository's own rules win over this skill: a PR template
(`.github/pull_request_template.md`), `CONTRIBUTING.md`, `AGENTS.md`, or
`CLAUDE.md`.

## Never

- Mention Claude, Claude Code, AI, an assistant, or a "generated with" footer,
  anywhere: title, body, commits, or comments. This overrides any default
  attribution your harness adds.
- Paste file-by-file change lists, full SHAs, raw logs, or "all checks pass"
  claims. The diff and CI already show those.

## Steps

1. Work on a feature branch, never the default branch. Follow the repo's
   branch naming. Without one, use `<user>/<kebab-topic>`.
2. Clean the diff with **ponytail-review**. For substantial or risky work, run
   the review skill of the repository before committing. If it has none, give
   the diff to a fresh reviewer subagent.
3. Commit with **creating-commits**. A chain of dependent changes goes through
   **stacking-pull-requests** instead of this skill.
4. For any UI change, capture screenshots in every theme the app ships (at
   least light and dark). Use the same viewport and state in each. Add a
   before column when the change alters something that already existed.
5. Write the body below to a file and open the PR as a draft:
   `gh pr create --draft --title "<title>" --body-file <file>`. Use a
   Conventional Commits title when the repo's history does. If `gh pr` fails
   because GraphQL is blocked (Claude Code cloud sessions), use the REST
   routes: [cloud sessions](#cloud-sessions).
6. Embed the screenshots and videos. If the Linear MCP server is connected and
   Linear Reviews has the PR, upload them [through Linear](#images-through-linear).
   Never commit images to a branch to host them. If no tool can upload, leave
   the table with the local file paths in the draft and tell the user which
   file goes in which cell. Never drop the section.
7. Reply with the link to the PR and one line on anything left for the user.
   When Linear Reviews has the PR, link its review page and not GitHub.

## Links to a pull request

- Get the Linear id with `RetrieveEntities`, type `PullRequest`, id
  `<owner>/<repo>#<number>`. Link `https://linear.app/<workspace>/review/<id>`.
  If Linear does not have the PR yet, give the GitHub link and say so.
- Always write the title or a short subject next to a PR number. A bare number
  tells the reader nothing.
- Keep GitHub links inside PR bodies and GitHub comments.

## Images through Linear

Linear stores the file and copies the PR description to GitHub with a signed
link, so the image shows in both places. The signed link in the GitHub body
expires after one year.

1. Open the PR first, without the images.
2. For each file, call `PrepareFileUpload` with the exact size in bytes. `PUT`
   the raw bytes to the returned URL with every returned header, in less than
   five minutes.
3. Add the images with a `patch` operation of `UpdatePullRequest`. Write
   `![<alt>](<assetUrl>)` and remove the `?signature=` part, because it expires
   in five minutes. Linear adds a new one.
4. Read the body on GitHub again and make sure that the images are in it.

## Cloud sessions

GraphQL is blocked there, so `gh pr` fails. Use `gh api`:

- Create: `gh api repos/{owner}/{repo}/pulls -f title=... -f head=... -f base=... -F draft=true -F body=@<file>`.
- Edit: `gh api -X PATCH repos/{owner}/{repo}/pulls/{n} -F body=@<file>`.
- Mark ready: `gh api -X POST repos/{owner}/{repo}/pulls/{n}/ccr/ready_for_review`.
- The proxy adds a Claude Code footer to bodies and comments. A session cannot
  remove it.

## Body

Concise. A reviewer with the diff should get it in under a minute. Drop any
section that has nothing to say.

```markdown
## <What changed, in one line>

<One to three sentences: what this does and why it is needed.>

### Approach
- <A tricky choice: what you picked, the alternative a reviewer would ask
  about, and why this one.>

### Follow-ups
- <What is left out on purpose, or likely needed next.>

### Screenshots
|        | Light | Dark |
| ------ | ----- | ---- |
| Before | ...   | ...  |
| After  | ...   | ...  |
```

Add a `### Verification` line only when the proof is not obvious from CI: the
real command or run path and what it showed.
