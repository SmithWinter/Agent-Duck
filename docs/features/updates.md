# Updates (luồng cập nhật app)

Bản cập nhật của app đi qua Sparkle, nhưng toàn bộ giao diện là của Agent Duck:
`UpdaterUserDriver` bỏ các cửa sổ mặc định của Sparkle và tự vẽ. Wave 15 thay
panel log kiểu terminal bằng **sân khấu "khoang trang bị"** — vịt đặc vụ, thùng
đồ tiếp tế, và từng món trang bị bay ra rồi khớp lên người vịt — rồi mở lại
đúng bộ log cũ trong một mục "Chi tiết kỹ thuật" gấp gọn.

## Người dùng thấy gì

1. **Kiểm tra cập nhật.** Có cửa sổ chính: `NSAlert` có nút Hủy và một
   `accessoryView` 44×44 dựng bằng `NSHostingView`, bên trong là vịt 36 pt
   `.working` với một vòng radar đứng trên đầu (`UpdateCheckDuck.checking`,
   `Sources/Features/Updates/UpdateCheckDuck.swift:49-51` và `accessory()` `:58`).
   Ô này là ảnh tĩnh, `isActive: false` — xem mục 7.
   Không có cửa sổ (app chỉ ở menu bar): panel nổi `CheckProgressPanel` —
   borderless, nhận key để Esc tới được nút Hủy — với `UpdateUpgradeScene` bản
   `compact` 36 pt (vịt + hai vòng radar 1,4 s) thay cho `ProgressView`, đặt trên
   tile `surfaceElevated` viền `hairline`. Hai lối đi vẽ cùng một con vịt, nên
   trạng thái check trông như nhau dù app có cửa sổ hay không.
2. **Tìm thấy bản mới.** `NSAlert` chuẩn (Cài đặt / Để sau / Bỏ qua) với vịt
   `.working` vác thùng hàng của bản đang tới (`UpdateCheckDuck.found`). Chọn Cài
   đặt thì tên bản được lưu vào `UpdateTerminalLog.targetVersion` để sân khấu in
   tem `v3.0.19`; chọn Để sau/Bỏ qua hoặc kết thúc phiên thì tem đó bị xóa.
3. **Tải – mở gói – cài đặt.** Panel `UpdateUpgradeSheet` gắn vào cửa sổ đang
   mở (hoặc nổi nếu không có). Sân khấu 168 pt: vịt 88 pt bên trái, thùng 56×52
   bên phải, vầng teal 8% phía sau. Choreography theo `UpdateUpgradePhase`:
   - `checking`: vịt nghiêng 2°, radar quét ra từ mũ.
   - `downloading`: nắp thùng mở `-28°` theo tiến độ, 3 viên chip teal bay theo
     cung parabol chu kỳ 1,1 s từ miệng thùng tới visor, thanh `PercentLoader`
     (có comet). Khi chưa biết tổng byte: thanh con thoi 32% (1,1 s) + nhãn
     "Đang chuẩn bị…" — không hiện 0% giả.
   - `extracting`: nắp `-42°`, ba món (visor 5%, huy hiệu chevron 35%, vòng 70%)
     bật ra khỏi thùng theo `Theme.Motion.bouncy`, vòng lắp ráp `DuckRingShape`
     nét đứt xoay 8 s/vòng.
   - `installing`: mũ + visor hạ xuống theo `timingCurve(0.175, 0.885, 0.32,
     1.275)`, thân squash 1,05/0,94 rồi bật về 1,0, một lượt shine 0,45 s, một
     vòng shockwave 0,6 s; sau đó viền trạng thái thở 0,35↔0,75 chu kỳ 1,6 s.
   - `retryingQuit`: huy hiệu `clock.arrow.2.circlepath` (badge lần báo đầu).
   - `waitingForWork`: badge `clock.fill` nền `surface` + 15% `accentYellowText`,
     thở 0,6↔1,0 chu kỳ 1,8 s.
   - `installsOnQuit`: thùng đóng + khóa `checkmark.circle.fill` xanh, tem
     "KHI THOÁT" đóng xuống bằng `StampIn`.
   - `done`: halo `accentGreen` bung một lần (easeOut 0,6 s), tem "SẴN SÀNG".
4. **Khối trạng thái dưới sân khấu.** Pill pha (`UpdatePhasePill`, cùng cách dựng
   với `StatusPill`: nền `surface` đặc rồi mới phủ 15% accent) + tiêu đề
   `headingSM` + câu mô tả `body`, toàn bộ lấy từ namespace `updates.phase.*`.
5. **Chi tiết kỹ thuật.** `DisclosureGroup` mặc định đóng, mở ra hộp mono 96 pt
   trong `ScrollView` chứa `displayLines`. Panel tự đo chiều cao nội dung
   (`onHeightChange`) nên mở ra thì panel cao lên, không bị cắt.
6. **Hàng nút.** Hủy chỉ hiện khi `canOfferCancel` (đang tải, Sparkle còn cho
   hủy), Esc; Xong (`updates.ok`) bị disable khi `isRunning`, bật khi
   `installsOnQuit`/`done`, Return khi đã bật.

7. **Không có bản mới, và lỗi.** Hai alert kết quả còn lại cũng mang vịt: alert
   not-found đứng `.idle`, alert lỗi `.fail` với badge cảnh báo trên vai
   (`UpdateCheckDuck.notFound` / `.failed`, `:26` và `:37`). Cả bốn pose trên
   alert (`checking`, `found`, `notFound`, `failed`) đều dựng với `isActive: false`
   (`UpdateCheckDuckView` `:74`), nên chúng là ảnh tĩnh: không vòng lặp, không
   lượt one-shot nào chạy trong một alert. Look theo app mode, giống panel check.

Ngoài scope và giữ nguyên: các `NSAlert` permission, ready và installed, panel
check trên key window, và `TerminalLogPanel` trong [Shared](shared.md) (nay chỉ
còn dùng cho sheet log của Extension Updater ở `Sources/SettingsView.swift:168`).

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/Updates/UpdateUpgradePhase.swift:10` | `UpdateUpgradePhase` — 8 pha, kèm key copy (badge/title/body/stamp), symbol, accent, `isSettled`, `wearsGear`; `UpdateUpgradeAccent` `:119` là ba cặp màu pill |
| `Sources/Features/Updates/UpdateUpgradeScene.swift:15` | `UpdateUpgradeScene` — một scene hai layout (`compact` `:18`, `stage` `:20`), `StageGeometry` `:335`, vịt `UpgradeDuck` `:389`, thùng `CargoBay` `:570`, gear bay `GearPiece` `:701`, radar `RadarPing` `:724` |
| `Sources/Features/Updates/UpdateUpgradeSheet.swift:11` | `UpdateUpgradeSheet` — sân khấu, khối pha `:59`, thanh tiến trình `:87`, chi tiết kỹ thuật `:123`, nút `:149`, `Announcer` `:176`; `UpdatePhasePill` `:183`, `IndeterminateBar` `:214` |
| `Sources/UpdaterUserDriver.swift:694` | `UpdateTerminalLog` — buffer log cũ + `phase`/`progressFraction`/`targetVersion` với `setPhase` `:742`, `setTargetVersion` `:751`; panel `presentLogPanel` `:511`, `fitLogPanel` `:547` |
| `Sources/Features/Updates/UpdateCheckDuck.swift:13` | Vịt trên bốn cảnh check: `checking`/`found` → `.working`, `notFound` → `.idle`, `failed` → `.fail`; prop radar/thùng/cảnh báo; `accessory()` `:58` gói sân khấu 36 pt vào một ô 44×44 cho `NSAlert` |
| `Tests/UpdateUpgradePhaseTests.swift` | Mapping callback → pha, clamp tiến độ, vòng đời `targetVersion`, luật nút, Reduce Motion, VoiceOver |
| `Tests/ContrastTests.swift` | `testTheUpgradePillAndStampPaintAnOpaqueGroundUnderTheirTint` — thứ tự nền `surface` trước tint 15% |

## Trạng thái hiện tại

- **Xong, đang dùng thật:** panel tải/mở gói/cài đặt và panel check đều dùng
  scene mới; tám pha có choreography riêng, Reduce Motion tắt mọi vòng lặp và chỉ
  còn cross-fade 150 ms; toàn bộ trang trí `accessibilityHidden`, VoiceOver nghe
  `Announcer` đúng lúc chuyển pha và đọc `%` qua `PercentLoader`.
- **Chưa:** không có test tự động cho hình (chỉ pin cấu trúc và luật trạng thái);
  kiểm tra thị giác vẫn là thủ công 4 tổ hợp Light/Dark × Reduce Motion Off/On.
- **Ngoài scope:** `NSAlert` và panel check trên key window giữ nguyên cấu trúc
  (xem `UpdaterCheckAlertTests`).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo root.

```bash
# 1. Không còn panel log kiểu terminal trong driver; sheet mới thay vào.
grep -c 'UpdateLogSheet\|TerminalLogPanel' Sources/UpdaterUserDriver.swift   # kỳ vọng: 0
grep -n 'UpdateUpgradeSheet(log: updateLog' Sources/UpdaterUserDriver.swift # 513
grep -n 'updates.upgrade.title' Sources/UpdaterUserDriver.swift             # 527

# 2. Panel vẫn giữ sàn và luật bề rộng cũ.
grep -n 'minimumLogPanelWidth: CGFloat = 420\|func logPanelWidth(content' Sources/UpdaterUserDriver.swift
# kỳ vọng: 563 và 568

# 3. Đủ 8 pha; callback gọi setPhase 9 lần (installing và installsOnQuit lặp lại).
grep -c 'case checking\|case downloading\|case extracting\|case installing\|case retryingQuit\|case waitingForWork\|case installsOnQuit\|case done' Sources/Features/Updates/UpdateUpgradePhase.swift
grep -n 'setPhase(\.' Sources/UpdaterUserDriver.swift
# kỳ vọng: 8 pha, rồi 9 dòng — :237 :261 :287 :302 :404 :430 :435 :449 :460

# 4. Scene nằm trong panel check thay cho spinner.
grep -n 'UpdateUpgradeScene(phase: .checking' Sources/UpdaterUserDriver.swift   # :632
grep -c 'ProgressView()' Sources/UpdaterUserDriver.swift   # kỳ vọng: 0

# 5. Reduce Motion chặn mọi vòng lặp.
grep -c 'paused: reduceMotion' Sources/Features/Updates/UpdateUpgradeScene.swift   # kỳ vọng: 2

# 6. Copy: 28 key mới, agent trùng standard.
python3 -I scripts/gen-copy.py --check
grep -c 'updates.phase\.\|updates.progress\.\|updates.upgrade\.\|updates.details\.' Resources/Localization/copy/copy-sheets.json

# 7. Vịt trên alert check gắn làm accessoryView và là ảnh tĩnh.
grep -n 'accessoryView = UpdateCheckDuck' Sources/UpdaterUserDriver.swift   # :101, :171, :206, :217
grep -n 'isActive: false' Sources/Features/Updates/UpdateCheckDuck.swift     # :74
grep -n 'accessorySide: CGFloat = 44\|duckSide: CGFloat = 36' Sources/Features/Updates/UpdateCheckDuck.swift   # :49 và :51
grep -n 'case .checking, .found: return .working\|case .notFound: return .idle\|case .failed: return .fail' Sources/Features/Updates/UpdateCheckDuck.swift   # :28, :29, :30
```

Nếu một lệnh ở trên trả về số khác, tài liệu này đã lệch — sửa trước khi dùng
làm căn cứ.
