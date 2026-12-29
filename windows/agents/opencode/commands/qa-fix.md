---
description: Read .qa-artifacts/report.md and fix verified bugs one by one with fresh-context sub-agents
---

Load the `autonomous-qa-swarm` skill and execute its **Optional Fix Phase** against the finalized `.qa-artifacts/report.md`.

Target filter (default: all `Critical` and `High` bugs): `$ARGUMENTS`

Spawn a fresh-context coder sub-agent per bug, sequentially unless each worker has its own git worktree. Each sub-agent gets only the bug entry, its linked evidence paths, and the project's build/test/typecheck commands; it reproduces the bug first, applies a minimal root-cause fix, re-runs the exact reproduction steps, and passes typecheck/lint. Tag each attempted bug `[FIXED]` (files changed + verification output) or `[BLOCKED]` (reason) in the report.
