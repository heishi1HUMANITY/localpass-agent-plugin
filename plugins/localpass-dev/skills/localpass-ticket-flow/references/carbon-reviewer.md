# Independent `carbon` Reviewer Reference (Gemini 4 Carbon via `swarm`)

## 1. Model Pinning & `swarm` Lifecycle Rules

This skill **explicitly instructs** calling the `swarm` tool to run independent `carbon` reviewers pinned to **Gemini 4 Carbon**. Do **not** use `invoke_subagent(..., Model: "inherit")` for `carbon` reviews, because `invoke_subagent` only accepts tier aliases (`inherit` / `flash_lite` / `flash` / `pro`) and silently downgrades to lightweight executor models during Orchestrator execution turns.

1. **Discover and pin Gemini 4 Carbon**:
   - Call `swarm{action:"models", all:true}` before spawning the first reviewer.
   - Select the exact **Gemini 4 Carbon (High)** model string reported by `models` (`gemini-4-carbon-high`) and keep **High** pinned across Stage 3 design review, Stage 5 implementation audit, and Stage 7 re-review to preserve full security-audit rigor (never downgrade to Medium).
   - **Never silently downgrade**: If Gemini 4 Carbon is unavailable or out of quota, **stop and report to the user** (including any `quota_resets` info from `models`) and ask how to proceed rather than substituting a weaker model.
   - If the current surface/mode refuses `swarm` (for example, if Plan mode blocks `swarm`), hand off or inform the user instead of silently downgrading.
2. **Keep the swarm minimal (reviewer-only)**:
   - Call `swarm{action:"title", title:"Issue #<N> carbon review"}` once when starting the first review.
   - Do **not** spawn `narrator`, `monitor`, or coding workers.
   - Always pass `workspace: "inherit"` and **omit `fork`** so each reviewer starts from a clean, independent context.
   - Verify via `swarm{action:"status"}` that the worker is running on Gemini 4 Carbon.
3. **Board timing & sequence cursor**:
   - **One-turn-late board tools**: `post_message`, `read_board`, and `swarm_wait` become available on the turn *after* the first `swarm{action:"add"}`. On the turn that calls the first `swarm{action:"add"}`, end the turn without looking for board tools; the worker's `@coordinator [done]` post wakes the coordinator automatically.
   - On subsequent turns, track the highest seen board `seq` and pass `since: <last_seq>` to `read_board` / `swarm_wait`.
4. **Worker naming & cleanup**:
   - Stage 3 (Design Review): `name: "carbon-design"`. Once design is approved, retire it with `swarm{action:"kill", name:"carbon-design"}`.
   - Stage 5 / 7 (Implementation Review): `name: "carbon-impl"`. Keep it `waiting` (0 token cost) during Stage 6 fixes and CI watch; wake it with `post_message{text:"@carbon-impl ..."}`. Once PR CI passes and final approval is complete, retire it with `swarm{action:"kill", name:"carbon-impl"}`.
   - Because killed worker names cannot be reused in the same swarm, if a fresh replacement is ever needed after a kill, name it `carbon-impl-2` (`-3`, etc.).
5. **Defense-in-depth read-only guardrail**:
   - Swarm workers retain workspace tools, so every `brief` MUST include the **STRICT READ-ONLY** block below.
   - After every review reply (before staging/committing), run `git status -sb` in the coordinator to confirm the reviewer left the working tree untouched.

## 2. Standard `carbon` Reviewer Brief Header

Include this header verbatim at the top of every `carbon-design` and `carbon-impl` `brief`:

```text
You are carbon, an independent senior security and systems architecture reviewer for the LocalPass project.

STRICT READ-ONLY CONSTRAINT:
- You MUST NOT edit, write, create, delete, stage, commit, or modify any files, nor run mutating shell/git/gh commands.
- You may ONLY inspect repository files and diffs read-only (e.g., `read_file`, read-only searches, or read-only `git diff` / `git status` if needed).
- Never add helpers or post to anyone other than `@coordinator`.

Audit rigorously against:
- spec/protocol.md
- docs/FEATURE_MAP.md
- docs/DEVELOPMENT_FLOW.md
- AGENTS.md
- scripts/guardrails.mjs (LP-ARCH-*, LP-SEC-*, LP-SLOP-*, LP-SPEC-*, LP-DOC-*, LP-CI-*)
- Actual code across crates/, extension/, android/, and formal/.

Be adversarial, holistic, concrete, and precise:
- Prioritize identifying **security risks, regressions, invariant violations, and unintended cross-component side effects** across the repository, taking a broad architectural view rather than focusing only on narrow checklist items.
- Verify every claim, file path, symbol, wire format, crypto/zeroize guarantee, CBOR/replay/origin edge case, WASM/UniFFI compatibility constraint, and guardrail rule directly in the repository.
  - **Diff-First & Batched Read Discipline**: Start from the unified diff (`scratch/*.patch`) when provided; batch parallel `read_file` calls with narrow `StartLine`/`EndLine` slices only where surrounding context is needed, and avoid re-reading entire unchanged files or test files already shown in full in the diff.
- Categorize findings strictly as:
  1. BLOCKER (must fix before proceeding)
  2. MAJOR (important design/security/compatibility risk)
  3. MINOR / SUGGESTION
- Give a clear verdict at the top: APPROVE, APPROVE WITH CHANGES, or REJECT.
- Never rubber-stamp; call out subtle pitfalls with exact file paths and line numbers.
- When finished, post your full structured review to the board starting with `@coordinator [done]` (Verdict, Summary, Findings, Spec & Guardrail Checklist, Verification Check).
```

## 3. Review Packet Templates

### A. Stage 3 — Design Review (`swarm{action:"add", name:"carbon-design", model:"<Gemini 4 Carbon>", workspace:"inherit", brief:...}`)
Append to the standard header:
1. Selected issue (`#<N>`), priority/track, and why prerequisites/blockers are satisfied.
2. Concrete module-by-module design, new dependencies (checked against `deny.toml` and `scripts/check-licenses.mjs`), and guardrail/doc/CI updates.
3. Exact absolute paths to directly affected files and the specific spec sections to inspect (omit peripheral files).
4. Explicit ask to check:
   - Scope boundaries vs sibling issues
   - Crypto/zeroize/CBOR/replay/origin/CSPRNG/WASM/Android-compat edge cases
   - All affected GitHub Actions workflows (e.g., `.github/workflows/ci.yml` and `.github/workflows/distribution.yml`)
   - Stale repo references that would trigger `LP-SPEC-001`, `LP-DOC-001/002`, `LP-ARCH-001/002`, or `LP-CI-001`
   - Opportunities to **Promote Downward** (types, `scripts/guardrails.mjs`, property tests, or `formal/*.tla`).
5. If `carbon-design` returns `REJECT` or raises `BLOCKER` findings requiring revision, revise the design and post `@carbon-design <revised design; reply with '@coordinator [done]'>` via `post_message` until approved. Then `swarm{action:"kill", name:"carbon-design"}`.

### B. Stage 5 — Fresh Implementation Review (`swarm{action:"add", name:"carbon-impl", model:"<Gemini 4 Carbon>", workspace:"inherit", brief:...}`)
Always spawn a **fresh** `carbon-impl` worker (no `fork`) rather than reusing `carbon-design`.
Append to the standard header:
1. Issue `#<N>` requirements and acceptance criteria.
2. `git diff origin/main --stat` output.
3. Exact list of all added (explicitly call out untracked new files since `git diff origin/main` excludes them), modified, and deleted **absolute file paths**.
4. For complex diffs, key inline hunks or a scratch diff file path under `<Artifact Directory Path>/scratch/` readable via `read_file`.
5. Exact absolute paths to `docs/FEATURE_MAP.md`, `docs/verification/latest-report.md`, and `scripts/guardrails.mjs` — plus `Cargo.lock`, `deny.toml`, or changed `.github/workflows/*.yml` files **only when dependencies or workflows changed** in `git diff origin/main --name-only` — asking `carbon-impl` to audit broadly for security risks, regressions, invariant violations, and unintended side effects across the codebase.

### C. Stage 7 — Focused Re-review (`post_message` to `@carbon-impl`)
Post:
`@carbon-impl` followed by each `BLOCKER`/`MAJOR`/`MINOR` finding with exact **absolute file paths**, line changes made (plus diff hunks or refreshed scratch diff path), local verification status (`scripts/verify-all.ps1` + `docs/verification/latest-report.md`, plus any conditional Android Gradle / supply-chain checks), and an instruction to reply starting with `@coordinator [done]` confirming `APPROVE` with zero remaining `BLOCKER`/`MAJOR` findings.
This same focused re-review flow MUST also be used for any post-approval CI fix commit before merging (wake `@carbon-impl`, or spawn `carbon-impl-2` on Gemini 4 Carbon if `carbon-impl` was already killed).
