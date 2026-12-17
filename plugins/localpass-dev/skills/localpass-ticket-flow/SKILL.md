---
name: localpass-ticket-flow
description: >-
  Executes the end-to-end LocalPass issue-driven delivery workflow: GitHub
  Projects v2 Kanban ticket selection (Todo / In Progress / Done), risk-tiered
  delivery modes (Fast-Track, Standard, Protocol/Boundary, Wave), spec-aligned
  design, scoped verification gate (-Profile affected / full), focused Gemini 4
  Carbon implementation review, PR creation, CI watch, merge, and cleanup. Use
  when asked to pick, design, implement, review, or deliver a LocalPass issue.
---

# LocalPass Ticket Delivery Flow

This skill runs the end-to-end LocalPass issue-driven engineering loop in strict accordance with `AGENTS.md`, `docs/DEVELOPMENT_FLOW.md` (Inverted Pyramid), `docs/FEATURE_MAP.md`, and `spec/protocol.md` while minimizing redundant context reads, unnecessary review round-trips, and unaffected verification runs.

Helper scripts & reference guides:
- [kanban.ps1](./scripts/kanban.ps1) — Zero-dependency PowerShell helper for critical-path ticket selection (`-Action next`), dependency DAG inspection (`-Action graph`), native GitHub `blocked_by` management (`-Action depend` / `undepend`), and Project `#1` (`LocalPass Roadmap & Security Kanban`) `Status` / `Priority` / `Track` / `Area` / `Milestone` updates.
- [carbon-reviewer.md](./references/carbon-reviewer.md) — Gemini 4 Carbon-pinned `swarm` reviewer protocol, diff-first read discipline, calibrated severity definitions, and review packet templates.
- [kanban-gh-commands.md](./references/kanban-gh-commands.md) — Direct Windows PowerShell `gh.exe` (`-R heishi1HUMANITY/local-pass`) commands for PR creation, CI watching, merging, and Kanban fallback.

Related skills in `localpass-dev`:
- Need to file, split an oversized epic, or re-triage an issue before implementing? Load `localpass-issue-triage`.
- Touching `scripts/guardrails/` (`scripts/guardrails.mjs`), `formal/*.tla`, or `formal/conformance/`? Load `localpass-formal-guardrails`.

---

## Stage 1: Critical-Path Selection & Risk-Tiered Delivery Mode

1. Inspect the active Phase/Milestone `READY` queue and critical path using [kanban.ps1](./scripts/kanban.ps1) (`-Action next` queries native GitHub `blocked_by` dependencies and suggests cohesive Wave bundles in one call):
   ```powershell
   powershell -ExecutionPolicy Bypass -File "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1" -Action next
   ```
   - Use `-Action graph` (or `-Action graph -Mermaid`) when inspecting cross-phase dependency chains, and `-Action board` to verify Kanban Project `#1` columns (`Todo` -> `In Progress` -> `Done`).
   - If the target issue is missing a Milestone or not yet on Project `#1`, register it via `kanban.ps1 -Action add -Issue <N> -Status "Todo" -Milestone <M> ...`.
2. Select the top **`READY NOW`** ticket from `-Action next` (ordered by active Milestone -> `Priority` `P0` > `P1` > `P2` -> longest critical-path length `CP` -> transitive downstream unlocks; never pick a `BLOCKED` issue unless the user explicitly overrides dependencies):
   - **Checkpoint Gate**: If the top `READY` issue is a `[CHECKPOINT]` issue (e.g., real-device dogfooding & Phase Icebox re-triage), execute the dogfooding & re-triage checklist rather than skipping ahead.
   - **Oversized Epic Check**: If the selected issue bundles 3+ independent subsystems (e.g., multi-runtime instrumentation + new TLA+ model adapters + CI runner rewrites spanning >15 files), propose splitting it first via `localpass-issue-triage` unless the user asks to deliver it monolithically.
   - **Choose the Delivery Mode by change risk** (avoiding redundant adversarial design reviews and unaffected verification runs):

     | Mode | When to Use | Stage 3 (`carbon-design`) | Local Verification Gate | Stage 5 (`carbon-impl`) |
     | :--- | :--- | :---: | :--- | :--- |
     | **Fast-Track** | Dependency/lockfile bumps, CI Action SHA updates, docs/comments only, or `<= 50` lines with zero wire/crypto/boundary/TLA+ invariant change | **Skip** | Fast targeted checks + supply-chain audit (`cargo deny`, `npm audit`, `check-licenses.mjs`, `guardrails.mjs`) | **Skip** (enforced by deterministic checks + CI) |
     | **Standard** *(default)* | Normal `P0` / `P1` / `P2` bug fixes, security hotfixes with clear spec invariants, feature work, guardrail rules, or refactors | **Skip** *(design in coordinator, go straight to Stage 4)* | Fast inner loop -> `scripts/verify-all.ps1 -Profile affected` | **Mandatory single-pass diff audit** on Gemini 4 Carbon |
     | **Protocol / Boundary** | New wire/CBOR messages or fields, crypto primitive/key-hierarchy changes, trust-boundary changes, or new/modified `formal/*.tla` safety invariants (or user-requested design review) | **Run** (`gemini-4-carbon-high`) | Fast inner loop -> `scripts/verify-all.ps1 -Profile full` | **Mandatory diff + spec audit** on Gemini 4 Carbon |
     | **Wave** | 2–4 `READY` `P1` or `P2` issues in the same `Area` (from `SUGGESTED WAVE BUNDLES`), or a Dependabot batch | **Skip** (unless Protocol/Boundary) | One unified `-Profile affected` (or Fast-Track for pure dep batch) | One unified `carbon-impl` pass (skipped for pure dep batch) |

   - Check local toolchain prerequisites (`JAVA_HOME` / `ANDROID_HOME` when considering Android tickets) and read the full issue body (`gh issue view <N> -R heishi1HUMANITY/local-pass`) **before** reading source files.
3. **Checkpoint (unless waived by the user)**: Report the selected ticket(s) and chosen Delivery Mode at Stage 1 when requested (or after Stage 3 only when running **Protocol / Boundary Mode**).

## Stage 2: Targeted Spec-Aligned Design (Low-Context Read Discipline)

1. Read **only** the canonical slices relevant to the ticket's `FEAT-xx` and `Area` (never load whole monolithic files blindly):
   - Batch independent `read_file` / search calls in parallel in a single turn.
   - `AGENTS.md` (short) and `docs/DEVELOPMENT_FLOW.md` (only when verification/pyramid rules are touched).
   - `docs/FEATURE_MAP.md`: Read the top summary index (`StartLine=1, EndLine=30`) first, then slice **only** the target `## FEAT-0X` section (~25–35 lines) rather than loading all 9 features.
   - `spec/protocol.md`: Search (`rg -n` / `Select-String`) and slice only the relevant protocol/crypto/save section (`<= 120` lines).
   - `scripts/guardrails/`: When checking or adding `LP-*` rules, read **only** the matching domain module under `scripts/guardrails/` (`arch.mjs`, `android.mjs`, `security-slop.mjs`, or `spec-docs-ci.mjs`) and its matching domain test file (`scripts/guardrails/<domain>.test.mjs`) rather than loading every guardrail module.
   - Inspect `deny.toml`, `scripts/check-licenses.mjs`, and `.github/workflows/*.yml` **only** when dependencies, build scripts, or CI workflows are touched.
2. Sync with `origin/main` (`git fetch origin`) so lockfiles (`Cargo.lock`, `extension/package-lock.json`), CI SHA pins (`LP-CI-001`), and recent changes are respected.
3. Formulate a concise design covering:
   - Target `FEAT-xx` ID(s), crate/context boundaries (`LP-ARCH-001/002`), and security/crypto/zeroize/origin/replay/CSPRNG invariants (`LP-SEC-001..005`, `LP-SPEC-001`).
   - **Promote Downward** target (types, `scripts/guardrails/*.mjs` + unit test, property test, or `formal/*.tla` + conformance trace).
   - Scoped verification commands to run.

## Stage 3: Conditional `carbon` Design Review (**Protocol / Boundary Mode Only**)

*Skip Stage 3 completely in **Fast-Track**, **Standard**, and non-protocol **Wave** modes — proceed directly from Stage 2 to Stage 4.*

1. When in **Protocol / Boundary Mode** (or when explicitly requested by the user), use the `swarm` tool as specified in [carbon-reviewer.md](./references/carbon-reviewer.md) pinned to **Gemini 4 Carbon (`gemini-4-carbon-high`)**.
2. Call `swarm{action:"models", all:true}` (stop and ask the user if unavailable or out of quota — never silently downgrade), set `swarm{action:"title", title:"Issue #<N> carbon review"}`, and spawn `carbon-design` (`workspace: "inherit"`, no `fork`) with the concise design review packet and exact narrow file/spec line ranges. End the turn and await `@coordinator [done]`.
3. Resolve any `BLOCKER` or `MAJOR` design flaws (revising via `post_message` to `@carbon-design` only if `REJECT` or architectural `BLOCKER`s were raised), then retire `carbon-design` via `swarm{action:"kill", name:"carbon-design"}` and verify `git status -sb` is clean.

## Stage 4: Branch, Kanban `In Progress`, Implementation & Scoped Verification

1. Run `git status -sb` first so untracked local files are never carried over. Create a clean branch from `origin/main`:
   - Single issue: `<type>/issue-<N>-<short-slug>` (e.g., `fix/issue-100-popup-field-token`)
   - Wave bundle: `wave/<prio>-<area>-<short-slug>` (e.g., `wave/p2-extension-save-receipts`)
2. Move the Kanban card(s) to **`In Progress`**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1" -Action set -Issue <N> -Status "In Progress"
   ```
   *(If work is later aborted or blocked, move Status back to `Todo`.)*
3. Implement minimal, boundary-respecting changes following `AGENTS.md` hard rules (zero `todo!()`, `dbg!()`, `std::thread::sleep`, raw timers outside `extension/src/shared/timers.ts`, non-main `println!`, clipboard/storage APIs, or excuse comments).
   - **WASM / `ts-rs` invariants**: On `wasm32`, use `OsRng.try_fill_bytes` + `Result` (never panicking RNG/unwrap). Keep `crates/extension-wasm` submodules under `unsafe_code = "deny"` (narrow `#[allow(unsafe_code)]` only on the `#[wasm_bindgen]` bridge in `lib.rs`), and regenerate `native-protocol.ts` via `cargo run --locked -p localpass-pc-helper --features ts-export --bin export-ts-types` (free of `bigint`) whenever Native Messaging DTOs change.
   - **Workflow YAML check**: When modifying `.github/workflows/*.yml`, inspect `git diff .github/workflows/` to ensure zero duplicate YAML mapping keys and 40-char SHA pins (`LP-CI-001`).
4. Supply-chain checks (**only when adding/updating dependencies**):
   - **Rust**: Check `deny.toml` allowlists (`[graph] all-features = true`), keep `Cargo.lock` synced, and run `cargo deny --locked check` (if installed).
   - **Extension**: Run `npm.cmd audit --audit-level=moderate` (in `extension/`) and `node scripts/check-licenses.mjs`.
   - **Android**: Run `.\android\gradlew.bat -p android :app:licensee` and `node scripts/check-licenses.mjs --android-licenses android/app/build/reports/licensee/androidDebug/artifacts.json` + `androidRelease/artifacts.json`.
5. Run targeted fast checks first, then the **scoped** verification gate:
   - **Windows PowerShell 5.1 & batching**: Invoke `npm.cmd` (never `npm`), wrap Cargo with `cmd /c "call C:\BuildTools\VC\Auxiliary\Build\vcvars64.bat >nul 2>&1 & set PATH=%USERPROFILE%\.cargo\bin;%PATH% & ..."` only if `cargo`/`link.exe` is missing from `PATH`, and batch independent commands in one shell call.
   - **Step A — Fast inner loop (during edits)**: Run only the directly touched unit test / linter:
     - Guardrails: `node scripts/guardrails.mjs` and `node --test scripts/guardrails/<domain>.test.mjs` (< 2s)
     - Rust crate: `cargo clippy --locked -p <crate> --all-targets -- -D warnings` and `cargo test --locked -p <crate>`
     - Extension: `node scripts/build-extension-wasm.mjs` (if `.wasm-pkg` is absent or Rust WASM changed), then `npm.cmd run typecheck && npm.cmd run build && npm.cmd test` in `extension/`
     - Android: `.\android\gradlew.bat -p android testDebugUnitTest --tests "com.localpass.app.<TargetTest>"` (allowing Gradle Daemon locally)
     - Single TLA+ model: run TLC on `<Model>.tla` only (see `localpass-formal-guardrails`).
   - **Step B — Pre-review verification gate (run only what is needed)**:
     - **Fast-Track Mode**: Step A checks + supply-chain checks above are sufficient; skip `scripts/verify-all.ps1` and proceed directly to Stage 8!
     - **Standard / Wave Mode**: Once Step A passes, run the **affected-only** gate (concise summary output, skipping unaffected Android/TLA+/Rust/Extension layers automatically):
       ```powershell
       powershell -ExecutionPolicy Bypass -File scripts/verify-all.ps1 -Profile affected
       ```
       *(If local Android SDK/JDK is unavailable on an Android-affecting change, pass `-Profile no-android`, check UniFFI Kotlin bindings / `> 4096` B CBOR `deserialize_byte_buf` tests locally, and verify CI `android-unit-tests` + `formal-conformance` before merging.)*
     - **Protocol / Boundary Mode** (or changes to `scripts/verify-all*.ps1` / `scripts/generate-qa-report.mjs` / cross-cutting `formal/` + multi-runtime adapters): Run `powershell -ExecutionPolicy Bypass -File scripts/verify-all.ps1 -Profile full`. Note that `-Profile full` **already** builds `localpass-core-ffi`, executes Gradle `testDebugUnitTest` (emitting fresh Android traces), runs all 14 TLA+ models + generation matrix in parallel, and runs `validate-android-traces.mjs` — **never** run a duplicate standalone `gradlew.bat testDebugUnitTest --no-daemon` on top of `-Profile full`!

## Stage 5: Focused `carbon` Implementation Review (**Standard / Protocol / Wave Modes**)

*Skip Stage 5 in **Fast-Track Mode** (proceed directly to Stage 8).*

1. Write the unified diff against `origin/main` to `<Artifact Directory Path>/scratch/issue-<N>.patch` (`git diff origin/main` + explicit contents/paths of any untracked new files) so the reviewer can read a single patch file instead of re-reading entire repository files.
2. Launch a fresh `swarm` worker named `carbon-impl` pinned to **Gemini 4 Carbon (`gemini-4-carbon-high`)** (`workspace: "inherit"`, no `fork`) following [carbon-reviewer.md](./references/carbon-reviewer.md):
   - Pass the scratch patch file path, `git diff origin/main --stat`, exact added/modified/deleted absolute file paths, target `FEAT-xx` section reference, and local verification summary.
   - Verify via `swarm{action:"status"}` that `carbon-impl` runs on Gemini 4 Carbon.
3. Read `carbon-impl`'s verdict from the board (`read_board`) and confirm via `git status -sb` that the read-only reviewer made zero edits to the working tree.
4. **Fast Exit**: If `carbon-impl` returns **`APPROVE`** (or `APPROVE WITH CHANGES` with **0 `BLOCKER` and 0 `MAJOR` findings**), skip Stages 6–7 and proceed directly to Stage 8 (only apply trivial, zero-risk `MINOR` cleanups if worthwhile; otherwise leave out-of-scope suggestions out).

## Stage 6: Fix `BLOCKER` / `MAJOR` Findings & Scoped Re-verification

*Run only if Stage 5 reported `>= 1` `BLOCKER` or `MAJOR` finding.*

1. Address all `BLOCKER` and `MAJOR` findings (and any directly adjacent `MINOR` items in the same hunk).
2. Re-run `cargo fmt --all` (if Rust changed), fast inner-loop tests for the edited files, and `scripts/verify-all.ps1 -Profile affected` (or `-Profile full` only in Protocol / Boundary Mode).

## Stage 7: Focused `carbon` Re-review

*Run only after Stage 6 fixes (or post-PR commits that alter runtime/security/formal logic).*

1. Refresh `<Artifact Directory Path>/scratch/issue-<N>-fix.patch` (showing the delta since Stage 5 or refreshed full patch) and wake the waiting `carbon-impl` worker via `post_message` (`@carbon-impl ...`) with the exact fixes and verification summary; await `@coordinator [done]` and read via `read_board`.
2. Repeat Stage 6–7 only if a `BLOCKER` or `MAJOR` remains. Once `carbon-impl` confirms 0 `BLOCKER` and 0 `MAJOR`, proceed to Stage 8.

## Stage 8: Commit, PR, CI Watch & Merge

1. Check `git status -sb`:
   - **Do NOT commit timestamp/scoped-run churn in `docs/verification/latest-report.md`** unless the issue explicitly modifies verification reporting or the TLA+ model inventory (`git checkout -- docs/verification/latest-report.md` before staging so concurrent PRs never conflict and `-Profile affected` runs cleanly).
   - **Never** run `git add -A` or `git add .`; stage explicit file paths belonging to the issue/wave only. Inspect `git diff --cached --stat`.
2. Commit with a conventional commit message referencing `(#<N>)` (or `(#A, #B)` in Wave Mode), push (`git push -u origin <branch>`), and create the PR targeting `main` using `--body-file` (UTF-8 no BOM in `$env:TEMP`; see [kanban-gh-commands.md](./references/kanban-gh-commands.md)) with `Closes #<N>` in the body.
3. Wait ~10s after `git push` and watch CI checks (`gh pr checks <PR_NUMBER> -R heishi1HUMANITY/local-pass --watch --interval 15`):
   - **Transient infra failures** (e.g., Maven Central HTTP 429, runner network glitch): rerun failed jobs via `gh run rerun <run_id> -R heishi1HUMANITY/local-pass --failed` — zero code changes, zero re-review.
   - **Non-runtime CI fixes** (e.g., formatting, workflow YAML syntax, doc link): fix locally, run the relevant fast check, and push — **no** Stage 7 `carbon-impl` re-review required.
   - **Runtime / security / crypto / TLA+ code fixes**: reproduce via unit test, fix, run `-Profile affected`, push, and send the delta hunk to `@carbon-impl` (Stage 7) before merging. **Never merge with failing CI.**
4. Once all required CI checks pass, retire any live reviewer worker (`swarm{action:"kill", name:"carbon-impl"}`) and merge (`gh pr merge <PR_NUMBER> -R heishi1HUMANITY/local-pass --merge --delete-branch`).

## Stage 9: Sync `main`, Mandatory Branch/Worktree Cleanup, Kanban `Done` & Final Report

1. **Delete merged branches and worktrees immediately**:
   - Remove any linked worktree first (`git worktree list`, `git worktree remove <path>`, `git worktree prune`).
   - Switch to `main`, fast-forward (`git pull --ff-only origin main`), delete the merged local branch (`git branch -d <branch>`) and remote branch if still present, and run `git fetch --prune origin`.
   - Confirm clean state with `git worktree list` and `git branch -vv`.
2. Confirm PR is `MERGED` and Issue(s) are `CLOSED`, move Kanban card(s) to **`Done`**, and check newly unblocked issues:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1" -Action set -Issue <N> -Status "Done"
   powershell -ExecutionPolicy Bypass -File "C:/Users/iwann/git/localpass-agent-plugin/plugins/localpass-dev/skills/localpass-ticket-flow/scripts/kanban.ps1" -Action next
   ```
3. Report concisely to the user: PR link, Delivery Mode, `carbon` verdict (if applicable), CI status, and next `READY` ticket(s).
