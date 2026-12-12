---
name: localpass-ticket-flow
description: >-
  Executes the end-to-end LocalPass issue-driven delivery workflow: GitHub
  Projects v2 Kanban ticket selection (Todo / In Progress / Done), spec-aligned
  design, independent carbon design review, branch implementation, unified
  verification gate, independent carbon implementation review, fix and re-review
  loop, PR creation, CI watch, merge, and Kanban status transitions. Use when
  asked to pick, design, implement, review, or deliver a LocalPass GitHub issue.
---

# LocalPass Ticket Delivery Flow

This skill runs the end-to-end LocalPass issue-driven engineering loop in strict accordance with `AGENTS.md`, `docs/DEVELOPMENT_FLOW.md` (Inverted Pyramid), `docs/FEATURE_MAP.md`, and `spec/protocol.md`.

Helper scripts & reference guides:
- [kanban.ps1](./scripts/kanban.ps1) — Zero-dependency PowerShell helper for critical-path ticket selection (`-Action next`), dependency DAG inspection (`-Action graph`), native GitHub `blocked_by` management (`-Action depend` / `undepend`), and Project `#1` (`LocalPass Roadmap & Security Kanban`) `Status` / `Priority` / `Track` / `Area` / `Milestone` updates.
- [carbon-reviewer.md](./references/carbon-reviewer.md) — Gemini 4 Carbon-pinned `swarm` reviewer protocol, read-only guardrails, and review packet templates.
- [kanban-gh-commands.md](./references/kanban-gh-commands.md) — Direct Windows PowerShell `gh.exe` (`-R heishi1HUMANITY/local-pass`) commands for PR creation, CI watching, merging, and Kanban fallback.

Related skills in `localpass-dev`:
- Need to file, split, or re-triage an issue before implementing? Load `localpass-issue-triage`.
- Touching `scripts/guardrails.mjs`, `formal/*.tla`, or `formal/conformance/`? Load `localpass-formal-guardrails`.

---

## Stage 1: Critical-Path Selection & Delivery Mode

1. Inspect the active Phase/Milestone `READY` queue and critical path using [kanban.ps1](./scripts/kanban.ps1) (`-Action next` queries native GitHub `blocked_by` dependencies and open PRs in one call):
   ```powershell
   powershell -ExecutionPolicy Bypass -File "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1" -Action next
   ```
   - Use `-Action graph` (or `-Action graph -Mermaid`) when inspecting full cross-phase dependency chains, and `-Action board` to verify Kanban Project `#1` columns (`Todo` -> `In Progress` -> `Done`) and catch untracked open issues.
   - If the target issue is missing a Milestone or not yet on Project `#1`, register it via `kanban.ps1 -Action add -Issue <N> -Status "Todo" -Milestone <M> ...`.
2. Select the top **`READY NOW`** ticket from `-Action next` (automatically ordered by active Milestone -> `Priority` `P0` > `P1` > `P2` -> longest critical-path length `CP` -> transitive downstream unlocks; never pick a `BLOCKED` issue unless the user explicitly overrides dependencies):
   - **Checkpoint Gate**: If the top `READY` issue is a `[CHECKPOINT]` issue (e.g., real-device dogfooding & Phase Icebox re-triage), execute the dogfooding & re-triage checklist rather than skipping ahead to the next Phase.
   - **Delivery Mode**:
     - **Standard Mode (`P0` / `P1`, security hotfixes, formal/TLA+, or structural refactors)**: 1 Issue = 1 Branch (`<type>/issue-<N>-<short-slug>`) = 1 PR, running the full 9-stage flow (including independent `carbon-design` and `carbon-impl` reviews).
     - **Wave Mode (cohesive `P2` issues in the same `Area`)**: When `-Action next` surfaces 2–4 `READY` `P2` issues under `SUGGESTED P2 WAVE BUNDLES` touching the same crate/runtime/docs module, you may bundle them into a single branch (`wave/p2-<area>-<slug>`), one unified `carbon` review pass, one `scripts/verify-all.ps1` run, and one PR with `Closes #A, Closes #B, ...` (moving all bundled cards to `In Progress` / `Done`).
   - Check local toolchain prerequisites first (e.g., `JAVA_HOME` / `ANDROID_HOME` when considering Android tickets) and read the full issue body (`gh issue view <N> -R heishi1HUMANITY/local-pass`) **before** reading source files of candidate tickets.
3. **Checkpoint (unless waived by the user)**: Report the selected ticket(s), delivery mode (`Standard` or `Wave`), and critical-path rationale at Stage 1 when requested, and/or report the `carbon`-reviewed design proposal right after Stage 3 before starting Stage 4 code edits.

## Stage 2: Spec-Aligned Design

1. Read the canonical documents for the ticket's area:
   - Batch independent `read_file` calls in parallel in a single turn, and use targeted `Select-String` / `rg -n` searches + narrow `StartLine`/`EndLine` slices (<=150 lines) instead of full-file reads of large files (e.g., `scripts/guardrails.mjs`, `extension/src/popup/popup.ts`, `crates/pc-helper/tests/integration_tests.rs`).
   - `spec/protocol.md`
   - `docs/FEATURE_MAP.md`
   - `docs/DEVELOPMENT_FLOW.md`
   - `AGENTS.md`
   - `deny.toml`, `scripts/check-licenses.mjs`, and `scripts/guardrails.mjs`
2. Sync with `origin/main` (`git fetch origin`), inspect all `.github/workflows/*.yml` files (including `ci.yml` and `distribution.yml`) when build/toolchain/dependency steps change, and inspect recent merged PRs so lockfiles (`Cargo.lock`, `extension/package-lock.json`), CI SHA pins (`LP-CI-001`), and `publish = false` rules are respected.
3. Produce a concrete design covering:
   - Target `FEAT-xx` ID(s) from `docs/FEATURE_MAP.md` (mapped directly to `.github/PULL_REQUEST_TEMPLATE.md`)
   - Crate/context boundaries (`LP-ARCH-001` / `LP-ARCH-002`)
   - Protocol/crypto/zeroize/origin/replay/CSPRNG invariants (`LP-SEC-001..005`, `LP-SPEC-001`)
   - Cross-language test vectors (`spec/*.json`), TLA+/conformance sync (`LP-DOC-001/002`), and **Promote Downward** opportunities (enforcing bug classes via types, `scripts/guardrails.mjs`, property tests, or `formal/*.tla`)
   - Exact verification plan.

## Stage 3: Independent `carbon` Design Review

1. **Explicitly use the `swarm` tool** as specified in [carbon-reviewer.md](./references/carbon-reviewer.md) so the reviewer runs on **Gemini 4 Carbon** (never `invoke_subagent(..., Model: "inherit")`, which silently inherits lightweight executor models in Orchestrator mode).
2. Resolve the exact Gemini 4 Carbon model identifier via `swarm{action:"models", all:true}` (stop and ask the user if unavailable or out of quota — never silently downgrade), set `swarm{action:"title", title:"Issue #<N> carbon review"}`, and spawn worker `carbon-design` (`workspace: "inherit"`, no `fork`, no `narrator`/`monitor`) with the read-only reviewer brief and design review packet. End the turn and await `@coordinator [done]` on the board.
3. Resolve every `BLOCKER` and `MAJOR` (and applicable `MINOR`) finding in the design before editing code. If `carbon-design` returns `REJECT` or raises `BLOCKER` design findings requiring an architectural pivot, revise the design and post `@carbon-design ...` via `post_message` until approved before entering Stage 4.
4. Once design review is approved, retire the design reviewer with `swarm{action:"kill", name:"carbon-design"}` and verify `git status -sb` is clean.

## Stage 4: Branch, Kanban `In Progress` & Implementation

1. Run `git status -sb` first so uncommitted or untracked local files (e.g., `.codex-attachments/`, local design mockups, or `docs/reviews/`) are never carried over, overwritten, or staged accidentally. Create a clean branch directly from `origin/main`:
   `<type>/issue-<N>-<short-slug>` (e.g., `feat/issue-56-android-uniffi-core`, `fix/issue-60-unpair-cancel-zeroize`).
2. Move the Kanban card to **`In Progress`**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1" -Action set -Issue <N> -Status "In Progress"
   ```
   *(If work is later aborted or blocked, move Status back to `Todo`.)*
3. Implement minimal, boundary-respecting changes following `AGENTS.md` hard rules (zero `todo!()`, `dbg!()`, `std::thread::sleep`, raw timers outside `extension/src/shared/timers.ts`, non-main `println!`, clipboard/storage APIs, or excuse comments).
4. Supply-chain & dependency checks when adding/updating dependencies:
   - **Rust**: Verify `deny.toml` allowlists (e.g., `MIT`, `Apache-2.0`, `BSD-3-Clause`, `Unicode-3.0`, `Zlib`, plus scoped `MPL-2.0` exceptions for `uniffi*`), advisories (`yanked = "deny"`), bans (`wildcards = "deny"`), and sources (`crates.io` only, no git deps); note that `deny.toml` sets `[graph] all-features = true`, so optional-feature dependencies (`ts-export`, `bindgen-cli`) are also audited. Run `cargo deny --locked check` (if installed) and keep `Cargo.lock` updated for `--locked`.
   - **Extension / Android**: Run `npm audit --audit-level=moderate` (in `extension/`) and `node scripts/check-licenses.mjs` (plus `--android-licenses` after `:app:licensee` when touching Android dependencies).
5. Run targeted checks first, then the unified verification gate:
   - **Windows PowerShell 5.1 & command batching**: Always invoke `npm.cmd` (never `npm`, which is blocked by `npm.ps1` execution policy), run Cargo inside `cmd /c "call C:\BuildTools\VC\Auxiliary\Build\vcvars64.bat >nul 2>&1 & set PATH=%USERPROFILE%\.cargo\bin;%PATH% & ..."` whenever `cargo`/`link.exe` is not on `PATH`, and batch independent verification or git commands into a single shell call instead of sequential one-off turns.
   - **Fast inner loop (mandatory before `verify-all.ps1`)**: Run only affected layer checks (`node scripts/guardrails.mjs`, `node --test scripts/guardrails.test.mjs`, `cargo clippy --locked -p <crate> --all-targets -- -D warnings`, feature-gated checks such as `-p localpass-pc-helper --features ts-export` / `-p localpass-wasm --features bindgen-cli`, `cargo test --locked -p <crate>`, and for `extension/` run `node scripts/build-extension-wasm.mjs` before `npm.cmd run typecheck && npm.cmd run build && npm.cmd test` since `extension/.wasm-pkg/` is gitignored) instead of re-running all 14 TLA+ models on every small edit. **Never** launch `scripts/verify-all.ps1` until every affected fast inner-loop check exits `0`. When Native Messaging DTOs change, regenerate types via `cargo run --locked -p localpass-pc-helper --features ts-export --bin export-ts-types`.
   - **Full gate timing**: When `formal/`, `spec/`, and `scripts/verify-all.ps1` are untouched, run affected fast inner-loop checks + `cargo fmt --all -- --check` + `cargo clippy --locked --workspace --all-targets -- -D warnings` before Stage 5 `carbon-impl`, and run the full 14-model TLC `scripts/verify-all.ps1` **once** after Stage 6 fixes (before Stage 7 re-review / Stage 8 push). Whenever `formal/`, `spec/`, or `scripts/verify-all.ps1` changes, run `scripts/verify-all.ps1` before Stage 5 as well. On Windows PowerShell 5.1, initialize MSVC `vcvars64.bat` in `cmd /c` if `link.exe` is not on `PATH`:
     `cmd /c "call C:\BuildTools\VC\Auxiliary\Build\vcvars64.bat >nul && powershell -ExecutionPolicy Bypass -File scripts/verify-all.ps1"`
   - Otherwise run `powershell -ExecutionPolicy Bypass -File scripts/verify-all.ps1`. Note that `scripts/verify-all.ps1` runs `cargo check --locked --target wasm32-unknown-unknown -p localpass-core -p localpass-wasm`, feature-gated Clippy/`ts-export` drift checks, and `node scripts/build-extension-wasm.mjs` unconditionally.
   - **WASM / `ts-rs` pre-flight**: On `wasm32`, never call panicking RNG (`OsRng.fill_bytes`) or panic on invalid inputs — use `OsRng.try_fill_bytes` + `Result` so WebCrypto failures return structured errors instead of trapping/poisoning the WASM instance and skipping `Zeroizing::drop`. Keep `crates/extension-wasm` submodules under workspace `unsafe_code = "deny"`, placing narrow `#[allow(unsafe_code)]` only on the `#[wasm_bindgen]` bridge in `lib.rs`, and keep generated `extension/src/shared/generated/native-protocol.ts` free of `bigint`.
   - **Workflow YAML duplicate-key check**: Whenever modifying `.github/workflows/*.yml`, inspect `git diff .github/workflows/` to verify there are no duplicate mapping keys (e.g., duplicate `with:` keys when editing repeated `dtolnay/rust-toolchain` steps), because `LP-CI-001` regex checks do not catch duplicate YAML keys rejected by GitHub Actions.
   - **Conditional Android / UniFFI pre-flight verification**: `scripts/verify-all.ps1` does **not** invoke Gradle (it only checks pre-existing traces in `android\app\build\conformance-traces`). When local Android SDK/JDK is available, run `.\android\gradlew.bat -p android testDebugUnitTest compileDebugAndroidTestKotlin :app:licensee --no-daemon`, `node scripts/check-licenses.mjs --android-licenses android/app/build/reports/licensee/androidRelease/artifacts.json`, and `com.localpass.app.conformance.*` (when conformance vectors/specs change). When local Android SDK/JDK is unavailable: (a) regenerate UniFFI Kotlin bindings locally and check generated `Exception` classes for `Throwable.message`/`cause` collisions and mutable-property smart-cast issues, (b) ensure variable-length CBOR byte strings (`> 4096` B) use `deserialize_byte_buf` (not `ciborium::de::Deserializer::deserialize_bytes`) with a `> 4096` B `cargo test` round-trip, and (c) explicitly record the local gap and verify CI Android jobs pass before merge.
   - Inspect `docs/verification/latest-report.md` and confirm every check is **PASS**.

## Stage 5: Independent `carbon` Implementation Review

1. Launch a **fresh** `swarm` worker named `carbon-impl` pinned to **Gemini 4 Carbon** (`workspace: "inherit"`, **without** `fork`) using [carbon-reviewer.md](./references/carbon-reviewer.md) so implementation auditing is independent of both the coordinator and `carbon-design` contexts. Verify via `swarm{action:"status"}` that `carbon-impl` runs on Gemini 4 Carbon.
2. Supply the full audit packet from [carbon-reviewer.md](./references/carbon-reviewer.md) directly in the `brief` (so `carbon-impl` inspects exact scope without guessing paths):
   - `git diff origin/main --stat` output
   - Exact list of all added (including untracked new files), modified, and deleted **absolute file paths**
   - For complex diffs, key inline hunks or a scratch diff file path under `<Artifact Directory Path>/scratch/` readable via `read_file`
   - Exact absolute paths to `Cargo.lock`, `deny.toml`, `scripts/guardrails.mjs`, `docs/FEATURE_MAP.md`, `.github/workflows/ci.yml`, and `docs/verification/latest-report.md`.
3. Read `carbon-impl`'s verdict from the board (`read_board`) and confirm via `git status -sb` that the read-only reviewer made zero edits to the working tree.

## Stage 6: Fix Findings & Local Re-verification

1. Address all `BLOCKER` and `MAJOR` findings (and clean `MINOR` items) from `carbon`.
2. Run `cargo fmt --all` and affected fast inner-loop checks first; once every fast check exits `0`, run `powershell -ExecutionPolicy Bypass -File scripts/verify-all.ps1` (with `cmd /c "... vcvars64.bat ..."` if needed), plus any applicable conditional Android Gradle or supply-chain checks.
3. Inspect `docs/verification/latest-report.md` to confirm **PASS**.

## Stage 7: `carbon` Re-review Loop

1. Keep `carbon-impl` alive in `waiting` state (0 token cost) during Stage 6, then wake it via `post_message` (`@carbon-impl ...`) with the list of fixes, updated **absolute file paths**, refreshed diff summary/hunks (or scratch diff path), and local verification results; await `@coordinator [done]` and inspect via `read_board`.
2. If `carbon-impl` reports any remaining `BLOCKER` or `MAJOR` (or a new regression), return to Stage 6 and repeat.
3. Proceed to Stage 8 **only** when `carbon-impl` returns Verdict **`APPROVE`** with 0 `BLOCKER` and 0 `MAJOR` findings (and `git status -sb` confirms no unintended reviewer edits).

## Stage 8: Commit, PR, CI Watch & Merge

1. Check `git status -sb`. **Never** run `git add -A` or `git add .`. Stage explicit file paths belonging to Issue `#<N>` only (never stage unrelated local untracked files). Note that `docs/verification/latest-report.md` is tracked in git, overwritten by `scripts/verify-all.ps1`, and checked in `.github/PULL_REQUEST_TEMPLATE.md` — stage it intentionally after confirming it reflects the final PASS run. Inspect `git diff --cached --stat` and `git diff --cached` before committing.
2. Commit with a conventional commit message referencing `(#<N>)` and push (`git push -u origin <branch>`). After inspecting `git status -sb` and `git diff --cached --stat`, you may batch `git commit`, `git push`, and `gh pr create --body-file` in a single shell call.
3. Create the PR targeting `main` following `.github/PULL_REQUEST_TEMPLATE.md` with `Closes #<N>` in the body. **Never** pass Markdown via PowerShell double-quoted here-strings (`@"..."@`) + `--body` (PowerShell interprets backticks as escapes); write UTF-8 (no BOM) to a file and pass `--body-file`, then verify with `gh pr view --json body` (see [kanban-gh-commands.md](./references/kanban-gh-commands.md)).
   - *Kanban Status during PR review*: Keep the card in **`In Progress`** on Project `#1` (since Project `#1` uses `Todo` / `In Progress` / `Done`; if an `In Review` option is added later, transition to it via `kanban.ps1`). GitHub automatically links the PR under `Linked pull requests`.
4. Wait ~10s after `git push` (so GitHub Actions registers runs) and watch all CI checks (`gh pr checks <PR_NUMBER> -R heishi1HUMANITY/local-pass --watch --interval 15`).
   - If any CI job fails, inspect `gh run view <run_id> -R heishi1HUMANITY/local-pass --log-failed` and reproduce locally via unit tests before pushing diagnostic commits to the PR branch; once fixed, re-verify, push, and **return to Stage 7** for focused `carbon` re-review via `post_message` to `@carbon-impl` (or spawn a fresh `carbon-impl-2` on Gemini 4 Carbon if `carbon-impl` was already killed) before merging so the `APPROVE` invariant holds for the exact merged commit. **Never merge with failing CI.**
5. Once all CI checks pass and `carbon` has approved the final commit, retire any remaining reviewer worker (`swarm{action:"kill", name:"carbon-impl"}`) and merge the PR (`gh pr merge <PR_NUMBER> -R heishi1HUMANITY/local-pass --merge --delete-branch`).

## Stage 9: Sync `main`, Mandatory Branch/Worktree Cleanup, Kanban `Done` & Final Report

1. **Always delete merged branches and worktrees immediately after PR merge** (never leave merged feature/swarm branches or linked worktrees behind):
   - First, remove any linked worktree created for the PR or swarm workers (`git worktree list`, `git worktree remove <worktree-path>`, `git worktree prune`) — worktrees MUST be removed before deleting their checked-out branches.
   - Switch back to `main`, fast-forward (`git pull --ff-only origin main`), and delete the merged feature branch (and any remaining `swarm-*` branches) locally (`git branch -d <branch>`) and remotely (`if (git ls-remote --heads origin "<branch>") { git push origin --delete "<branch>" }`), followed by `git fetch --prune origin`.
   - Verify cleanup with `git worktree list` (primary checkout only) and `git branch -vv` (no merged feature or `swarm-*` branches remaining).
2. Confirm PR state is `MERGED` and Issue `#<N>` state is `CLOSED`.
3. Move the Kanban card(s) to **`Done`** (and run `kanban.ps1 -Action next` to confirm newly unblocked downstream issues):
   ```powershell
   powershell -ExecutionPolicy Bypass -File "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1" -Action set -Issue <N> -Status "Done"
   powershell -ExecutionPolicy Bypass -File "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1" -Action next
   ```
4. Report to the user: PR link, `carbon` final verdict, CI job summary, Issue/Kanban status, and newly unblocked `READY` ticket(s).
