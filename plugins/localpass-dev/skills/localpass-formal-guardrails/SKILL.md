---
name: localpass-formal-guardrails
description: >-
  Authors, updates, and verifies LocalPass Layer 2 static guardrails
  (scripts/guardrails.mjs + scripts/guardrails.test.mjs), Layer 3 TLA+ formal
  models (14 specs in formal/*.tla + .cfg with TLC v1.7.4), 4-file model/doc
  synchronization (LP-DOC-001/002, LP-SPEC-001, LP-CI-001), and bidirectional
  TLA+ conformance adapters/scenarios (formal/conformance/). Use when promoting
  a bug downward or modifying protocol, TLA+, conformance, or guardrail files.
---

# LocalPass Formal Verification & Guardrails Runbook

LocalPass follows the **Inverted Pyramid** (`docs/DEVELOPMENT_FLOW.md`): whenever a recurring bug, review finding, or security edge case appears, **Promote Downward** into types, `scripts/guardrails.mjs`, property tests, or `formal/*.tla` rather than adding prose to `AGENTS.md`.

---

## 1. Adding or Hardening a Guardrail Rule (`scripts/guardrails.mjs`)

Existing rule families:
- `LP-ARCH-001` (Rust crate dependency boundaries: `pc-helper`, `localpass-core`, `localpass-transport`, `localpass-vault`, `localpass-core-ffi`, `localpass-wasm`)
- `LP-ARCH-002` (MV3 extension `content` / `background` / `popup` isolation, including content-script ban on importing WASM or core `origin`/`password-generator`)
- `LP-SEC-001` (MV3 permissions, `extension_pages` `'wasm-unsafe-eval'` CSP, no `.wasm` in `web_accessible_resources`, zero clipboard/storage/innerHTML/eval)
- `LP-SEC-002` (Android `AndroidManifest.xml`, `KeystoreManager`, `SensitiveWindow`, `SensitiveSurfaceCoordinator`, `BiometricPrompt.CryptoObject`, external `Intent` ban on `MainActivity`, encrypted `PairingStore`)
- `LP-SEC-003` (Extension popup sender verification)
- `LP-SEC-004` (Conformance fixture/scenario/runner secret & synthetic-host hygiene)
- `LP-SEC-005` (CSPRNG enforcement & test-RNG isolation in production TS/Kotlin and Rust `extension-wasm`/`password_gen.rs`)
- `LP-SLOP-001` (Bans raw `setTimeout`/`setInterval` outside `timers.ts`, non-main `println!`/`print!`, `std::thread::sleep`, `todo!()`, `dbg!()`, `HACK:`/`FIXME:`/`workaround`)
- `LP-SPEC-001` (Protocol & save constant sync across `spec/protocol.md`, Rust, Android `uniffi.localpass_core_ffi`, Extension WASM delegation, and `// @generated` `native-protocol.ts` re-exports)
- `LP-DOC-001` (14 TLA+ model & `.cfg` sync across 4 files + `docs/FEATURE_MAP.md` link/path/rule/operator/property integrity)
- `LP-DOC-002` (English-only repository `.md` files except root `README.ja.md`)
- `LP-CI-001` (40-char SHA-pinned GitHub Actions, `--locked` Cargo across workflows/scripts/`build-extension-wasm.mjs`/`run-scenarios.mjs`, `npm ci`, `./android/gradlew`, committed `Cargo.lock`)

### Modular Guardrails Layout (`scripts/guardrails/`)
`scripts/guardrails.mjs` is a thin CLI entrypoint and barrel re-exporter over domain modules so you only read and test the 15–35 KB domain file you are modifying:
- `scripts/guardrails/shared.mjs` — File walkers, comment/literal maskers (`stripRustTestSection`, `stripTsComments`, `stripKotlinComments`, `stripXmlComments`, `stripPsComments`), and Markdown/TLA+ parsers
- `scripts/guardrails/arch.mjs` — `LP-ARCH-001`, `LP-ARCH-002`, `LP-SEC-001` (extension boundaries), `LP-SEC-003` + `scripts/guardrails/arch.test.mjs`
- `scripts/guardrails/android.mjs` — `LP-SEC-002` (`SENSITIVE_ACTIVITIES`, Manifest, Keystore, SensitiveWindow, PairingStore) + `scripts/guardrails/android.test.mjs`
- `scripts/guardrails/security-slop.mjs` — `LP-SEC-001` (installer), `LP-SEC-004`, `LP-SEC-005`, `LP-SLOP-001` + `scripts/guardrails/security-slop.test.mjs`
- `scripts/guardrails/spec-docs-ci.mjs` — `LP-SPEC-001`, `LP-DOC-001`, `LP-DOC-002`, `LP-CI-001` + `scripts/guardrails/spec-docs-ci.test.mjs`

### Procedure
1. Read **only** the target `scripts/guardrails/<domain>.mjs` (and `shared.mjs` if adding a helper) — never read all modules when modifying one rule family.
2. Strip comments/literals before scanning code so comments or `#[cfg(test)]` sections do not trigger false positives or mask missing production constants.
3. Export any new `check*(root, violations)` function from its domain module, re-export it in `scripts/guardrails.mjs`, and register it inside `runGuardrails(root)`.
4. Add **both** passing and failing temporary-directory fixture tests in the matching `scripts/guardrails/<domain>.test.mjs` (plus a real-repo pass assertion `assert.deepEqual(check*(REPO_ROOT), [])`).
5. If introducing a new `LP-*` ID referenced in `docs/FEATURE_MAP.md`, ensure the ID string literal (`"LP-..."`) appears in non-comment code under `scripts/guardrails/` (`LP-DOC-001` scans `scripts/guardrails.mjs` and `scripts/guardrails/*.mjs`).
6. Verify quickly (< 2 seconds):
   ```powershell
   node scripts/guardrails.mjs
   node --test scripts/guardrails/<domain>.test.mjs
   ```

---

## 2. Synchronizing TLA+ Models (`LP-DOC-001` 4-File Contract)

Every TLA+ specification in `formal/<Model>.tla` MUST have a matching `formal/<Model>.cfg` and MUST stay synchronized across **all four** canonical files:

1. `scripts/verify-all.ps1` — `$models = @( @{ name = "<Model>"; deadlock = $true|$false }, ... )`
2. `.github/workflows/ci.yml` — `formal-tla` job (`for model in ...`)
3. `docs/FEATURE_MAP.md` (read the top index + target `## FEAT-0X` section slice only):
   - `[<Model>.tla](../formal/<Model>.tla) (\`Action1\`, \`Action2\`)` — **Every** backticked action/operator in parentheses is parsed and verified against `OpName ==` definitions in `formal/<Model>.tla` (excluding commented-out operators).
   - `\`<Model>.cfg\`: \`Inv1\`, \`Prop2\`` — **Every** backticked property/invariant is parsed and verified against active `INVARIANT(S)` / `PROPERTY` / `PROPERTIES` entries in `formal/<Model>.cfg`.
   - Every relative link and backticked repo path in `docs/FEATURE_MAP.md` must exist on disk.
4. `docs/verification/tla-coverage-report.md`:
   - Both the `.tla` metrics table and the `TLA+ Model(s)` feature coverage table must list the exact set of models in `formal/*.tla`.

### Running a Single TLA+ Model Quickly During Iteration
```powershell
$java = if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME "bin\java.exe" } elseif (Get-Command java -ErrorAction SilentlyContinue) { (Get-Command java).Source } else { "$env:USERPROFILE\tools\jdk17\bin\java.exe" }
$tlc = if ($env:TLA2TOOLS_JAR) { $env:TLA2TOOLS_JAR } elseif (Test-Path "tla2tools.jar") { (Resolve-Path "tla2tools.jar").Path } else { "$env:USERPROFILE\tools\tla2tools-1.7.4.jar" }

Push-Location formal
# Add -deadlock if deadlock = $false in scripts/verify-all.ps1
& $java -XX:+UseParallelGC -cp $tlc tlc2.TLC -workers auto -cleanup -config "<Model>.cfg" "<Model>.tla"
Pop-Location
node scripts/guardrails.mjs
```

---

## 3. Bidirectional TLA+ Conformance (`formal/conformance/`)

LocalPass verifies conformance in two directions:
- **Direction 1 (Impl Traces -> TLA+ Adapter)**: Implementation tests emit JSON traces checked by `formal/conformance/trace-checker.mjs` (Rust `crates/e2e-tests/tests/tla_conformance.rs`, Extension `extension/tests/conformance-*.test.ts`, Android `android/app/src/test/.../conformance/*ConformanceTest.kt`).
- **Direction 2 (TLC Scenarios -> Impl Runners)**: Scenario bundles in `formal/conformance/scenarios/*.scenarios.json` execute against Rust (`formal/conformance/runners/rust/run-scenarios.mjs`, which invokes `cargo build --locked`), Extension (`extension/tests/conformance-scenarios.test.ts`), and Android.

### Hygiene Rules (`LP-SEC-004`)
- Never place real domains, recovery keys (`LPBK-...`), JWTs, Bearer tokens, PEM headers, or secret parameter keys (`password`, `dek`, `recoveryKey`, etc.) in `formal/conformance/fixtures/`, `scenarios/`, or `runners/`.
- Use only synthetic hosts (`localhost`, `127.0.0.1`, `::1`, or `.example` / `.example.com` / `.test` / `.invalid` / `.local`).
- Intentional negative hygiene/schema fixtures in `formal/conformance/fixtures/` must follow the `neg-hygiene-*.json` (`metadata.expectedPhase = "hygiene"`) or `neg-schema-*.json` (`metadata.expectedPhase = "schema"`) naming contract.

### Quick Conformance Verification
```powershell
node formal/conformance/self-test.mjs
node formal/conformance/runners/rust/run-scenarios.mjs
node scripts/guardrails.mjs
```
