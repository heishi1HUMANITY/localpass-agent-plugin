# LocalPass Issue Body Templates (English)

## Template A: Security Hotfix / Spec or TLA+ Invariant Defect

```markdown
## Context
- **Feature(s)**: `FEAT-xx`
- **Spec / Formal Reference**: `spec/protocol.md` §X.Y / `formal/LocalPass*.tla` (`InvariantName`) / `LP-SEC-xxx`
- **Affected Code**:
  - `path/to/file.kt:L10-L45`: Describe the exact state race, memory/zeroize lifetime gap, origin/replay edge case, or boundary leak.

## Tasks
- [ ] Implement the fix in `<module>` while preserving `LP-ARCH-001` / `LP-ARCH-002` boundaries.
- [ ] Promote downward: add deterministic enforcement in `<types | scripts/guardrails/<domain>.mjs | property test | formal/*.tla>`.
- [ ] Add regression tests covering both nominal and adversarial/race paths.

## Verification Plan
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify-all.ps1 -Profile affected` (or `-Profile full` when touching cross-cutting `spec/`, `formal/`, or Android conformance inventory)
- [ ] (Only if Android dependencies changed) `.\android\gradlew.bat -p android :app:licensee` + `node scripts/check-licenses.mjs --android-licenses ...`

## Acceptance Criteria
- `<InvariantName>` holds across implementation and tests with zero residual secret/state leak.
- All automated guardrails, affected unit/property/conformance tests, and CI checks pass.
```

---

## Template B: Architecture / Rust Core Unification / Feature

```markdown
## Context
- **Feature(s)**: `FEAT-xx`
- **Goal**: Explain what duplicated logic, boundary, or capability is being unified or added, and which prerequisite issues (e.g., `#54`, `#55`) it builds upon.
- **Constraints**:
  - `crates/localpass-core` must remain pure sync and `wasm32-unknown-unknown` compatible (`LP-ARCH-001`).
  - PC (`crates/pc-helper`, `extension/`) must remain stateless with zero vault/clipboard/storage usage (`LP-SEC-001`).
  - Dependencies must satisfy `deny.toml` and `scripts/check-licenses.mjs` (`LP-CI-001`).

## Tasks
- [ ] ...
- [ ] Update `docs/FEATURE_MAP.md` (and `spec/protocol.md` / `spec/*.json` if wire/crypto surface changes).
- [ ] Add cross-layer unit, property, and conformance tests.

## Acceptance Criteria
- ...
- `scripts/verify-all.ps1` and all CI jobs pass with zero warnings.
```

---

## Template C: Formal Verification / Guardrail / CI Hardening

```markdown
## Context
- **Feature(s)**: `FEAT-xx` (or cross-cutting `Layer 2 / Layer 3` Inverted Pyramid)
- **Gap**: Describe the static-analysis bypass, missing TLA+ model/adapter coverage, or CI supply-chain gap.

## Tasks
- [ ] Add/harden check in `scripts/guardrails.mjs` (`LP-*`) with positive and negative fixture tests in `scripts/guardrails.test.mjs`.
- [ ] (If TLA+ touched) Synchronize `formal/<Model>.tla` + `.cfg`, `scripts/verify-all.ps1`, `.github/workflows/ci.yml`, `docs/FEATURE_MAP.md`, and `docs/verification/tla-coverage-report.md` (`LP-DOC-001`).
- [ ] (If CI touched) Pin all GitHub Actions to 40-char commit SHAs and pass `--locked` / `npm ci` (`LP-CI-001`).

## Acceptance Criteria
- Bypass/gap is deterministically caught by `node scripts/guardrails.mjs` / TLC v1.7.4 / CI.
- `scripts/verify-all.ps1` passes cleanly.
```
