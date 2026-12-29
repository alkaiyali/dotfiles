---
description: Optimize harness and run a parallel, fresh-context QA swarm to generate .qa-artifacts/report.md
---

Load and follow the `autonomous-qa-swarm` skill for this entire run.

Additional scope or flags from the user: `$ARGUMENTS`

If `$ARGUMENTS` includes `--fix`, complete Phases 1-4 and write `.qa-artifacts/report.md` in full before invoking `/qa-fix` against it. Do not patch application code before then.
