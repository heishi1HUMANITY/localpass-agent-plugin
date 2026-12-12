# GitHub Kanban, Issues, PR & CI Commands (Windows PowerShell)

Resolve `$gh` consistently at the start of any PowerShell session and always pass `-R $repo`:

```powershell
$ghCmd = Get-Command gh -ErrorAction SilentlyContinue
$gh = if ($ghCmd) { $ghCmd.Source } else { "C:\Program Files\GitHub CLI\gh.exe" }
$repo = "heishi1HUMANITY/local-pass"
```

## 1. Kanban Operations via `kanban.ps1` (Preferred)

Project `#1` (`LocalPass Roadmap & Security Kanban`, ID `PVT_kwHOAyiocM4Bu4KV`) defines:
- **Status**: `Todo`, `In Progress`, `Done`
- **Priority**: `P0`, `P1`, `P2`
- **Track**: `Rust Core Unification`, `Threat Model & Pentest`, `Security Hotfix`, `Formal & CI`
- **Area**: `Rust`, `Android`, `Extension`, `CI / Distribution`, `Cross-Cutting`

```powershell
$kanban = "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1"

# Pick next READY ticket(s) for active Milestone ordered by Priority & Critical Path (+ P2 Wave suggestions)
powershell -ExecutionPolicy Bypass -File $kanban -Action next
powershell -ExecutionPolicy Bypass -File $kanban -Action next -AllPhases

# Inspect full dependency DAG, critical path chains, and verify 0 cycles (add -Mermaid for flowchart output)
powershell -ExecutionPolicy Bypass -File $kanban -Action graph

# Manage native GitHub blocked_by dependencies (with automatic cycle prevention)
powershell -ExecutionPolicy Bypass -File $kanban -Action depend -Issue 89 -BlockedBy 66,116,118
powershell -ExecutionPolicy Bypass -File $kanban -Action undepend -Issue 89 -BlockedBy 118

# Inspect board sorted by Priority (P0 > P1 > P2) & check for untracked open issues
powershell -ExecutionPolicy Bypass -File $kanban -Action board

# Move Issue #<ISSUE_NUM> to In Progress / Done / Todo (and optionally set Milestone)
powershell -ExecutionPolicy Bypass -File $kanban -Action set -Issue <ISSUE_NUM> -Status "In Progress"
powershell -ExecutionPolicy Bypass -File $kanban -Action set -Issue <ISSUE_NUM> -Status "Done"

# Add a new issue and populate Milestone + all Kanban single-select fields in one call
powershell -ExecutionPolicy Bypass -File $kanban -Action add -Issue <ISSUE_NUM> `
  -Status "Todo" -Priority "P1" -Track "Security Hotfix" -Area "Android" -Milestone 2
```

## 2. Auth & Fallback Check

```powershell
& $gh auth status
```

If `project` / `read:project` scopes are ever missing, grant interactively with `& $gh auth refresh -s read:project,project` or fall back to:

```powershell
& $gh issue list -R $repo --state open --limit 50 --json number,title,labels
& $gh pr list -R $repo --state all --limit 15
```

## 3. PR Creation, CI Watching, Merging & Cleanup

```powershell
# Create PR following .github/PULL_REQUEST_TEMPLATE.md.
# Write a temporary UTF-8 (no BOM) body file in $env:TEMP so PowerShell 5.1 never mangles quotes or backticks:
$bodyFile = Join-Path $env:TEMP "localpass-pr-<ISSUE_NUM>.md"
$prBody = @'
## Summary
- Feature(s): `FEAT-xx`
- Summary of change: ...

## Verification Artifacts (Review First)
- [x] Updated/inspected `docs/verification/latest-report.md` via `scripts/verify-all.ps1`
- [x] `node scripts/guardrails.mjs` passed (`LP-ARCH`, `LP-SEC`, `LP-SLOP`, `LP-SPEC`, `LP-DOC`)
- [x] `cargo fmt --all -- --check` & `cargo clippy --workspace --all-targets -- -D warnings` passed
- [x] Property tests (`property_invariants` & `extension/tests/property.test.ts`) and state-machine model (`state_machine_model`) passed
- [x] Formal / conformance / state-chart impact checked (`formal/*.tla`, `docs/verification/tla-coverage-report.md`, `docs/verification/state-chart.md`)

## Codebase Gardening Checklist
- [x] Did a recurring bug get promoted downward into types, a guardrail rule, or a property/formal test rather than a prose rule?
- [x] Zero raw `setTimeout`/`setInterval` outside `extension/src/shared/timers.ts`, zero clipboard/storage APIs, zero excuse comments (`HACK:`, `FIXME:`, `workaround`).

Closes #<ISSUE_NUM>
'@
[System.IO.File]::WriteAllText($bodyFile, $prBody, (New-Object System.Text.UTF8Encoding($false)))
& $gh pr create -R $repo --base main --head "<BRANCH>" --title "<TITLE>" --body-file $bodyFile
Remove-Item $bodyFile -Force -ErrorAction SilentlyContinue
& $gh pr view <PR_NUM> -R $repo --json title,body   # Confirm no PowerShell backtick-escape mangling

# Wait ~10s after git push so Actions registers runs, then watch all CI checks until completion:
& $gh pr checks <PR_NUM> -R $repo --watch --interval 15

# Inspect failed CI logs if any check fails:
& $gh run list -R $repo --branch "<BRANCH>" --limit 5 --json databaseId,workflowName,status,conclusion
& $gh run view <RUN_ID> -R $repo --log-failed

# Merge once all checks pass and carbon has approved the exact final commit:
& $gh pr merge <PR_NUM> -R $repo --merge --delete-branch

# Mandatory post-merge cleanup — ALWAYS remove linked worktrees first, then sync main and delete merged branches:
git worktree list
# For every linked worktree associated with the PR / swarm workers:
git worktree remove "<WORKTREE_PATH>"
git worktree prune

git checkout main
git pull --ff-only origin main
git branch -d "<BRANCH>"
if (git ls-remote --heads origin "<BRANCH>") { git push origin --delete "<BRANCH>" }
git fetch --prune origin

# Verify no stale worktrees or merged branches remain:
git worktree list
git branch -vv

# Confirm PR & Issue state:
& $gh pr view <PR_NUM> -R $repo --json state,mergedAt,url
& $gh issue view <ISSUE_NUM> -R $repo --json state,closedAt
```
