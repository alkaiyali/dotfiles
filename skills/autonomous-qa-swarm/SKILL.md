---
name: autonomous-qa-swarm
description: Audit and optimize an agentic harness (e.g., OpenCode) for parallel, fresh-context sub-agent QA execution, then orchestrate an exhaustive user-path audit and write a verified, severity-ranked defect report to .qa-artifacts/report.md. Use when asked for an end-to-end QA audit, autonomous swarm testing, full user-path coverage testing, or harness optimization for QA.
---

# Autonomous QA Swarm

Audit and harden the active agentic harness for isolated parallel QA, map every user-reachable path, dispatch fresh-context sub-agents across non-overlapping test charters, and produce a verified, deduplicated defect report in `.qa-artifacts/report.md`.

## Hard Constraints

- **Read-only on application code during audit:** Never patch application bugs during Phases 1-4. Only modify harness/test configs if needed for pre-flight optimization, and revert or isolate temporary config changes afterward.
- **Zero speculative bugs:** Every reported defect requires deterministic reproduction steps and concrete evidence (console stack trace, HTTP status/payload, DOM state, or screenshot).
- **Enforced fresh-context isolation:** Never run the audit in a single long-context thread, and never simulate sub-agents inline. Every test charter must run in a natively spawned, fresh-context sub-agent.

---

## Phase 1: Harness Optimization (Pre-Flight)

Fix the common sub-agent failure modes at the harness/config level before spawning any QA agents:

1. **Inspect active harness config:** Check `opencode.json` (or equivalent), agent profiles, tool permissions, MCP servers, and browser/CLI tools (Playwright, headless browsers, dev server scripts).
2. **Prevent orchestrator drift:** Ensure the orchestrator role delegates execution rather than running browser tests directly in the main thread.
3. **Pre-authorize sub-agent permissions:** Configure a dedicated QA sub-agent profile (e.g., `qa-tester`) with:
   - Auto-allowed read access, Playwright/headless browser execution, and write access **only** to `.qa-artifacts/**`.
   - Explicit **deny** on editing application source files (`src/**`, `app/**`, etc.) so sub-agents cannot silently patch code or stall on interactive permission prompts.
4. **Enforce bounds and timeouts:**
   - Set a hard step/turn cap per sub-agent (e.g., 25-30 steps) and deterministic Playwright timeouts so broken modals or redirect loops fail fast instead of hanging.
   - Cap parallel browser sub-agents at **2-3 concurrent instances** to avoid exhausting local dev server CPU/RAM or colliding on ports.
5. **Verify readiness:** Confirm the app builds/starts cleanly and at least one headless smoke check passes through the harness.
6. **Log changes:** Record every harness optimization made for the final report.

---

## Phase 2: User-Path Mapping & Charter Files

1. **Enumerate all user paths:** Statically inspect routers, navigation components, links, forms, modals, and API endpoints, then cross-check dynamically against the running app. Cover authenticated, unauthenticated, edge-role, and deep-linked states.
2. **Partition into independent charters:** Group paths into non-overlapping charters (e.g., `auth-onboarding`, `core-crud`, `settings-permissions`, `navigation-deeplinks`, `error-offline`). Keep destructive or state-mutating flows isolated or sequential so parallel agents do not invalidate each other's sessions or database rows.
3. **Write self-contained charter files:** To prevent context leakage from the orchestrator, write one concise file per charter to `.qa-artifacts/charters/<charter-slug>.md` containing:
   - Exact assigned routes/flows (and a boundary rule not to wander outside them).
   - Running base URL, isolated test credentials or auth storage state path, and required viewports (`1440x900` desktop, `390x844` mobile).
   - Dedicated output path: `.qa-artifacts/results/<charter-slug>.md` and `.qa-artifacts/evidence/<charter-slug>/`.

---

## Phase 3: Swarm Execution (Sub-Agent Spawning Protocol)

Dispatch one fresh-context sub-agent per charter using the harness's native sub-agent/task tool:

1. **Zero history injection:** Spawn each sub-agent with only a minimal pointer prompt: *"Read and execute `.qa-artifacts/charters/<charter-slug>.md`. Save all logs/screenshots to `.qa-artifacts/evidence/<charter-slug>/` and write your structured findings to `.qa-artifacts/results/<charter-slug>.md`."*
2. **Isolated browser contexts:** Each sub-agent must use its own browser context/storage state so auth cookies, localStorage, and sessions never collide across parallel runs.
3. **Required test coverage per charter:**
   - **Happy paths** and **adversarial/negative paths** (empty inputs, boundary values, rapid double-clicks, mid-flow reloads, browser back/forward, invalid URLs, unauthorized access).
   - **Defect categories:** Functional/logic bugs, routing/navigation failures, UI/UX layout issues (desktop + mobile), runtime/network errors (console exceptions, unhandled rejections, 4xx/5xx responses, hydration mismatches), and data persistence/race conditions.
4. **Timeout handling:** If a sub-agent hits its step cap or times out, terminate it, record the charter as `Blocked (Timeout)` with the last observed state, and continue.
5. **Strict return contract:** Sub-agents return only a `Routes Visited` checklist and verified bug entries matching the schema below—no narrative filler.

---

## Phase 4: Synthesis & Report

Read all files in `.qa-artifacts/results/`, deduplicate overlapping findings, filter out environment flakes, verify severity ratings, and write `.qa-artifacts/report.md` with:

1. **Harness Optimizations Applied** (config changes, concurrency limits, permission rules, temporary changes reverted).
2. **Coverage Matrix** (100% of discovered user-facing routes accounted for: `Tested` vs. `Blocked` + exact reason).
3. **Prioritized Bug List** sorted `Critical` -> `High` -> `Medium` -> `Low`.

### Required Bug Schema

- **ID**: `QA-001`
- **Route**: `/path`
- **Severity**: `Critical | High | Medium | Low`
- **Viewport / Role**: e.g., `Desktop 1440px / Standard User`
- **Steps to Reproduce**: Numbered, deterministic steps
- **Expected**: Exact expected behavior
- **Actual**: Exact observed behavior
- **Evidence**: Path to log/screenshot in `.qa-artifacts/evidence/` + key error snippet

---

## Optional Fix Phase (Only When Explicitly Requested)

If the user explicitly requests fixes (e.g., `--fix` or a follow-up fix run), do **not** start until `.qa-artifacts/report.md` is completely written:

1. Process target bugs (default: `Critical` and `High`) **sequentially** (concurrency = 1 on the same working tree; only parallelize if each sub-agent is isolated in its own `git worktree`).
2. Spawn one fresh-context coder sub-agent per bug, passing only that bug entry, its linked evidence files, and the project's build/test/typecheck commands.
3. Sub-agent must reproduce the bug first, apply a minimal root-cause fix (never silence errors or weaken validations), re-run the exact reproduction steps, and pass typecheck/lint.
4. Update `.qa-artifacts/report.md` with `[FIXED]` (files changed + verification output) or `[BLOCKED]` (reason) for each attempted bug.
