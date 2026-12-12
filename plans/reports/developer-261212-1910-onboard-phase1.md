---
type: developer-report
date: 2026-12-12 19:10
plan: ../261212-1905-onboard-rework/plan.md
phase: 1 (ConvertReadiness + tests)
commit: 9fef78b
---

# Báo cáo Developer — onboarding phase 1

Đã xong phase 1: `Sources/Conversion/ConvertReadiness.swift` và
`Tests/ConvertReadinessTests.swift`, commit local `9fef78b`, không push. Không
đụng `SetupFlow`/`SetupView`, không đụng engine, không đổi hành vi có sẵn.

## FINDINGS

**Tầng.** File nằm ở `Sources/Conversion/` đúng như Phase 1 đã cập nhật: nó gọi
`NativeEngine.bundledBinary` (Conversion), còn `Core` không được trỏ sang
Conversion. Nó vẫn dùng `Core` (`ToolchainProbe.measureOffMain`), chiều
Conversion → Core hợp lệ.

**Một gốc, hai nguồn.** `checkInstalled` lấy engine từ
`NativeEngine.bundledBinary` (để NativeEngine quyết "binary nào là engine", không
nhân bản luật executable) và template từ `Bundle.main.resourceURL` +
`engine/host-template` — cùng gốc mà `NativeEngine` dùng cho
`engine/vibeduck-engine`, nên hai đường dẫn không lệch nhau. Vì vậy hàm check có
biến thể `check(resources:engine:codesign:)` để test trỏ vào fixture: engine vào
dưới dạng URL đã resolve, template thì được đo từ cây thư mục.

**Stamp chỉ kiểm tồn tại.** `hasStamp` parse `Info.plist` bằng
`PropertyListSerialization` và chỉ hỏi dictionary có key `VDTemplateVersion`
không. Không so giá trị, không copy `HostTemplate.version`. Plist không parse
được tính là `.broken(.noStamp)` — cùng một chẩn đoán với template build trước
khi có stamp, và đó là sự thật: không đọc được stamp thì cũng không dùng được.

**Chẩn đoán đủ mịn cho dòng đỏ.** `templateState` phân biệt `.missing` (không có
thư mục template) với `.broken(.noApp)` (có thư mục nhưng thiếu app), và
`.broken` phân nhánh tiếp `noApp / noInfoPlist / noStamp / noAppex`. `.missing`
khác `.broken(.noApp)` đúng như hai nhánh test yêu cầu; UI phase 2 vẫn có thể gộp
cả hai thành "Cài lại Agent Duck".

**`isReady` là computed.** `engineReady && templateState == .ok && codesignReady`
— không có field thứ tư để lệch với ba field kia.

**Không cần invalidate.** Bundle bất biến khi app chạy, nên `ConvertReadiness`
không có `epoch` như `ToolchainProbe`: đo off-main qua
`ToolchainProbe.measureOffMain`, cache một lần. Hai caller hiếm khi đua nhau vào
lần đo đầu; cả hai đo cùng một bundle không đổi nên giữ kết quả nào cũng đúng —
đã ghi chú trong code thay vì dựng thêm in-flight task.

**Hằng số copy theo giá trị, không import.** `templateDirectory`,
`templateAppName` (`HostTemplate.app`), `templateVersionKey` khai báo lại trong
`ConvertReadiness` kèm comment chỉ về `Engine/Sources/EngineCore/HostTemplate.swift`
là nguồn sự thật (engine là binary độc lập, app không link vào). Không có
constant version nào bị nhân đôi.

**Test thêm một nhánh ngoài danh sách của plan:**
`testTheTestHostsOwnInstallIsReady` đo chính bundle test host và đòi
`templateState == .ok`. Nó không lặp lại logic mà bắt được regression packaging
(script phase "Build Host Template" ngừng stage template) ngay ở test thay vì ở
lần convert thật. Skip khi test host không có engine.

**Project sinh lại.** Đã chạy `xcodegen generate`; `Vibeduck.xcodeproj/project.pbxproj`
thay đổi đúng 8 dòng (hai file mới vào group + Sources phase) và được commit cùng
commit trên, nên bước kiểm staleness trong `scripts/test.sh` không báo đỏ.

## TESTS

**Lệnh hẹp theo yêu cầu — KHÔNG chạy được trên máy này.** Máy chỉ có Command
Line Tools, không có Xcode:

```
$ xcode-select -p
/Library/Developer/CommandLineTools
$ ls -d /Applications/Xcode*.app
(no matches)
$ mdfind "kMDItemCFBundleIdentifier == 'com.apple.dt.Xcode'"
(empty)
```

Lệnh đã thử:

```
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  -only-testing:VibeduckTests/ConvertReadinessTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost
```

Kết quả thật (exit 1, không phải lỗi code):

```
xcode-select: error: tool 'xcodebuild' requires Xcode, but active developer
directory '/Library/Developer/CommandLineTools' is a command line tools instance
```

XCTest cũng không có trong Command Line Tools (`find /Library/Developer/CommandLineTools
-name "XCTest.framework"` = rỗng), nên `Tests/ConvertReadinessTests.swift` chưa
được biên dịch lần nào trên máy này. Đây là lý do status bên dưới là
DONE_WITH_CONCERNS.

**Bằng chứng thay thế — có chạy, kết quả thật.** Tôi biên dịch **file nguồn
thật** `Sources/Conversion/ConvertReadiness.swift` bằng `swiftc` (Swift 6.4.2,
`-swift-version 5 -strict-concurrency=targeted`, đúng setting của project) cùng
một shim 12 dòng cho hai symbol app-level (`NativeEngine.bundledBinary`,
`ToolchainProbe.measureOffMain`) và một harness chạy đúng 11 nhánh mà test file
pin, với fixture dựng giống hệt. Biên dịch sạch, không warning:

```
$ swiftc -swift-version 5 -strict-concurrency=targeted -o readiness-harness \
    ConvertReadiness.swift Shim.swift Harness.swift   # exit 0
$ ./readiness-harness                                  # exit 0
PASS  healthy: engineReady
PASS  healthy: template .ok
PASS  healthy: codesignReady
PASS  healthy: isReady
PASS  staged tree: template .ok (actual ok)
PASS  staged tree: isReady (actual Snapshot(engineReady: true, templateState: ...ok, codesignReady: true))
PASS  engine missing: engineReady false
PASS  engine missing: template still .ok
PASS  engine missing: isReady false
PASS  no template folder: .missing
PASS  no template folder: isReady false
PASS  app missing: .broken(.noApp)
PASS  Info.plist missing: .broken(.noInfoPlist)
PASS  stamp missing: .broken(.noStamp)
PASS  unreadable plist: .broken(.noStamp)
PASS  appex missing: .broken(.noAppex)
PASS  codesign not executable: codesignReady false
PASS  codesign not executable: isReady false
PASS  codesign absent: codesignReady false
PASS  snapshot measured once (measurements: 1)
ALL BRANCHES PASS
```

Dòng "staged tree" là check thật trên cây template mà build stage vào repo
(`Resources/engine/host-template`) với `/usr/bin/codesign` thật: `.ok` và
`isReady == true`. Đây là bằng chứng mạnh nhất tôi tạo được mà không có Xcode.

Syntax của test file đã kiểm bằng `swiftc -parse Tests/ConvertReadinessTests.swift`
→ exit 0. Nó **chưa** được type-check với XCTest.

Harness và shim nằm ngoài repo ở `/tmp/vd-readiness/`, không phải artifact ship.

Phụ: đã chạy `defaults write com.smithwinter.vibeduck.testhost AppleLanguages -array en`
đúng như `scripts/test.sh` làm trước khi chạy test, để lần chạy thật sau đó không
lệch ngôn ngữ.

## OBJECTIONS

1. **AC "ConvertReadinessTests xanh" chưa được chứng minh bằng thực thi.** Không
   có Xcode trên máy, nên `xcodebuild test` — và cả `bash scripts/test.sh` — đều
   không chạy được ở đây. Tôi không sửa môi trường (không cài Xcode) vì ngoài
   scope và là quyết định của maintainer. Cần Tester/PM chạy lại trên máy có
   Xcode trước khi coi phase 1 là xanh.
2. **AC2 của plan gọi `ConvertReadiness` là "Core mới"**, trong khi Phase 1 (và
   task này) đặt ở Conversion vì lý do chiều phụ thuộc. Tôi theo Phase 1. Nếu
   maintainer muốn plan nhất quán thì AC2 nên sửa một dòng — tôi không tự sửa
   plan.
3. **`check(resources:engine:codesign:)` nhận engine đã resolve**, nên bản thân
   nó không kiểm lại "file có tồn tại và executable". Đó là chủ ý (NativeEngine
   là nơi quyết định), nhưng nghĩa là một UI nào đó gọi thẳng hàm này với URL
   bất kỳ sẽ thấy `engineReady == true`. UI phase 2 chỉ nên dùng
   `ConvertReadiness.shared.snapshot()`; nếu PM thấy rủi ro, cách chặt hơn là
   cho `check` tự resolve engine từ `resources` — nhưng như vậy phải nhân bản
   luật bundle của NativeEngine, tôi không làm.
4. **`.broken(.noApp)` khi `HostTemplate.app` tồn tại nhưng là file, không phải
   thư mục.** Chẩn đoán hơi thô nhưng vẫn đúng hướng "cài lại"; tôi không thêm
   case thứ năm vì KISS.
5. **`templateState(in:)` và `hasStamp` là static nội bộ, không private**, để
   test gọi được. Chúng không phải API cho UI; nếu QC muốn bề mặt hẹp hơn thì có
   thể đổi sang `private` và chỉ test qua `check(...)`, đổi lại mất khả năng test
   riêng phần template.

## Câu hỏi mở

- Ai chạy `xcodebuild test -only-testing:VibeduckTests/ConvertReadinessTests` trên
  máy có Xcode để đóng AC test? Nếu cả team đều dùng máy này thì cần quyết định
  cài Xcode trước khi Tester verify.

Status: DONE_WITH_CONCERNS
Summary: Đã tạo ConvertReadiness (engine + template + codesign, snapshot Equatable/Sendable, đo một lần off-main, cache) cùng ConvertReadinessTests pin 11 nhánh, commit local `9fef78b`; file nguồn thật đã biên dịch sạch và 20 assertion trên 11 nhánh đều PASS qua harness, gồm check thật trên template stage trong repo.
Concerns/Blockers: Máy không có Xcode (chỉ Command Line Tools), nên `xcodebuild test` và `scripts/test.sh` không chạy được ở đây — ConvertReadinessTests chưa được type-check/biên dịch với XCTest. Cần chạy lại trên máy có Xcode trước khi coi AC test là xanh.
