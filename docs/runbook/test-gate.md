# Runbook — cổng test trước khi ship

Dùng khi cần chạy toàn bộ cổng chất lượng trước một đợt commit lớn hoặc trước khi
publish, và khi cổng đỏ mà không rõ đỏ ở đâu.

`bash scripts/test.sh` chạy XCTest của app rồi các bước kiểm không phải XCTest —
appcast writer, dry run phát hành, quét từ chối ký lại, bảng copy, literal
localization, docs anchors — và dừng ở **bước đỏ đầu tiên**. Engine là suite
riêng, không nằm trong script đó.

## Lệnh

```bash
bash scripts/test.sh                       # cổng đầy đủ, dừng ở bước đỏ đầu tiên
DD=/path/deriveddata bash scripts/test.sh  # dùng lại DerivedData
cd Engine && swift test                    # suite engine, chạy riêng
python3 -I scripts/gen-copy.py --check     # chỉ bảng copy
python3 -I scripts/check-docs-anchors      # chỉ anchor docs
```

Chạy hẹp một lớp test trong lúc làm (nhanh hơn nhiều so với cả cổng):

```bash
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost \
  -only-testing:VibeduckTests/RemovalUndoTests
```

`/Applications/Agent Duck.app` đang chạy thì test host phải build dưới bundle id
`com.smithwinter.agentduck.testhost`, và thiết lập đó phải là **argument** của
`xcodebuild` — biến môi trường không tới được nó. `scripts/test.sh` tự truyền
khi thấy app đã cài.

## Flake đã biết: LaunchServices, retry nguyên văn

Triệu chứng: ngay ở lần chạy **đầu** của `xcodebuild test`, xcodebuild báo
`Could not launch "VibeduckTests"` (hoặc `Failed to launch test runner`) rồi
kết thúc run trước khi một test nào chạy — log không có dòng `Test Case ...
failed`. Nguyên nhân là LaunchServices chưa kịp đăng ký test bundle vừa build,
không phải test hỏng.

Xử lý: chạy lại **nguyên văn** đúng lệnh đó. Lần hai xanh.

Nếu lần thứ hai vẫn cùng thông điệp thì không còn là flake này nữa: đọc phần
`TestTarget ... encountered an error` ở cuối log, hoặc chạy
`xcodebuild -showBuildSettings -project Vibeduck.xcodeproj -scheme Vibeduck`
để tìm bundle id / đường dẫn test host thật.

Đã gặp hai lần ngày 2026-12-14 (vết còn trong `.build/tester2-filter.log`), cả
hai xanh ngay ở lần retry nguyên văn. Khi báo cáo một lần chạy cổng, nên ghi rõ
lần nào là retry, để người đọc sau không đếm nhầm nó thành hai lần chạy sạch.
