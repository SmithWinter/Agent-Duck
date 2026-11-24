---
title: "Don tan du engine cu (node/Viaduct) sau engine swap"
status: in_progress
branch: feat/native-engine
created: 2026-11-24
---

## Outcome
App khong con ship kem code engine cu (C3), release script khong bi gay, code legacy duoc co lap.

## Scout 2026-11-24 (bang chung)
- `Resources/engine/` chua ca thu muc engine cu (ma nguon JS + package.json + LICENSE cua Viaduct, PolyForm) canh binary moi `vibeduck-engine`; folder reference trong project.yml copy het vao .app -> vi pham C3 khi ship.
- Script "Build Engine" trong project.yml chi install binary, khong don thu muc dich.
- `scripts/release.sh:507-530,587` check `EnginePin.swift` + engine JS (da xoa -> luon fail); `:589` check `Resources/bin/node` (da xoa -> fail).
- `CLIRunner.swift` con 17 file tham chieu (feature gate, hien thi version, CompatibilityCheck chay node --analyze).
- 7 test file dung CLIRunner; `Tests/ConversionPipelineTests.swift` KHONG DUOC SUA (ADR-0003).
- Docs hien tai van nhac node/viaduct o constraints.md, architecture/overview.md, migration.md, engine-subprocess.md.

## Constraints
- C2: khong runtime bundled trong .app
- C3: clean-room, khong ship code Viaduct
- Khong sua Tests/ConversionPipelineTests.swift
- Sua project.yml, KHONG sua truc tiep Vibeduck.xcodeproj (chay xcodegen generate sau)
- Safe PATH subprocess: /usr/bin:/bin:/usr/sbin:/sbin
- Tat ca test phai xanh: `cd Engine && swift test`; `bash scripts/test.sh`

## Phases (giao cho subagent, vung file rieng biet)
- phase-01 ship-block: project.yml Build Engine script don sach Resources/engine truoc khi install; scripts/release.sh thay 2 check cu bang check native (binary ton tai + executable + --probe exit 0 + universal 2 arch). Files: project.yml, scripts/release.sh.
- phase-02 app legacy isolation: CLIRunner thanh fixture/legacy-only, hien thi engine version lay tu native, CompatibilityCheck khong con phu thuoc node (tra nil co chu dich hoac dung engine native neu co --analyze). Files: Sources/**, Tests/** (tru ConversionPipelineTests.swift).
- phase-03 docs: tach lich su (ADR) khoi mo ta hien tai; cap nhat constraints.md, architecture/overview.md, migration.md, engine-subprocess.md, docs/README.md sang engine native. Files: docs/**.

## Khong lam dot nay
- Khong xoa han CLIRunner / prose path (can engine native co --analyze truoc; ConversionPipelineTests dang dung fixture prose).

## Delegation 2026-11-24
- phase-01 ship-block -> deepseek task ...456f03f7 (project.yml + scripts/release.sh)
- phase-02 app legacy isolation -> deepseek task ...ad4db976 (Sources/**, Tests/** tru ConversionPipelineTests.swift)
- phase-03 docs -> deepseek task ...fff7adb8 (docs/**)

## Status 2026-11-24 (sau khi subagent hoan tat)
- phase-01 DONE: Build Engine script rm -rf Resources/engine truoc install (project.yml:172); release.sh co check_native_engine (ton tai + executable + universal + --probe exit 0), khong con EnginePin/bin/node; bash -n OK.
- phase-02 DONE: CLIRunner chi con la legacy/fixture adapter (prose path giu nguyen cho ConversionPipelineTests); hien thi version lay tu native; CompatibilityCheck khong tim system node. Test moi: Tests/LegacyCLIRunnerTests.swift.
- phase-03 DONE: docs/constraints.md, architecture/overview.md, migration.md, engine-subprocess.md, docs/README.md cap nhat sang engine native; ADR lich su giu nguyen.
- Verification: Engine swift test 265/265 (3 skip co chu dich); app scripts/test.sh exit 0, 722/722, all green; ConversionPipelineTests.swift khong doi; allow-jit=0; xcodegen generate dong bo pbxproj.
- Con lai (dot sau): xoa han CLIRunner + prose path khi engine native co --analyze.
