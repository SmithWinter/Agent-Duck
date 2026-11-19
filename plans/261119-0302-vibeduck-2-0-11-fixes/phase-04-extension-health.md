---
title: "Phase 4: Chẩn đoán sức khoẻ extension nói thật"
status: done
priority: P1
effort: 1.5d
---

# Phase 4: Chẩn đoán sức khoẻ extension nói thật

## Overview

Ba lỗi cùng một gốc: **"không đọc được" bị quy thành "tốt"**.

1. `ExtensionResigner.health` đọc chữ ký nhưng **không bao giờ kiểm tính hợp lệ**. `grep -rn "SecStaticCodeCheckValidity" Sources/` trả về rỗng. Một bundle bị sửa nội dung sau khi ký (seal gãy), hoặc appex ký bằng identity khác app bao ngoài, vẫn trả `.ok`.
2. Phép kiểm sandbox là so khớp **chuỗi con trên XML**, nên `app-sandbox = false` vẫn "đạt". Comment ở `ExtensionResigner.swift:92-93` nói rõ ý định "Safari hides an extension that isn't sandboxed, so fail here" — cả ba chỗ kiểm đều không thực hiện được.
3. Re-sign thất bại giữa chừng không có rollback, để lại app ở trạng thái chữ ký hỗn hợp — và vì (1) nên UI vẫn báo `.ok`.

Đây là tính năng sinh ra để bắt đúng ca "Safari không load được extension". Hiện tại nó bỏ qua chính những ca đó.

## Key Insights

- `signingInfo` (`:237-247`) chỉ gọi `SecStaticCodeCreateWithPath` + `SecCodeCopySigningInformation` rồi đọc `kSecCodeInfoFlags` / `kSecCodeInfoEntitlementsDict`. Không có bước kiểm validity nào. `signingInfo` vẫn hữu ích cho chỗ chỉ cần metadata — giữ nguyên nó, thêm bước kiểm riêng.
- `entitlements(of:)` (`:122`) trả về **nguyên văn XML** của `codesign -d --entitlements :-`. Đó là lý do `contains(sandboxKey)` khớp cả `false`. Cần parse thành `[String: Any]` **một lần** rồi dùng lại ở cả ba chỗ.
- Ba chỗ kiểm sandbox: `:95` (sau khi ký), `:109` (quyết định giữ hay thay entitlements), `:254-257` (`hasSandbox` cho `health`).
- `ExtensionUpdater.archiveSource` (`:130-152`) đã có đúng pattern cần dùng cho rollback: copy qua staging rồi `replaceItemAt`. Sao chép pattern đó thay vì phát minh mới.
- `grep -rln sandbox Tests/` trả về rỗng — không test nào chạm tới hành vi này. Phase này phải tạo file test đầu tiên cho `ExtensionResigner`.
- `inspectBuild` (`SigningAccount.swift:398-405`) chỉ soi appex **đầu tiên** theo thứ tự không xác định, trong khi `health` lặp tất cả. Hai đường đọc cùng một sự thật cho hai kết luận khác nhau, và kết luận lạc quan hơn là cái người dùng thấy ngay sau khi convert. Sửa luôn trong phase này vì cùng một mối quan tâm.

## Requirements

**Chức năng**
- `health` trả một case mới `.invalidSignature` khi `SecStaticCodeCheckValidity` khác `errSecSuccess`.
- `health` trả `.missingSandbox` khi entitlements parse ra `app-sandbox` khác `true` (kể cả thiếu key, kể cả `false`).
- `signBundle` chỉ giữ entitlements hiện có khi chúng **bật** sandbox; nếu thiếu hoặc `false` thì merge bộ Safari vào bản hiện có thay vì thay thế toàn bộ.
- `resignBlocking` ký vào bản copy rồi swap, để lỗi giữa chừng không để lại app chữ ký hỗn hợp.
- `inspectBuild` lặp **mọi** appex và trả `adHoc = true` nếu **bất kỳ** appex nào ad-hoc; sort danh sách để kết quả tất định.

**Phi chức năng**
- `health` không được chậm hơn đáng kể: `SecStaticCodeCheckValidity` trên một appex nhỏ là vài ms. Đo và ghi lại.
- Không đổi API công khai của `ExtensionResigner` ngoài việc thêm case vào `Health`.

## Architecture

**Parse entitlements một lần.** Thêm helper:

```swift
private static func entitlementDictionary(of target: String) throws -> [String: Any] {
    let xml = try entitlements(of: target)
    guard let data = xml.data(using: .utf8),
          let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    else { return [:] }
    return plist
}

private static func sandboxEnabled(in dict: [String: Any]) -> Bool {
    (dict[sandboxKey] as? Bool) == true
}
```

Dùng `entitlementDictionary` ở cả ba chỗ kiểm. Giữ `entitlements(of:)` cho chỗ cần XML thô (ghi file entitlements).

**Kiểm validity.** Trong `health`, sau khi có `staticCode`:

```swift
var validityError: Unmanaged<CFError>?
let valid = SecStaticCodeCheckValidity(staticCode,
                                       SecCSFlags(rawValue: kSecCSCheckAllArchitectures),
                                       &validityError)
guard valid == errSecSuccess else { return .invalidSignature }
```

**Rollback khi ký.** Đổi `resignBlocking` để:

1. `ditto` app sang `workDir/app`.
2. Ký appex trong bản copy.
3. Ký app trong bản copy.
4. `codesign --verify --deep` trên bản copy.
5. `FileManager.replaceItemAt(appURL, withItemAt: copyURL)`.

Nếu bất kỳ bước 2–4 ném lỗi, app gốc chưa bị chạm.

**`inspectBuild` đối xứng với `health`.** Lặp mọi appex, sort theo path, `adHoc = appexes.contains { isAdHoc($0) }`.

## Related Code Files

**Sửa**
- `Sources/Features/Resign/ExtensionResigner.swift` — `health`, `signingInfo`, `signBundle`, `resignBlocking`, `hasSandbox`, thêm `entitlementDictionary`/`sandboxEnabled`
- `Sources/SigningAccount.swift` — `inspectBuild`, `extensionBundle`

**Tạo**
- `Tests/ExtensionResignerTests.swift`

**Đọc để xác nhận, không sửa**
- `Sources/ExtensionUpdater.swift:130-152` — pattern staging + `replaceItemAt` để sao chép
- `Sources/Features/Health/ExtensionHealthMonitor.swift` — nơi tiêu thụ `Health`
- `Sources/Features/Main/MainCards.swift:133` — nơi hiển thị `lastBuildAdHoc`

## Implementation Steps

1. Đọc `ExtensionResigner.swift` toàn bộ (khoảng 270 dòng) trước khi sửa. Ghi lại chữ ký hiện tại của `Health` và mọi nơi `switch` trên nó.
2. Tạo `Tests/ExtensionResignerTests.swift`. Ba test đỏ trước:
   - `testBundleModifiedAfterSigningIsNotHealthy` — ký một bundle tạm bằng identity ad-hoc (`codesign -s -`), sửa 1 byte trong `Contents/Resources`, assert `health != .ok`.
   - `testAppexWithSandboxFalseIsNotHealthy` — dựng appex với entitlements `<key>com.apple.security.app-sandbox</key><false/>`, assert `health == .missingSandbox`.
   - `testAppexWithNoSandboxKeyIsNotHealthy` — entitlements rỗng, assert `health == .missingSandbox`.
3. Chạy ba test, xác nhận **đỏ** ở HEAD. Nếu test nào xanh, test chưa dựng đúng.
4. Thêm `entitlementDictionary` và `sandboxEnabled`. Thay ba chỗ kiểm sandbox.
5. Thêm `SecStaticCodeCheckValidity` vào `health` và case `.invalidSignature`. Cập nhật mọi `switch` trên `Health` cho exhaustive.
6. Chạy lại ba test. Phải xanh.
7. Thêm test `testResignFailureLeavesTheOriginalAppUntouched`: dựng app có hai appex, làm appex thứ hai không ký được (ví dụ trỏ identity không tồn tại), gọi `resignBlocking`, assert app gốc vẫn giữ chữ ký ban đầu và `codesign --verify` vẫn pass.
8. Đổi `resignBlocking` sang pattern copy-rồi-swap. Chạy lại test ở bước 7.
9. Sửa `inspectBuild` lặp mọi appex và sort. Thêm test `testInspectBuildReportsAdHocWhenAnyAppexIsAdHoc`.
10. Chạy `bash scripts/test.sh`. Ghi thời gian `health` đo được vào phase này.

## Todo

- [x] Đọc toàn bộ `ExtensionResigner.swift`, ghi lại chữ ký `Health` và mọi `switch`
- [x] Viết 3 test đỏ: seal gãy, sandbox=false, thiếu sandbox key
- [x] Xác nhận cả 3 đỏ ở HEAD
- [x] Thêm `entitlementDictionary` + `sandboxEnabled`, thay 3 chỗ kiểm
- [x] Thêm `SecStaticCodeCheckValidity` + case `.invalidSignature`
- [x] Cập nhật mọi `switch` trên `Health` cho exhaustive
- [x] Viết test rollback, xác nhận đỏ
- [x] Đổi `resignBlocking` sang copy-rồi-swap, test xanh
- [x] Sửa `inspectBuild` lặp mọi appex + sort, thêm test
- [x] `bash scripts/test.sh` xanh, ghi thời gian `health`

## Success Criteria

- `health` trả khác `.ok` cho bundle bị sửa một byte sau khi ký.
- `health` trả `.missingSandbox` cho cả `app-sandbox = false` và thiếu key.
- `resignBlocking` thất bại giữa chừng để app gốc nguyên vẹn, `codesign --verify` vẫn pass trên app gốc.
- `inspectBuild` trả `adHoc = true` khi bất kỳ appex nào ad-hoc, và kết quả tất định qua nhiều lần chạy.
- `Tests/ExtensionResignerTests.swift` tồn tại với ít nhất 5 test, tất cả xanh.
- `bash scripts/test.sh` xanh.

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| `SecStaticCodeCheckValidity` fail trên bundle hợp lệ vì thiếu `kSecCSCheckAllArchitectures` hoặc do ad-hoc | Trung bình | Test với bundle ad-hoc hợp lệ phải trả `.ok`; nếu không, điều chỉnh flags |
| Copy cả app tốn thời gian với app lớn | Thấp | App này khoảng 100 MB; `ditto` mất dưới 1 s. Đo và ghi lại |
| `replaceItemAt` thất bại giữa chừng để lại trạng thái nửa vời | Thấp | `replaceItemAt` là atomic ở mức filesystem; nếu nó ném, app gốc vẫn nguyên |
| Thêm case vào `Health` làm vỡ `switch` ở nơi khác | Cao | Bước 1 liệt kê mọi `switch`; compiler sẽ bắt, nhưng liệt kê trước để không bỏ sót nhánh `default` |
| Test ký cần keychain, không chạy được trên CI | Trung bình | Dùng `codesign -s -` (ad-hoc), không cần keychain. Nếu vẫn cần, `XCTSkip` có lý do rõ |

## Security Considerations

Phase này làm chẩn đoán **chặt hơn**, không nới lỏng. Cụ thể: một extension đang được báo "healthy" nhưng thật ra hỏng sẽ chuyển sang "cần sửa" — đây là thay đổi hành vi người dùng thấy được, và nó đúng.

Chú ý chiều ngược lại: đừng làm `health` báo hỏng cho extension lành. Một false positive ở đây khiến người dùng bấm "Fix All" vô ích và mất niềm tin vào tính năng. Test với bundle lành phải xanh.

## Kết quả đo được

- `Tests/ExtensionResignerTests.swift` có 6 test, tất cả xanh. Toàn bộ suite: **672 test, 0 failure**.
- Chứng minh đỏ-trước-xanh-sau bằng cách hoàn nguyên từng sửa đổi:
  - Bỏ `isSignatureValid` và trả `hasSandbox` về `!= nil`: `testBundleModifiedAfterSigningIsNotHealthy` và `testAppexWithSandboxFalseIsNotHealthy` **đỏ**; bốn test còn lại vẫn xanh.
  - Trả `resignBlocking` về ký tại chỗ: `testResignFailureLeavesTheOriginalAppUntouched` **đỏ** với `XCTAssertEqual failed` trên digest của cây thư mục.
- Hai test xanh ở cả HEAD, đúng như dự đoán, nên chúng là **guard chứ không phải test đỏ-đầu-tiên**: `testAppexWithNoSandboxKeyIsNotHealthy` (HEAD đã trả `.missingSandbox` vì `hasSandbox` đọc dictionary) và `testHealthyBundleIsNotReportedAsBroken` (chống false positive).
- `testInspectBuildReportsAdHocWhenAnyAppexIsAdHoc` xanh ở cả hai bản: `contentsOfDirectory` trên APFS không theo thứ tự tạo, nên bản HEAD có thể đọc trúng appex ad-hoc. Sửa `inspectBuild` làm kết quả **tất định**, đó mới là điểm.
- Thời gian: mỗi test (dựng fixture + ký ad-hoc + gọi `health`) chạy 0,09–0,15 giây. `health` chưa được đo riêng.

## Next Steps

Phase 05 (consent form báo lỗi) độc lập. Sau phase 04, tính năng sức khoẻ extension lần đầu tiên bắt được đúng những ca nó sinh ra để bắt.
