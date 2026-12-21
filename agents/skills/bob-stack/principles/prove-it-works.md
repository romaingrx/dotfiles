# Prove It Works

Apply when you complete a task, before you declare it done. Verify against the real artifact (run the feature, read the actual value, inspect the diff), not a proxy, self-report, or 'it compiles.'

Verify each change of behavior by checking the real thing directly, once: run the feature, read the actual value, inspect the diff. Proxies (file mtimes, self-reports, cached output, "it compiles") do not count. A check that passed on the same code needs no second run. Documentation, comments, and mechanical edits need only the repository's fast checks. When a check fails, suspect the observation method before the system.

Script a check that will run again. A deterministic script that reruns the comparison beats a one-time look. Keep its output where the human can see it, and commit it only when the trail must be auditable later.

You skipped this when you report "done" and cannot point to output you observed from the real artifact in this session, only a compile, a test count, or a subagent's self-report.
