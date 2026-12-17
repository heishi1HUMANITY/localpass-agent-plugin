# LocalPass Agent Plugin (`localpass-agent-plugin`)

Standalone Antigravity plugin repository bundling LocalPass's **Issue-Driven Development Flow**, **Kanban/Issue Triage**, and **Formal Verification & Guardrails** skills outside the `local-pass` product repository.

## Bundled Skills

1. **`localpass-ticket-flow`** (`plugins/localpass-dev/skills/localpass-ticket-flow/`)
   - End-to-end issue delivery loop with risk-tiered Delivery Modes (`Fast-Track`, `Standard`, `Protocol / Boundary`, and `Wave`), skipping redundant design reviews by default, running scoped verification (`scripts/verify-all.ps1 -Profile affected` / `full`), executing focused diff-first Gemini 4 Carbon (`swarm`) implementation reviews, PR creation (`Closes #<N>`), CI watch, merge, and worktree/branch cleanup.
   - Includes a zero-dependency PowerShell helper (`scripts/kanban.ps1`) for critical-path DAG selection (`-Action next`), cohesive `P1`/`P2` Wave bundle suggestions, native `blocked_by` wiring, and Project `#1` field updates.

2. **`localpass-issue-triage`** (`plugins/localpass-dev/skills/localpass-issue-triage/`)
   - Structured issue creation, mega-ticket decomposition (`<= 12–15` files per single-concern ticket), label & Phase Milestone taxonomy (`priority:p0..p2`, `track:*`, `area:*`), `FEAT-01..FEAT-09` & `LP-*` mapping, and bidirectional DAG registration on Project `#1`.

3. **`localpass-formal-guardrails`** (`plugins/localpass-dev/skills/localpass-formal-guardrails/`)
   - Inverted Pyramid (`Promote Downward`) runbook for authoring/testing modular guardrails (`scripts/guardrails/*.mjs` + `scripts/guardrails.mjs`), maintaining 4-file synchronization across all 14 TLA+ models (`formal/*.tla` + `.cfg`), running TLC v1.7.4, and updating bidirectional conformance adapters/traces (`formal/conformance/`).

## Installation on Any Machine

1. Clone this repository:
   ```powershell
   git clone https://github.com/heishi1HUMANITY/localpass-agent-plugin.git C:\Users\iwann\git\localpass-agent-plugin
   ```

2. Run the link script to register `plugins/` in `~/.gemini/config/plugins.json`:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\Users\iwann\git\localpass-agent-plugin\scripts\install-link.ps1
   ```

 Because Antigravity reads directly from the `plugins/` path declared in `~/.gemini/config/plugins.json`, `git pull` / `git commit` / `git push` in this repository immediately keeps your LocalPass agent workflow version-controlled without adding agent-specific files to `local-pass`.
