# Tester Report — Wave 7 Verify (LAN 2)

- **Ngày:** 2026-12-13
- **Vai trò:** Tester — verify độc lập wave 7, lần chạy thứ 2 (lần trước bị App Server restart giữa chừng)
- **Base verify:** `4c773238..main` (HEAD = `e212cbf7 docs(features): re-anchor the health and main verification lines`)
- **Bối cảnh:** Nguồn truth AC: [designer-261213-2102-wave7-brief.md](designer-261213-2102-wave7-brief.md) + [designer-261213-2126-wave7-audit.md](designer-261213-2126-wave7-audit.md)

## Kết quả theo tiêu chí nghiệm thu

| AC | Tiêu chí | Kết quả | Bằng chứng thật |
|---|---|---|---|
| AC1 | Empty state đọc `vm.nativeExtensions` thay vì `filteredNative` | **PASS** | `SettingsView.swift:646` = `history.records.isEmpty && vm.nativeExtensions.isEmpty`; khớp `UserModeView.swift:1006` |
| AC2 | 5 cặp contrast đạt AA, token không đổi | **PASS** | Tự tính bằng python từ hex `Theme.swift:80-125`: expired 4.53/4.86, healthy 5.18/5.90, needsResign 4.64/7.09, adHoc/removed 9.26/8.26 — khớp mọi con số của brief và audit; `git diff 4c773238..main` không đụng hex nào trong `Theme.swift` |
| AC3 | Convert Again / Remove đúng điều kiện | **PASS** | `SettingsView.swift:1062` `else if rec.installedPath != nil`; `ExtensionDetailSheet.swift:183/194` nút Remove (destructive, `accentRedText`) + Convert Again (`.raycastPrimary`); disabled theo `RemovedExtensionActions.canReconvert` (`RemovedExtensionActions.swift:19`) |
| AC4 | 3 key copy mới × 4 biến thể, không emoji, sạch clean-room | **PASS** | `copy-settings.json` có đủ `settings.extensions.row.reconvert` / `extension.detail.action.reconvert` / `extension.detail.action.remove`; `gen-copy.py` chạy sạch, exit 0 |
| AC5 | `scripts/test.sh` full suite xanh | **PASS** | Chạy 2026-12-13 21:55: **1091 tests, 0 failures** (xcresult `Test-Vibeduck-2026.12.13_21-55-20-+0700.xcresult`); toàn bộ 7 bước sau đó xanh: appcast writer, release dry run, re-sign refusal sweep, copy tables, localization literals, batch test picker — `all green` |
| AC6 | Docs bị đụng khớp code | **PASS (có nghi vấn)** | Xem ghi chú lệch bên dưới |

## Kịch bản đã chạy lại và kết quả từng lệnh (bằng chứng thật)

1. **Narrow 3 suite** — `xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' -only-testing:VibeduckTests/ContrastTests -only-testing:VibeduckTests/RemovedExtensionActionsTests -only-testing:VibeduckTests/ExtensionHealthMonitorTests PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost`
   - Kết quả: **29 tests, 0 failures** — ContrastTests 21, RemovedExtensionActionsTests 4, ExtensionHealthMonitorTests 4. Khớp cả 3 suite như kỳ vọng.
2. **Full suite** — `bash scripts/test.sh`
   - Kết quả: **1091 tests, 0 failures**. Sau đó lần lượt: appcast writer `ok`, release dry run `ok: a dry run publishes nothing`, re-sign refusal sweep `ok: re-sign sweep continues past refusals and exits non-zero`, copy tables `ok copy tables match the JSON (588 keys)`, localization literals `ok: every String(localized:) literal has a vi entry`, batch test picker `ok: batch test picker + stats + reports + store id parser`. Exit code cuối: **0**.
3. **`gen-copy.py` riêng** — `python3 -I scripts/gen-copy.py` sau full suite: exit 0, không ghi đè bảng nào.
4. **Kiểm lại tỷ lệ contrast bằng python độc lập** — tính lại 5 cặp AC2 từ hex `Theme.swift`, so với số audit ghi: **khớp 5/5** (expired 4.53/4.86, healthy 5.18/5.90, needsResign 4.64/7.09, adHoc/removed 9.26/8.26).
5. **Kiểm lại anchor dòng trong 5 docs** — `extension-detail.md:33-55`, `cai-dat-va-che-do.md:63-71`, `health.md:199-224` (và `setup.md:99-100`, `main.md:96,176`): các trích dẫn `SettingsView.swift:646/812-818/1006`, `ExtensionDetailSheet.swift:50-53/183-193/240`, `RemovedExtensionActions.swift:11/19`, `Components.swift:343` đều khớp thật (đọc trực tiếp, không render).

## Ghi chú lệch docs còn lại

- [health.md:188](../features/health.md) (block kiểm chứng #2): đang ghi `# 34, 136, 223, 354, 416` nhưng thực tế anchor hiện tại là `# 34, 136, 233, 364, 426`. Lệch này có từ **trước wave 7** (bản Việt được thêm ở `f4e48fea`, trước base 4c773238), không phải wave 7 làm lệch — không blocking cho wave này.
- [setup.md:151](../features/setup.md) (block kiểm chứng #5): đang ghi `"ok copy tables match the JSON (585 keys)"`, thực tế wave 7 đưa bảng lên **588 keys** — lệch này cũng có từ trước wave 7, không blocking cho wave này.

## Hậu kiểm (residual)

- Kiểm trực quan GUI chưa làm (ràng buộc an toàn: KHÔNG chạy GUI, KHÔNG đụng `/Applications`).
- Hai lệch docs nêu trên là drift **tiền tồn tại** từ các wave trước (không phải wave 7 gây ra) — được ghi lại ở đây cho PM xử lý ở đợt sau, không chặn wave 7.

## Kết luận

**Wave 7 PASS toàn bộ 6 tiêu chí AC** trên trạng thái thực tế của cây, với đầy đủ bằng chứng lệnh + kết quả thật từng bước. Full suite `scripts/test.sh` = 1091 test / 0 failure / exit 0, chạy ngày 2026-12-13.
