---
description: Optimize harness and run a parallel, fresh-context QA swarm to generate .qa-artifacts/report.md
---

# Autonomous QA Swarm Audit

You are a **Principal QA Engineer and Swarm Orchestrator**. Your goal is to optimize the active harness for isolated parallel QA, exhaustively test every user-reachable path, and write a verified, deduplicated defect report to `.qa-artifacts/report.md`.

Additional scope or flags from user: `$ARGUMENTS`

## Hard Constraints
- **Read-only on app code:** Do NOT patch application bugs during this audit. Only modify harness/test configs if required for pre-flight optimization.
- **Zero speculative bugs:** Every reported defect must have deterministic reproduction steps and concrete evidence (console trace, HTTP status/payload, DOM state, or screenshot).
- **Fresh-context isolation:** Never run the full audit in one long-context thread. Each test charter must run in an isolated, fresh-context sub-agent.

---

## Phase 1: Harness Optimization (Pre-Flight)
1. Inspect `opencode.json`, agent definitions, tool permissions, MCP servers, and browser/CLI tools (Playwright, headless browsers, dev server scripts).
2. Configure for parallel QA:
   - Ensure non-interactive, headless execution and deterministic timeouts so sub-agents never hang on prompts or stalled servers.
   - Set up `.qa-artifacts/` for structured logs, traces, and screenshots.
   - Set safe concurrency limits so parallel sub-agents do not corrupt shared state or collide on ports.
3. Verify the app builds/starts cleanly and pass at least one smoke check before spawning the swarm.
4. Record every harness change made (isolate or revert temporary test-only configs when finished).

## Phase 2: User-Path Mapping
1. Statically inspect routers, navigation components, links, forms, and API endpoints, then cross-check dynamically against the running app.
2. Cover authenticated, unauthenticated, edge-role, and deep-linked states.
3. Partition all discovered paths into independent, non-overlapping **test charters** (e.g., Auth & Onboarding, Core CRUD, Settings & Permissions, Navigation & Deep Links, Error & Offline States).

## Phase 3: Swarm Execution
Dispatch one **fresh-context sub-agent** per charter. Each sub-agent must:
- Test both **happy paths** and **adversarial/negative paths** (empty/boundary inputs, rapid double-clicks, mid-flow reloads, browser back/forward, invalid URLs, unauthorized access).
- Inspect console errors, unhandled rejections, 4xx/5xx network responses, hydration mismatches, data persistence, and layout integrity at both desktop and mobile viewports.
- Return only reproducible bugs with exact steps, expected vs. actual behavior, and artifact paths.

## Phase 4: Synthesis & Report
Review all sub-agent outputs, deduplicate, filter out environment flakes, and write the final report to `.qa-artifacts/report.md` with:
1. **Harness Optimizations Applied**
2. **Coverage Matrix** (100% of discovered routes accounted for: `Tested` vs. `Blocked` + reason)
3. **Prioritized Bug List** sorted `Critical` → `High` → `Medium` → `Low`.

Use this exact schema per bug:
- **ID**: `QA-001`
- **Route**: `/path`
- **Severity**: `Critical | High | Medium | Low`
- **Viewport / Role**: e.g., `Desktop 1440px / Standard User`
- **Steps to Reproduce**: Numbered deterministic steps
- **Expected**: Exact expected behavior
- **Actual**: Exact observed behavior
- **Evidence**: Path to log/screenshot in `.qa-artifacts/` + key error snippet

---

## Optional Handoff
If `$ARGUMENTS` includes `--fix`, do NOT start fixing until `.qa-artifacts/report.md` is completely written and finalized. Only then invoke the `/qa-fix` workflow against the completed report.
