# Developer Report — Progress Track Copy (5 Keys)

- **Ngày:** 2026-12-12
- **Vai trò:** Developer (team dev 5 vai)
- **Wave:** thuần copy — không đụng Swift, không đụng layout, không đổi key name
- **Nguồn giá trị:** `plans/reports/designer-261212-2013-progress-copy-brief.md` (bảng giá trị là gốc, không sáng tạo thêm)
- **Commit:** `948e83b` — `fix(copy): tell the truth about the template route phases` (local, **chưa push**)

## FINDINGS

Đã thay đúng 5 key trong `Resources/Localization/copy/copy-main.json`, mỗi key 4 giá trị (`standard.vi`, `standard.en`, `agent.vi`, `agent.en`), tổng 20 giá trị:

| Key | standard.vi | standard.en | agent.vi | agent.en |
|---|---|---|---|---|
| `progress.phase.checking.title` | Đang kiểm tra máy… | Checking your Mac… | Đang kiểm tra xưởng… | Checking the workshop… |
| `progress.phase.packaging.title` | Đang chuẩn bị app Safari | Preparing the Safari app | Đang chuẩn bị giấy tờ Safari | Preparing Safari papers |
| `progress.phase.packaging.subtitle` | Đang thiết lập mẫu app và chữ ký | Setting up the app template and signing | Đang lấy mẫu thùng và con dấu | Grabbing the crate template and stamp |
| `progress.phase.building.title` | Đang lắp ráp và ký | Assembling and signing | Đang lắp thùng và đóng dấu | Assembling and stamping the crate |
| `progress.phase.building.subtitle` | Hoàn thiện app Safari — thường chỉ mất vài giây. | Putting the app together — usually just a few seconds. | Niêm phong thùng hàng — thường chỉ mất vài giây thôi. | Sealing the crate — usually just a few seconds. |

Ghi chú về phạm vi:

1. `progress.phase.packaging.title` ở biến thể `agent` vốn đã đúng (`Đang chuẩn bị giấy tờ Safari` / `Preparing Safari papers`) nên giá trị không đổi; chỉ phần `standard` được sửa. Vì vậy diff là 36 dòng thay đổi (18 cặp) chứ không phải 20.
2. `progress.phase.checking.subtitle` giữ nguyên theo đúng brief — nó vốn đã khớp (`Đảm bảo máy sẵn sàng` / `Making sure your Mac is ready`).
3. Không đổi key name, không thêm/xoá key: số key vẫn 562.
4. Bốn file `.strings` sinh ra bởi `scripts/gen-copy.py` được commit cùng, đúng như yêu cầu: `en.lproj/Copy.strings`, `vi.lproj/Copy.strings`, `en.lproj/CopyAgent.strings`, `vi.lproj/CopyAgent.strings`. Diff của chúng chỉ chứa đúng 5 key trên.
5. Không đụng `docs/adr/0005-license-path.md` hay `plans/261212-2000-engine-gap-closure/` — đó là thay đổi của session chạy song song, tôi để nguyên và không `git add`.
6. Không đụng `Vibeduck.xcodeproj`: test chạy trực tiếp trên project đã track, không cần chạy `xcodegen generate`.

## TESTS

### 1. JSON hợp lệ, generate, và `--check`

```console
$ python3 -c "import json;json.load(open('Resources/Localization/copy/copy-main.json'));print('json ok')"
json ok
$ python3 -I scripts/gen-copy.py
ok Resources/Localization/en.lproj/Copy.strings (562 keys)
ok Resources/Localization/vi.lproj/Copy.strings (562 keys)
ok Resources/Localization/en.lproj/CopyAgent.strings (562 keys)
ok Resources/Localization/vi.lproj/CopyAgent.strings (562 keys)
$ python3 -I scripts/gen-copy.py --check
ok copy tables match the JSON (562 keys)
```

Số key không đổi (562) đúng như kỳ vọng, vì không thêm hay xoá key nào.

### 2. `LocalizationParityTests` thu hẹp

Lệnh (app `/Applications/Agent Duck.app` đang cài nên bundle id phải truyền như **argument**; DerivedData riêng; language pin về `en` như `scripts/test.sh` làm):

```console
$ defaults write com.smithwinter.vibeduck.testhost AppleLanguages -array en
$ xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
    -destination 'platform=macOS' -derivedDataPath .build/test-dd \
    -only-testing:VibeduckTests/LocalizationParityTests \
    PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost
```

Kết quả thật (trích log):

```console
Test Suite 'LocalizationParityTests' started at 2026-12-12 20:18:09.534.
Test Case '-[VibeduckTests.LocalizationParityTests testGeneratedCopyTablesHaveTheSameKeysInBothLanguages]' passed (0.023 seconds).
Test Case '-[VibeduckTests.LocalizationParityTests testInfoPlistStringsHaveTheSameKeysInBothLanguages]' passed (0.002 seconds).
Test Case '-[VibeduckTests.LocalizationParityTests testTheFixAllResultIsKeyedAsSwiftLooksItUp]' passed (0.005 seconds).
Test Case '-[VibeduckTests.LocalizationParityTests testVietnameseTablesDoNotUseTheOldProductName]' passed (0.019 seconds).
Test Suite 'LocalizationParityTests' passed at 2026-12-12 20:18:09.584.
	 Executed 4 tests, with 0 failures (0 unexpected) in 0.048 (0.050) seconds
** TEST SUCCEEDED **
```

Exit code 0.

### 3. Không còn "Xcode" trong 5 key, không còn giá trị cũ trong `Sources/`

Kiểm tra trên đúng 5 key ở cả 4 file `.strings` (mỗi key lấy đúng dòng khai báo của nó rồi tìm `xcode`, case-insensitive):

```console
=== 1) Đúng 5 key: có chứa 'xcode' không? ===
(không in FAIL nào nghĩa là 5 key đã sạch chữ Xcode ở cả 4 file)

=== 2) Giá trị CŨ còn sót trong Sources/ ? ===
Sources/ConverterViewModel.swift:392:        // card shows "Checking Xcode…" while they are read.

=== 3) Tham chiếu key trong Sources/ (key không đổi) ===
Sources/UserModeView.swift:787:            Announcer.say(copy("progress.phase.building.title", mode: mode))
Sources/Features/Main/PhaseStepper.swift:149:                    CopyText("progress.phase.building.subtitle")
Sources/ConvertPhase.swift:21:        case .checking:   return T("progress.phase.checking.title")
Sources/ConvertPhase.swift:25:        case .packaging:  return T("progress.phase.packaging.title")
Sources/ConvertPhase.swift:26:        case .building:   return T("progress.phase.building.title")
Sources/ConvertPhase.swift:42:        case .packaging:  return T("progress.phase.packaging.subtitle")
Sources/ConvertPhase.swift:43:        case .building:   return T("progress.phase.building.subtitle")
```

Diễn giải: 5 key không còn chữ "Xcode" ở bất kỳ ngôn ngữ/biến thể nào. Toàn bộ tham chiếu trong `Sources/` đều đi qua key name (không đổi), nên không có call site nào phải sửa. Các chỗ `Xcode` còn lại trong `Copy.strings`/`CopyAgent.strings` thuộc key khác (`cert.*`, `main.xcode.*`, `signing.*`, `failure.*`) — đúng, vì những bước đó thật sự liên quan Xcode và ngoài phạm vi wave.

### 4. Commit

```console
$ git add Resources/Localization/copy/copy-main.json \
    Resources/Localization/en.lproj/Copy.strings Resources/Localization/vi.lproj/Copy.strings \
    Resources/Localization/en.lproj/CopyAgent.strings Resources/Localization/vi.lproj/CopyAgent.strings
$ git commit -F -   # subject: fix(copy): tell the truth about the template route phases
[main 948e83b] fix(copy): tell the truth about the template route phases
 5 files changed, 36 insertions(+), 36 deletions(-)

$ git rev-list --left-right --count origin/main...HEAD
0	52
```

Commit chỉ chứa 5 file trong phạm vi; branch `main` đang ahead 52 commit so với `origin/main` và **chưa push**.

## OBJECTIONS

1. **Comment cũ trong Swift còn trích copy cũ** — `Sources/ConverterViewModel.swift:392` viết: `// card shows "Checking Xcode…" while they are read.` Câu này mô tả hành vi UI bằng chuỗi copy vừa đổi, nên giờ đã lệch. Tôi **không sửa** vì wave này chốt là thuần copy và file được sửa chỉ có `copy-main.json`; việc sửa comment là một dòng Swift, đề nghị PM quyết định có gộp vào wave sau hay không. Rủi ro nếu để nguyên: chỉ là tài liệu nội bộ sai, không ảnh hưởng build hay runtime.
2. **Ngoài phạm vi nhưng đáng biết:** `docs/adr/0005-license-path.md` đang được sửa bởi session song song và nằm trong `git status` — tôi đã không stage và không commit nó.

Status: DONE_WITH_CONCERNS
Summary: Đã thay đủ 20 giá trị của 5 key progress track theo brief Designer, regenerate 4 bảng copy, `gen-copy.py --check` xanh ở 562 key, `LocalizationParityTests` pass 4/4, và commit local một commit `948e83b` (chưa push) chỉ gồm 5 file trong phạm vi.
Concerns/Blockers: Một comment trong `Sources/ConverterViewModel.swift:392` còn trích chuỗi copy cũ ("Checking Xcode…") và giờ đã lệch — không sửa vì wave cấm đụng Swift; cần PM quyết định.
