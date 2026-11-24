---
title: \"Engine swap native Swift\"
status: in_progress
branch: feat/native-engine
created: 2026-11-24
---

# Engine swap: Viaduct Node -> Native Swift engine

## Outcome
App chay engine native Swift vibeduck-engine thay vi Node CLI. JSONL contract v1.
Khong sua ConversionPipelineTests.swift (ADR-0003 boundary).

## Scout 2026-11-24
- Done: stages 1-5 (ingest, parse, model, plan, transform)
- Missing: stages 6-8 (emit, packaging, verify, report)
- App side: CLIRunner still uses node, text parsing

## Constraints
- C1: macOS + Xcode only
- C2: no bundled runtime (no node)
- C3: clean-room, no copying Viaduct code
- Safe PATH: /usr/bin:/bin:/usr/sbin:/sbin

## Phases
- phase-01: engine emit stage (manifest transform + staging)
- phase-02: engine packaging (xcrun/xcodebuild from Swift)
- phase-03: engine verify + report
- phase-04: app NativeEngine runner + JSONL decoder + project.yml
- phase-05: docs + migration flow
- phase-06: tests

## Status 2026-11-24 (post-implementation)
- phase-01 emit: DONE (Emit.swift, manifest transform + staging, ledger fix §10.8)
- phase-02 packaging: DONE (Packaging.swift, Subprocess.swift, XcodeProject.swift; e2e thật với toolchain thật exit 0)
- phase-03 verify + report: DONE (Verify.swift, ReportStage.swift, Install.swift)
- phase-04 app runner: DONE (NativeEngine.swift, EngineEvent.swift, ConversionPipeline wire JSONL; ConverterViewModel + ExtensionUpdater default NativeEngine, nativeArguments(); project.yml Build Engine, gỡ node/fetch/JIT entitlements)
- phase-05 docs: DONE (docs/architecture/engine-subprocess.md, docs/runbook/engine.md)
- phase-06 tests: DONE (Engine 265/265 xanh; app 717/717 xanh; ConversionPipelineTests.swift không đổi)
- Verification: swift test 265/265; scripts/test.sh all green 717/717; allow-jit=0; Resources/bin gone; branch feat/native-engine
- Open: shim JS (safari-compat-shim) chưa được engine mới inject vào staged extension — port theo migration.md §13 ainda pending; tên bridge __viaductConnectNative trong Transforms.swift khớp với shim đang ship, cần đổi tên khi port shim clean-room
