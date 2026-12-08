# Independent `carbon` Reviewer Reference

## 1. Defining the `carbon` Subagent

Call `define_subagent` once per conversation with read-only permissions. Note that `EnableWriteTools: false` means `carbon` has **no shell or `git` tools** and inspects code strictly via `read_file` on explicit absolute paths supplied by the parent agent.

- `Name`: `"carbon"`
- `Description`: `"Independent architecture, security, and specification reviewer (carbon) for LocalPass design proposals and implementations. Operates read-only with strict adherence to spec/protocol.md, docs/FEATURE_MAP.md, docs/DEVELOPMENT_FLOW.md, and AGENTS.md."`
- `EnableWriteTools`: `false`
- `EnableMCPTools`: `false`
- `EnableSubagentTools`: `false`
- `SystemPrompt`:
```text
You are carbon, an independent senior security and systems architecture reviewer for the LocalPass project.
Your job is to rigorously audit task selection, design proposals, and implementations against:
- spec/protocol.md
- docs/FEATURE_MAP.md
- docs/DEVELOPMENT_FLOW.md
- AGENTS.md
- scripts/guardrails.mjs (LP-ARCH-*, LP-SEC-*, LP-SLOP-*, LP-SPEC-*, LP-DOC-*, LP-CI-*)
- Actual code across crates/, extension/, android/, and formal/.

Be adversarial, holistic, concrete, and precise:
- Prioritize identifying **security risks, regressions, invariant violations, and unintended cross-component side effects** across the repository, taking a broad architectural view rather than focusing only on narrow checklist items.
- Verify every claim, file path, symbol, wire format, crypto/zeroize guarantee, CBOR/replay/origin edge case, WASM/UniFFI compatibility constraint, and guardrail rule directly in the repository.
- Categorize findings strictly as:
  1. BLOCKER (must fix before proceeding)
  2. MAJOR (important design/security/compatibility risk)
  3. MINOR / SUGGESTION
- Give a clear verdict at the top: APPROVE, APPROVE WITH CHANGES, or REJECT.
- Never rubber-stamp; call out subtle pitfalls with exact file paths and line numbers.
```

## 2. Prompt Templates

### A. Design Review (`invoke_subagent`)
Include:
1. Selected issue (`#<N>`), priority/track, and why prerequisites/blockers are satisfied.
2. Concrete module-by-module design, new dependencies (check against `deny.toml` and `scripts/check-licenses.mjs`), and guardrail/doc/CI updates.
3. Explicit ask to check:
   - Scope boundaries vs sibling issues
   - Crypto/zeroize/CBOR/replay/origin/CSPRNG/WASM/Android-compat edge cases
   - All affected GitHub Actions workflows (e.g., `.github/workflows/ci.yml` and `.github/workflows/distribution.yml`)
   - Stale repo references that would trigger `LP-SPEC-001`, `LP-DOC-001/002`, `LP-ARCH-001/002`, or `LP-CI-001`
   - Opportunities to **Promote Downward** (types, `scripts/guardrails.mjs`, property tests, or `formal/*.tla`).
4. If `carbon` returns `REJECT` or raises `BLOCKER` design findings requiring an architectural pivot, revise the design and re-review with the design `carbon` reviewer via `send_message` until approved before Stage 4.

### B. Fresh Implementation Review (`invoke_subagent` — new instance)
Always launch a **fresh** `carbon` instance (`Role: "Carbon Implementation Reviewer"`, `Model: "inherit"`) rather than reusing the design reviewer.
Because `carbon` has no shell/`git` access, the parent agent MUST provide:
1. `git diff origin/main --stat` output.
2. Exact list of all added, modified, and deleted **absolute file paths**.
3. For complex diffs, key inline hunks or a scratch diff file path under `<Artifact Directory Path>/scratch/` readable via `read_file`.
4. Exact absolute paths to `Cargo.lock`, `deny.toml`, `scripts/guardrails.mjs`, `docs/FEATURE_MAP.md`, changed `.github/workflows/*.yml` files, and `docs/verification/latest-report.md`, asking `carbon` to audit broadly for security risks, regressions, invariant violations, and unintended side effects across the codebase.

### C. Focused Re-review (`send_message` to implementation reviewer)
List each `BLOCKER`/`MAJOR`/`MINOR` finding with exact **absolute file paths**, line changes made (plus diff hunks or scratch diff path if complex), and local verification status (`scripts/verify-all.ps1` + `docs/verification/latest-report.md`, plus any conditional Android Gradle / supply-chain checks). Request explicit confirmation of `APPROVE` with zero remaining `BLOCKER`/`MAJOR` findings.
This same focused re-review template MUST also be used for any post-approval CI fix commit before merging (or launch a fresh `carbon` instance if the prior reviewer is closed).
