# Developer report — Phase 2 "prebuilt host template" (đảo default + C1 + docs + UI)

Ngày 2026-12-11 22:55 → 23:2x, repo `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`,
checkout chung. Không push, không bump version. Commits local: `3bde390`, `36ff0a9`, `a469368`,
`f425d61`, `9785bfd`, `0fd6d5f` + commit report này.

## FINDINGS

### 1. Engine — route mặc định là template (AC P1)

- `Engine/Sources/EngineCore/Packaging.swift`: `PackagingOptions.packaging` mặc định `.xcode` → `.template`;
  doc comment của `PackagingMode` viết lại theo hai vai trò (template = mặc định, xcode = fallback).
- `Engine/Sources/EngineCLI/Runner.swift:128`: `packaging: invocation.packaging ?? .template`.
  Usage text (`--help`) đổi: `--packaging <mode>` ghi `"template" (default)` trước, `"xcode"` sau.
- `Engine/Sources/EngineCLI/Invocation.swift`: comment mặc định đổi sang template. Không đổi cú pháp cờ.
- Route template không bị đụng: `HostTemplate.swift` chỉ thêm `stagedDirectory` và siết thông điệp lỗi.
- Route xcode vẫn là fallback sống: `testXcodeStageStillBuildsWhenAskedFor` gọi `xcodebuild` thật trên
  fixture và xanh.

### 2. Template thiếu/corrupt fail sớm, thông điệp rõ (AC P2)

- Thiếu template trên route mặc định: `ENGINE_MISSING`, detail nêu đường dẫn `HostTemplate.app` mong đợi
  và đúng hai cách sửa (`--host-template <path>`, `--packaging xcode`); không có fallback ngầm sang
  xcodebuild.
- `--host-template` trỏ sai: detail nêu `HostTemplate.app` + hai cách sửa.
- Mọi lần từ chối khác của `open()` (thiếu `Info.plist`, thiếu version stamp, sai version, không có appex)
  nay nêu tên file và thêm lời khuyên cài lại/rebuild + `--packaging xcode`.
- Test pin: `testDefaultRouteWithoutATemplateRefusesWithBothFixes` — engine code, `detail` chứa
  `HostTemplate.app`, `--host-template`, `--packaging xcode`, và `toolchain.invocations.isEmpty`
  (không spawn `xcodebuild` để "thử").
- Kiểm tay: copy `vibeduck-engine` release sang thư mục không có template, chạy một extension thật
  (không cờ `--packaging`):
  `{"type":"error","phase":"packaging","code":"ENGINE_MISSING","detail":"no <tmp>/host-template/HostTemplate.app beside the engine; pass --host-template <path>, or --packaging xcode to build with Xcode instead","fix":"REINSTALL_APP"}`.

### 3. App — Xcode không còn chặn convert (AC P5)

- `Sources/ConverterViewModel.swift`: bỏ hẳn `guard snapshot.xcode == .ready` ở `beginConversion`
  (`:427`); trạng thái Xcode chỉ còn được ghi lại (`xcodeStatus = snapshot.xcode`).
- Card Xcode còn sống đúng một việc: tạo chứng chỉ Apple Development. Nó chỉ mở từ cảnh báo ký ad-hoc
  (`Sources/App.swift:509`, nút "Open Xcode") qua `showXcodeForCertificate` — nơi duy nhất thật sự cần
  Xcode dùng được. Năm thông điệp `xcodeMessage` viết lại theo vai trò chứng chỉ.
- `xcodeHeadlineKey` (title thẻ) đổi nội dung qua localization, không thêm token mới; token/layout giữ
  nguyên `Theme` sẵn có.
- `ToolchainProbe`: không đổi hành vi probe. `needsXcode`/`xcodeStatus` chỉ còn là dữ liệu cho thẻ
  chứng chỉ. `FailureCode.xcode` giữ nguyên vì `Extension/Resources/content.js:30` map wire value đó.
- **Deviation (có lý do):** `clearXcodeGateAndRetry()` → `clearCertificateCard()`, và **không** gọi
  `userConvert()` nữa. Trước đây một lần sửa Xcode thành công sẽ chạy lại lượt convert đang chờ; giờ
  không có lượt nào chờ Xcode, nên tự chạy convert là hành vi sai (người dùng chỉ định tạo chứng chỉ).
  Card sạch, phase về `.idle` nếu đang `.failed`; người dùng bấm lại nút tạo chứng chỉ/cảnh báo ký.
- **Deviation (có lý do):** xoá `ConverterViewModel.RunEnd.needsXcode` và
  `ConversionQueue.StopReason.needsXcode` cùng nhánh UI/copy của chúng
  (`queue.summary.xcode`, `queue.finish.xcode`, `queue.reason.needs_xcode`, `queue.reason.xcode_required`).
  Lý do: Xcode không thể làm dừng một lượt convert nữa, nên case đó chỉ còn mô tả hành vi không tồn tại;
  test cũ `testItemThatStopsAtTheXcodeGateEndsTheBatchOnce` đang pin đúng hành vi bất khả thi ấy. Test
  thay thế: `testBatchConvertsEveryItemOnAMacWithoutXcode` (3 mục, cả 3 `.done`, `stopReason == nil`).
- **Deviation (có lý do):** đổi tên `Tests/XcodeGateMessageTests.swift` →
  `Tests/XcodeCertificateMessageTests.swift` (class cùng tên) vì "gate" không còn tồn tại; kèm
  `xcodegen generate` + commit `Vibeduck.xcodeproj` (C8).

### 4. Localization (AC P6)

- `copy-main.json`: `main.xcode.required.title` → "Xcode is only needed for your signing certificate"
  (agent mode: "Xcode's one job: the signing certificate") + vi.
- `copy.json`: `setup.step.xcode.desc`, `setup.header.cost` → Xcode chỉ cho chứng chỉ, convert không cần.
- `copy-onboarding.json`: `setup.account.blocked` → bước tạo chứng chỉ cần Xcode, convert thì không.
- `copy-sheets.json`: xoá 4 key của nhánh "lô dừng vì Xcode".
- `vi.lproj/Localizable.strings`: 5 literal của `xcodeMessage` (English làm key) đổi theo text mới + vi mới.
- `python3 -I scripts/gen-copy.py` chạy lại, `--check` xanh, 562 → 558 key;
  `en/vi Copy.strings` + `CopyAgent.strings` sinh lại. `LocalizationParityTests` xanh trong gate.

### 5. C1 + docs (AC P3, P4)

- `docs/constraints.md` C1 viết lại đúng bảng ADR-0007: tiêu đề "C1. macOS-only; convert không cần Xcode",
  Nội dung nguyên văn theo ADR, Lý do mới (stub bất biến + template artifact, dẫn ADR-0007 và bằng chứng
  phase 1: 1,25 s vs 21,6 s, batch store 10/10 run `20261211-223526`, stub UUID trùng template), Bằng
  chứng mới (`HostTemplate/` đóng băng stub packager, `Resources/engine/host-template` do `project.yml`
  stage, run batch 10/10), Dấu hiệu vi phạm mới. C2–C11 không sửa.
- "Cách kiểm chứng" C1 đổi sang 5 lệnh của route mới (`?? .template`, `PackagingMode = .template`,
  HostTemplate không có call site `xcodebuild|xcrun`, template đã stage, không còn
  `guard snapshot.xcode == .ready`). Đã chạy cả 5 lệnh.
- Docs đổi theo vai trò mới: `README.md` (mục cài đặt), `docs/features/{README,setup,main,batch-convert}.md`,
  `docs/runbook/{engine,batch-test}.md`, `docs/specs/engine-contract.md` (dòng `XCODE_NOT_READY`),
  `docs/architecture/{pipeline,engine-subprocess,overview}.md`, `docs/user-guide/{README,cai-dat-va-lan-chay-dau,
  convert-extension,hoi-dap-su-co}.md`, `docs/risk-register.md` (R-05 thêm quyết định 2026-12-11),
  `docs/adr/0007-template-packaging.md` (status "đã chốt", decision + trạng thái triển khai phase 1/2).
- `docs/features/health.md` rà xong: 4 chỗ nhắc Xcode đều nói về sheet hết hạn chứng chỉ và báo cáo chẩn
  đoán — vẫn đúng, không sửa.
- `AGENTS.md`: không có dòng nào nói Xcode là điều kiện convert (câu về batch-test store giữ nguyên nên
  không đụng).
- `scripts/batch-test.sh`: `-j` và `--packaging` mô tả lại theo default mới; template staged giờ được
  truyền cả khi **không** có `--packaging` (trước chỉ khi `--packaging template`).
- **Deviation nhỏ (có lý do):** sửa các tham chiếu dòng đã lệch sẵn trong hai sơ đồ tôi có sửa
  (`ConverterViewModel.swift:328→376`, `:213→238`, `:732→833`, `:759→860`, `:836/:847→:947/:958`,
  `:765-772→:868-872`, `CLIRunner.swift:151→195`), vì chính diff này làm chúng lệch thêm và lệnh grep
  trong docs sẽ sai. Không sửa tham chiếu `ConversionPipeline.finish` (`:249`/`:161` so với thực tế
  `:282`) — lệch từ trước, ngoài scope.

## TESTS (đã chạy)

| Lệnh | Kết quả |
|---|---|
| `swift test --package-path Engine` | 358 test, 3 skipped, 0 failures, EXIT=0 |
| `bash scripts/test.sh` (log `.build/app-test-phase2-final3.log`) | 1040 app test, 0 failures, `** TEST SUCCEEDED **`, cả 8 bước xanh (xcodegen, xcodebuild test, appcast writer, release dry run, re-sign sweep, copy tables, localization literals, batch test picker), `all green`, EXIT=0 |
| `BIN=Engine/.build/out/Products/Release/vibeduck-engine bash scripts/batch-test.sh -n 3` (không `--packaging`) | 3/3 PASS, run `20261211-230941`: ProTABS 3.2.4 (595 ms), Monica 9.0.24 (16,9 s), Sider 5.35.11 (27,8 s) |
| `grep -rn "Xcode" docs/ README.md AGENTS.md` | mọi hit còn lại đúng vai trò mới (rà 3 vòng) |
| `grep -rn "Xcode gate\|needs_xcode\|xcode_required\|queue.summary.xcode" docs/ Sources/ scripts/` | rỗng |
| 5 lệnh kiểm chứng C1 trong `docs/constraints.md` | đúng như ghi chú (đã sửa lệnh grep thứ 3 để bỏ comment) |

Chứng cứ phụ: sản phẩm build có `Contents/Resources/engine/host-template/HostTemplate.app/Contents/`
(Info.plist + MacOS + PlugIns + Resources + _CodeSignature) nằm cạnh `vibeduck-engine`; `--help` của
engine release in `"--template" (default)`.

## OBJECTIONS

1. **`plans/261211-2033-xcode-free-packaging/plan.md` để nguyên trong working tree** (15 dòng AC phase 2
   do PM thêm). Tôi không commit vì không phải việc của Developer trong đợt này.
2. **UX sau một lần sửa Xcode thành công:** card sạch nhưng không tự mở Xcode nữa (trước đây tự chạy lại
   convert, nay không có gì để chạy lại). Nếu muốn mượt hơn thì cần một callback từ `App.swift` để mở
   Xcode + hiện hướng dẫn ký ngay sau khi fix xong — tôi không thêm vì ngoài scope và làm tăng bề mặt
   state giữa view và model.
3. **Tham chiếu dòng `ConversionPipeline.finish`** trong `docs/architecture/{pipeline,engine-subprocess}.md`
   vẫn lệch (`:249`/`:161` so với thực tế `:282`). Lệch có từ trước đợt này; sửa thì nên làm một lượt rà
   riêng để không trộn vào diff phase 2.
4. **Batch-test n=10 chính thức thuộc Tester** (tôi chỉ chạy n=3 đúng như brief). Lưu ý quirk đã biết:
   `STATS.md` và exit code gộp mọi run cũ, nên đọc `summary.tsv` của run mới.
5. **Release DMG chưa build trong đợt này.** Bằng chứng template nằm cạnh engine là sản phẩm Debug của
   gate; `scripts/release.sh` là bước của PM khi ship.
6. **Designer chưa audit diff UI** (thẻ chứng chỉ, copy hai mode, layout không đổi) — theo luồng của PM,
   đây là bước tiếp theo trước khi merge/publish.

Status: DONE_WITH_CONCERNS
Summary: Route mặc định của engine đã là host template (kèm fail sớm khi thiếu template), C1 viết lại theo ADR-0007, docs và chuỗi UI đổi sang vai trò "Xcode chỉ để tạo chứng chỉ", Xcode không còn chặn convert; engine 358 test và full gate 1040 test xanh, batch-test store n=3 route mặc định 3/3 PASS.
Concerns/Blockers: Không có blocker. Còn mở: Designer audit UI chưa chạy, batch-test n=10 chính thức của Tester, plan.md của PM còn dirty trong working tree, và vài tham chiếu dòng `ConversionPipeline.finish` lệch từ trước trong docs kiến trúc.
