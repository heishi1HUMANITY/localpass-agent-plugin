# LocalPass Agent Plugin (`localpass-agent-plugin`)

Standalone Antigravity plugin repository bundling LocalPass's **Issue-Driven Development Flow**, **Kanban/Issue Triage**, and **Formal Verification & Guardrails** skills outside the `local-pass` product repository.

## Bundled Skills

1. **`localpass-ticket-flow`** (`plugins/localpass-dev/skills/localpass-ticket-flow/`)
   - End-to-end issue delivery loop: GitHub Projects v2 Kanban inspection (`Todo` / `In Progress` / `Done`), spec-aligned design, independent Gemini 4 Carbon (`swarm`) design review, branch creation (`<type>/issue-<N>-<slug>`), unified verification gate (`scripts/verify-all.ps1` + conditional Android Gradle + supply-chain audits), fresh Gemini 4 Carbon (`swarm`) implementation review & re-review loop, PR creation (`Closes #<N>`), CI watch, merge, and Kanban completion.
   - Includes a zero-dependency PowerShell helper (`scripts/kanban.ps1`) for reliable Kanban inspection, item addition, and field updates (`Status`, `Priority`, `Track`, `Area`).

2. **`localpass-issue-triage`** (`plugins/localpass-dev/skills/localpass-issue-triage/`)
   - Structured issue creation, security/bug/feature triage, label taxonomy (`priority:p0..p2`, `track:*`, `area:*`), `FEAT-01..FEAT-09` & `LP-*` mapping, and automatic registration + field assignment on GitHub Projects v2 (`LocalPass Roadmap & Security Kanban`, Project `#1`).

3. **`localpass-formal-guardrails`** (`plugins/localpass-dev/skills/localpass-formal-guardrails/`)
   - Inverted Pyramid (`Promote Downward`) runbook for authoring/updating `scripts/guardrails.mjs` (`LP-*` rules + unit tests), maintaining 4-file synchronization across all 14 TLA+ models (`formal/*.tla` + `.cfg`), running TLC v1.7.4, and updating bidirectional conformance adapters/traces (`formal/conformance/`).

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
