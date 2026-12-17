---
name: localpass-issue-triage
description: >-
  Creates, triages, splits, and organizes LocalPass GitHub Issues, Milestones,
  native blocked_by dependency graphs, and GitHub Projects v2 Kanban cards
  (Project #1). Enforces LocalPass title conventions, priority/track/area
  labels, Phase placement, FEAT-01..09 and LP-* guardrail mapping, Promote
  Downward acceptance criteria, and bidirectional DAG wiring. Use when filing
  bugs, security findings, architecture tasks, or grooming the LocalPass backlog.
---

# LocalPass Issue Creation & Backlog Triage

Use this skill whenever the user asks to create a GitHub Issue, turn review/audit findings into issues, split an oversized epic, or groom/triage the LocalPass Kanban backlog (`heishi1HUMANITY/local-pass`, Project `#1`: `LocalPass Roadmap & Security Kanban`).

## 1. De-duplication, `origin/main` Check & DAG Inspection (Before Creating)

1. Search open and recent closed issues so duplicates are never filed:
   ```powershell
   $gh = if (Get-Command gh -ErrorAction SilentlyContinue) { (Get-Command gh).Source } else { "C:\Program Files\GitHub CLI\gh.exe" }
   & $gh issue list -R heishi1HUMANITY/local-pass --state all --limit 100 --json number,state,title,labels
   ```
2. **Verify against `origin/main` (never a stale local checkout)**: run `git fetch origin` and check `git show origin/main:<path>` (and recent merged PRs) before filing so already-fixed findings are skipped and partially-fixed findings are scoped strictly to the residual gap.
3. **Inspect the active Phase/Milestone & dependency DAG** before deciding where the new issue belongs:
   ```powershell
   $kanban = "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1"
   powershell -ExecutionPolicy Bypass -File $kanban -Action graph
   ```
4. **Right-size tickets (prevent both mega-ticket bloat and micro-ticket sprawl)**:
   - **No multi-epic mega-tickets**: Never pack 3+ independent subsystems (e.g., instrumenting all 3 runtimes + authoring new TLA+ model adapters + rewriting CI runners across >15 files) into a single issue. Split oversized epics along clean deliverable seams (e.g., 1 runtime or 1 formal adapter group per issue, ideally `<= 12–15` touched files) and connect them with native `blocked_by` edges (`kanban.ps1 -Action depend`).
   - **No micro-ticket sprawl**: If a finding is already covered by an open issue, do not file a duplicate. Keep `P1` / `P2` items cleanly scoped by primary `Area` so cohesive same-area fixes (2–4 tickets) can be delivered together in `Wave Mode` during `localpass-ticket-flow`.
5. Map the problem or feature to:
   - **`FEAT-01`..`FEAT-09`** in `docs/FEATURE_MAP.md` (read the top index + specific `## FEAT-0X` section only)
   - **Protocol / Crypto sections** in `spec/protocol.md`
   - **Guardrail rules (`LP-*`)** in `scripts/guardrails/` (`scripts/guardrails.mjs`) and **TLA+ invariants** in `formal/*.tla` (`.cfg`).

## 2. Title & Label Taxonomy (Mandatory)

### Title Format
Always prefix titles with Priority and primary Component tag:
```text
[P0|P1|P2][Rust|Android|Extension|Security|Formal|CI|Transport|Vault|Distribution|Site|Import] <Concise imperative summary>
```
Examples:
- `[P1][Android] Cancel in-flight Fill approval on unpair and zeroize DEK immediately in MainActivity.onStop()`
- `[P1][Extension] Enforce FEAT-02 Autofill single-flight mutex, target/field binding, and strict 5s TTL`

### GitHub Labels (Apply 1 Priority + 1 Track + >=1 Area)
- **Priority** (exactly one):
  - `priority:p0` — Top priority: Rust core unification, supply-chain baseline, architecture threat modeling
  - `priority:p1` — High priority: Security hotfixes, spec/TLA+ invariant violations, release gates
  - `priority:p2` — Medium priority: Defense-in-depth, conformance instrumentation, refactoring, UX/site
- **Track** (exactly one):
  - `track:rust-core-unification` -> Kanban Track: `Rust Core Unification`
  - `track:threat-model-pentest` -> Kanban Track: `Threat Model & Pentest`
  - `track:security-hotfix` -> Kanban Track: `Security Hotfix`
  - `track:formal-ci` -> Kanban Track: `Formal & CI`
- **Area** (one or more labels; map to primary Kanban `Area` field):
  - `area:rust` -> Kanban Area: `Rust`
  - `area:android` -> Kanban Area: `Android`
  - `area:extension` -> Kanban Area: `Extension`
  - `area:ci` / `area:site` -> Kanban Area: `CI / Distribution`
  - `area:security` (or multi-platform tickets spanning 2+ runtimes) -> Kanban Area: `Cross-Cutting` (or primary runtime if single-platform)
- Optional type label: `bug`, `enhancement`, `documentation`.

### Phase (GitHub Milestone) Placement (Mandatory)
Assign every open issue to one Milestone matching the current delivery phase so `kanban.ps1 -Action next` surfaces only the active phase and treats later phases as Icebox:
- **Phase 1 (`Phase 1: QA & Harness Foundation`, typically `P0`)**: Verification gates, live runtime TLA+ observers, structural splits required before instrumentation, dependency-graph guardrails, mutation pilots, and spec/TCB SHA-256 locking.
- **Phase 2 (`Phase 2: Core Product & Security Fixes`, typically `P1`)**: Critical data-loss, security, and lifecycle fixes built on Phase 1, ending with the real-device dogfooding & Phase 3 re-triage `[Checkpoint]` gate issue.
- **Phase 3 (`Phase 3: P2 Waves & Compatibility Lock`, typically `P2`)**: Defense-in-depth, spec/doc alignment, Wave-eligible same-area P2 improvements (blocked by the active Phase 2 Checkpoint), and format backward-compatibility locks.
- **Phase 4 (`Phase 4: Release & Distribution`, typically `P2`)**: Release gates, SLSA/signing, native installers, Gradle verification metadata, SemVer release automation, and landing site.

## 3. Issue Body Structure (English Only)

Write all LocalPass GitHub Issues in **English** to stay consistent with repository documentation (`LP-DOC-002`) and existing issues (`#54`–`#78`). Pick the matching template from [issue-templates.md](./references/issue-templates.md):
1. **Security / Invariant Defect (`track:security-hotfix` / `area:security`)**
2. **Feature / Architecture Unification (`track:rust-core-unification` / `enhancement`)**
3. **Formal Verification / Guardrail / CI (`track:formal-ci`)**

Every issue body MUST include:
- **`## Context`**: Exact file paths, line numbers, and violated spec section / TLA+ invariant / guardrail rule.
- **`## Tasks`**: Concrete, checkable (`- [ ]`) implementation steps respecting `LP-ARCH-001/002` boundaries.
- **`## Promote Downward & Verification`**: Which deterministic layer will lock in the fix (type/API refactor, `scripts/guardrails.mjs` rule + `guardrails.test.mjs`, `proptest`/extension property test, or `formal/*.tla` + conformance trace) plus `scripts/verify-all.ps1` / Gradle checks.
- **`## Acceptance Criteria`**: Verifiable completion conditions and `Feature(s): FEAT-xx`.

## 4. Creating the Issue & Registering on Kanban Project `#1`

1. Write the issue body to a temporary UTF-8 (no BOM) file in `$env:TEMP` (never inside the `local-pass` workspace) and call `gh issue create`:
   ```powershell
   $gh = if (Get-Command gh -ErrorAction SilentlyContinue) { (Get-Command gh).Source } else { "C:\Program Files\GitHub CLI\gh.exe" }
   $repo = "heishi1HUMANITY/local-pass"
   $bodyFile = Join-Path $env:TEMP "localpass-issue-draft.md"
   [System.IO.File]::WriteAllText($bodyFile, $issueBody, (New-Object System.Text.UTF8Encoding($false)))

   $issueUrl = & $gh issue create -R $repo `
     --title "[P1][Android] ..." `
     --label "priority:p1,track:security-hotfix,area:android,area:security" `
     --body-file $bodyFile
   Remove-Item $bodyFile -Force -ErrorAction SilentlyContinue
   Write-Host "Created: $issueUrl"
   ```
2. Immediately assign the appropriate **Milestone** (`Phase 1`..`Phase 4`), add the new issue (`#<ISSUE_NUM>`) to Project `#1` with all 4 Kanban single-select fields (`Status`, `Priority`, `Track`, `Area`), and wire **bidirectional** native GitHub `blocked_by` dependencies using `kanban.ps1`:
   ```powershell
   $kanban = "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1"
   powershell -ExecutionPolicy Bypass -File $kanban -Action add -Issue <ISSUE_NUM> `
     -Status "Todo" `
     -Priority "P1" `
     -Track "Security Hotfix" `
     -Area "Android" `
     -Milestone 2
   # (a) Upstream prerequisites: what must finish BEFORE #<ISSUE_NUM> can start
   #     (e.g., Phase 3 P2 issues should be blocked by the active Phase 2 Checkpoint issue)
   powershell -ExecutionPolicy Bypass -File $kanban -Action depend -Issue <ISSUE_NUM> -BlockedBy <PREREQ_1>,<PREREQ_2>
   # (b) Downstream gates: check if #<ISSUE_NUM> must finish BEFORE an existing gate
   #     (e.g., Phase 1 TCB lock, Phase 2 Checkpoint, Vault compat lock, or Release gate)
   powershell -ExecutionPolicy Bypass -File $kanban -Action depend -Issue <GATE_ISSUE> -BlockedBy <ISSUE_NUM>
   ```
3. Verify the card, Milestone, and DAG via `kanban.ps1 -Action next` and `kanban.ps1 -Action graph` (0 cycles) and report the Issue URL, Milestone, Kanban placement, and upstream/downstream dependencies to the user.
