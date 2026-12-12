---
type: developer-report
date: 2026-12-12 19:17
plan: ../261212-1905-onboard-rework/plan.md
phase: 2 + 3 (SetupFlow/SetupView + copy + docs)
gate: stopped before any edit
---

# Báo cáo Developer — phase 2 + 3 (dừng ở self-gate)

## FINDINGS

Không có file nào bị sửa. Turn dừng ở self-gate mà PM đặt ở đầu task, trước khi
đọc Designer brief hay động vào `SetupFlow.swift`.

Gate gồm hai điều kiện:

1. Status của `plans/reports/developer-261212-1910-onboard-phase1.md` phải là
   DONE hoặc DONE_WITH_CONCERNS — **đạt**, status là DONE_WITH_CONCERNS.
2. `ConvertReadinessTests` phải xanh — **không đạt**, và đây là chỗ dừng.

Lý do điều kiện 2 không đạt không phải vì test đỏ hay code sai, mà vì máy này
không có Xcode nên bộ test chưa từng được biên dịch hay chạy. Kiểm lại lúc
19:17, toolchain vẫn nguyên như lúc báo cáo phase 1:

```
$ xcode-select -p
/Library/Developer/CommandLineTools
$ ls -d /Applications/Xcode*.app
(no matches)
$ find /Library/Developer/CommandLineTools -maxdepth 6 -name "XCTest.framework"
(empty)
$ xcodebuild -version
xcode-select: error: tool 'xcodebuild' requires Xcode, but active developer
directory '/Library/Developer/CommandLineTools' is a command line tools instance
```

Nghĩa là cả `xcodebuild test -only-testing:VibeduckTests/ConvertReadinessTests`
lẫn `bash scripts/test.sh` đều không chạy được ở đây, đồng thời acceptance
criteria test của phase 2 (`SetupFlowTests`) cũng sẽ không kiểm chứng được bằng
thực thi — cùng một blocker, nhân lên hai lần.

Bằng chứng thay thế của phase 1 vẫn đứng vững và tôi không rút lại: file nguồn
thật `Sources/Conversion/ConvertReadiness.swift` biên dịch sạch bằng `swiftc`
(Swift 6.4.2, `-swift-version 5 -strict-concurrency=targeted`) và 20 assertion
trên 11 nhánh đều PASS qua harness, gồm check thật trên template stage trong
repo. Nhưng đó là chạy logic, không phải chạy `ConvertReadinessTests`; tôi không
coi nó thay được điều kiện xanh mà gate đòi.

## TESTS

Không chạy thêm test nào ở turn này. Lệnh duy nhất đã chạy là kiểm toolchain ở
trên, để xác nhận blocker chưa tự hết.

## OBJECTIONS

1. **Gate đúng, nhưng blocker là môi trường chứ không phải chất lượng code.** Nếu
   PM muốn gỡ, có ba đường, và cả ba đều là quyết định của PM chứ không phải của
   tôi: cài Xcode trên máy này; chuyển việc chạy test sang một máy/CI có Xcode;
   hoặc nới gate thành "phase 1 đã biên dịch sạch + logic đã chứng minh bằng
   harness" và nhận nợ một lần chạy XCTest thật trước khi publish.
2. **Phase 2 đụng nhiều copy và UI hơn phase 1**, nên nếu tiếp tục mà không có
   cách chạy `SetupFlowTests` lẫn `ContrastTests`, PM sẽ phải nhận hai vùng chưa
   kiểm chứng cùng lúc. Tôi không tự quyết định điều đó.

## Câu hỏi mở

- PM chọn đường nào trong ba đường ở OBJECTIONS 1? Nếu là "nới gate", cần nói rõ
  phần nào được coi là đủ để phase 2 tiến, và nợ test nào phải trả trước publish.

Status: BLOCKED
Summary: Dừng ở self-gate trước khi sửa bất kỳ file nào: status phase 1 là DONE_WITH_CONCERNS nhưng `ConvertReadinessTests` chưa từng chạy được vì máy chỉ có Command Line Tools, không có Xcode.
Concerns/Blockers: Cần PM quyết định cài Xcode, chạy test trên máy/CI khác, hoặc nới gate có ghi nợ một lần chạy XCTest thật trước publish.
