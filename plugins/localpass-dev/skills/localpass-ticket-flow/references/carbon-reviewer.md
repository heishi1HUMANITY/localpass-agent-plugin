# Independent `carbon` Reviewer Reference (Gemini 4 Carbon via `swarm`)

## 1. Model Pinning, When to Invoke & `swarm` Lifecycle

This skill uses the `swarm` tool to run independent security/architecture audits pinned to **Gemini 4 Carbon (`gemini-4-carbon-high`)**. Never use `invoke_subagent(..., Model: "inherit")` for `carbon` reviews, because `invoke_subagent` tier aliases can silently inherit lighter executor models.

1. **Risk-Tiered Invocation (Eliminating Redundant Cold Starts)**:
   - **Fast-Track Mode**: Skip both `carbon-design` and `carbon-impl`.
   - **Standard Mode & Wave Mode (default)**: **Skip `carbon-design` (Stage 3)** and run **only `carbon-impl` (Stage 5)** on the actual unified diff (`scratch/issue-<N>.patch`) + verification summary. Auditing real code + tests once catches concrete bugs without paying twice for cold-start spec/repo loading.
   - **Protocol / Boundary Mode**: Run `carbon-design` (Stage 3) when introducing/modifying wire protocol messages, CBOR schemas, cryptographic primitives/key hierarchies, trust boundaries, or `formal/*.tla` safety invariants (or when explicitly requested by the user), followed by `carbon-impl` (Stage 5).
2. **Discover and pin Gemini 4 Carbon**:
   - Call `swarm{action:"models", all:true}` once before spawning the first reviewer in the session.
   - Select `gemini-4-carbon-high` (Gemini 4 Carbon High). **Never silently downgrade**: if unavailable or out of quota, stop, report `quota_resets` to the user, and ask how to proceed.
3. **Minimal reviewer-only swarm**:
   - Call `swarm{action:"title", title:"Issue #<N> carbon review"}` once when starting the first review.
   - Do **not** spawn `narrator`, `monitor`, or coding workers.
   - Pass `workspace: "inherit"` and omit `fork` so the reviewer audits independently.
   - **One-turn-late board tools**: `post_message`, `read_board`, and `swarm_wait` appear on the turn *after* the first `swarm{action:"add"}`. End the turn immediately after the first `add`; `@coordinator [done]` wakes the coordinator automatically. Track board `seq` and pass `since: <last_seq>` on subsequent `read_board` calls.
4. **Worker lifecycle & defense-in-depth read-only check**:
   - Keep `carbon-impl` in `waiting` state (0 token cost) until the PR merges in case a runtime/security fix requires a focused delta check; retire with `swarm{action:"kill", name:"carbon-impl"}` before/at merge.
   - Every `brief` MUST include the **STRICT READ-ONLY CONSTRAINT** below, and the coordinator MUST check `git status -sb` after every review reply.

---

## 2. Standard `carbon` Reviewer Brief Header (Diff-First & Calibrated Severity)

Include this header at the top of `carbon-impl` (and conditional `carbon-design`) briefs:

```text
You are carbon, an independent senior security and systems architecture reviewer for LocalPass.

STRICT READ-ONLY CONSTRAINT:
- You MUST NOT edit, write, create, delete, stage, commit, or modify any files, nor run mutating shell/git/gh commands.
- You may ONLY inspect repository files and scratch patch files read-only (`read_file` / read-only search).
- Never add helpers or post to anyone other than `@coordinator`.

DIFF-FIRST & LOW-TOKEN READ DISCIPLINE (MANDATORY):
1. Read the provided `<Artifact Directory Path>/scratch/issue-<N>.patch` file FIRST. Do NOT re-read unchanged files or new test files already shown in full in the patch.
2. Batch parallel `read_file` calls using narrow `StartLine`/`EndLine` slices (<= 150 lines) ONLY where surrounding caller/callee context or invariant definitions are needed to verify cross-component behavior.
3. Never read monolithic files in full: for `docs/FEATURE_MAP.md`, read only the target `## FEAT-0X` section (~30 lines); for `scripts/guardrails/`, read only the touched domain module (`arch.mjs`, `android.mjs`, `security-slop.mjs`, or `spec-docs-ci.mjs`); for `spec/protocol.md`, slice only the referenced section.

CALIBRATED SEVERITY & VERDICT RULES:
- Prioritize real security vulnerabilities, spec/TLA+ invariant violations, memory/zeroize lifetime leaks, origin/replay/CBOR/CSPRNG bugs, crate/context boundary violations (`LP-ARCH-*`, `LP-SEC-*`), WASM/UniFFI panics or incompatibilities, and missing regression tests.
- Categorize findings strictly:
  1. BLOCKER — Exploitable security flaw, broken build/test/guardrail, spec/TLA+ safety violation, or secret persistence/leak.
  2. MAJOR — Concrete edge-case bug, race condition, boundary/zeroize gap, or missing required Promote-Downward test for the ticket's bug class.
  3. MINOR — Optional polish, style nits, or out-of-scope hardening ideas.
- Do NOT inflate stylistic preferences or out-of-scope suggestions to MAJOR just to avoid approving. If all ticket requirements, security invariants, and verification checks hold with 0 BLOCKER and 0 MAJOR issues, return Verdict: `APPROVE` (even if noting optional MINOR items).
- Post your review starting with `@coordinator [done]` (Verdict, Concise Summary, Findings with exact file:line, Invariant Check).
```

---

## 3. Review Packet Templates

### A. Stage 5 — Implementation Review (`carbon-impl`, Standard / Wave / Protocol Modes)
1. First write the diff to `<Artifact Directory Path>/scratch/issue-<N>.patch` (plus any untracked new file paths/contents).
2. Append to the standard header:
   - Issue `#<N>` (or Wave `#A, #B`) acceptance criteria and target `FEAT-xx` ID(s) (with exact line range in `docs/FEATURE_MAP.md` and `spec/protocol.md` if applicable).
   - Path to `<Artifact Directory Path>/scratch/issue-<N>.patch` and `git diff origin/main --stat` output.
   - Exact list of added, modified, and deleted **absolute file paths** (include `Cargo.lock`, `deny.toml`, or `.github/workflows/*.yml` **only** when modified).
   - Scoped verification results (`scripts/verify-all.ps1 -Profile affected` or `-Profile full` summary).

### B. Stage 7 — Focused Delta Re-review (`post_message` to `@carbon-impl`)
*Invoke **only** when Stage 5 raised `>= 1` `BLOCKER`/`MAJOR` finding, or when a post-PR commit modified runtime/security/crypto/TLA+ logic (never for 0-MAJOR reviews, transient CI reruns, or formatting/YAML-only CI fixes).*
- Write only the fix delta to `<Artifact Directory Path>/scratch/issue-<N>-fix.patch` and post `@carbon-impl` with:
  1. Point-by-point resolution of each `BLOCKER`/`MAJOR` finding (`file:line`).
  2. Path to `scratch/issue-<N>-fix.patch` and updated verification pass summary.
  3. Request to reply starting with `@coordinator [done]` confirming `APPROVE` (0 remaining `BLOCKER`/`MAJOR`).

### C. Conditional Stage 3 — Protocol / Boundary Design Review (`carbon-design`)
*Invoke **only** in Protocol / Boundary Mode.*
- Append to the standard header (omitting patch step 1):
  1. Issue `#<N>` goal and exact wire/crypto/trust-boundary/TLA+ invariant changes proposed.
  2. Exact absolute paths and narrow line ranges of affected files, `spec/protocol.md` sections, and `formal/*.tla` models.
  3. Ask to check strictly for protocol/crypto/zeroize/replay/origin flaws, cross-runtime compatibility (Rust / WASM / UniFFI Kotlin), and `LP-SPEC-001` / `LP-DOC-001` impact.
