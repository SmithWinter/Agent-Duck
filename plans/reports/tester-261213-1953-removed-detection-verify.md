# Tester Verify — Wave 4 "removed detection" (phát hiện extension bị xoá tay)

**Vai trò:** Tester (không sửa code, không commit, không push — chỉ chạy lệnh verify và ghi report)
**Ngày:** 2026-12-13 19:54–20:0x (Asia/Saigon)
**HEAD khi verify:** `5a45ce0a` trên `main`. Không có scope-affecting flag (không `--yagni`).
**Nguồn AC:** `plans/reports/developer-261213-1931-removed-detection.md`. Mọi lệnh và grep dưới đây là tôi tự chạy / tự đọc trên state cuối của cây làm việc; số liệu trong report trước chỉ dùng để biết cần kiểm gì.

**Kết quả: 10/10 PASS.** Hai phát hiện phụ về doc-verify không thuộc 10 AC, liệt kê ở mục "Phát hiện ngoài AC" và "Residual".

---

## AC 1 — `recoverMoved`/`recoverMovedAsync`: record bị xoá tay ở lại history nguyên vẹn — **PASS**

Tự đọc `Sources/ConversionHistory.swift`:
- `recoverMoved(folders:found:)` tại dòng 332; `recoverMovedAsync` tại dòng 371. Hàm chỉ làm hai việc: bỏ qua record có thư mục cha không đọc được (`folderIsUnreadable`, dòng 343, hàm static tại dòng 383) và re-point `installedPath` khi app xuất hiện ở install folder khác (dòng 355–364, có guard `owned` để không giành app của record khác).
- Trong thân `recoverMoved` (dòng 332–368) **không có** `discardArchivedSource`, `store.removeIcon`, `records.removeAll`. Các lần xuất hiện còn lại của ba hàm này trong file nằm ở `undoRemove`-hỗ trợ (173, 181–182), `clear()` (306–310) và `removeImmediately` (487–489) — tức xoá chủ động trong app, đúng chủ đích.
- `grep -rn "pruneDeleted" Sources/ Tests/ docs/` → **0 kết quả** (exit 1). Đổi tên sạch.
- Call sites tự xác nhận: `grep -n recoverMoved` → `Sources/ConverterViewModel+Lifecycle.swift:17` (`onLaunch`), `:54` (`refreshExtensions`, kèm comment "A record whose app is gone stays, so the refresh cannot make the removed row vanish"), `Sources/ExtensionUpdater.swift:341` (`updateIfNeeded`).

Bằng chứng hành vi (tự chạy lại trong suite): `testRecoverMovedKeepsARecordWhoseAppIsGone` → **Passed**; `testRecoverMovedAsyncKeepsTheGoneRecordLikeTheSyncForm` → **Passed**; `testRecoverMovedFollowsAnAppMovedToAnotherInstallFolder` → **Passed**; `testRecoverMovedLeavesARecordAloneWhenItsFolderCannotBeRead` → **Passed** (xác nhận từ xcresult của lần chạy suite của tôi, xem AC tổng ở dưới).

## AC 2 — `removed` tách khỏi `issues`: không badge, không HealthBanner — **PASS**

Tự đọc `Sources/Features/Health/ExtensionHealthMonitor.swift`:
- `@Published private(set) var removed: Set<ConversionRecord.ID>` tại dòng 51, tách khỏi `issues` (dòng 32). Doc comment dòng 47–50 ghi rõ "earns no menu-bar badge, no banner and no Fix All entry".
- Trong `scan`/`apply`, `removed` không bao giờ được ghi vào `issues` (dòng 354–414: `issues = current` chỉ từ sweep findings).
- `grep -n "removed" Sources/Features/Shared/MenuBarIconState.swift Sources/Features/Health/HealthBanner.swift Sources/Features/Shared/ExtensionListFilter.swift Sources/Features/Health/BulkActions.swift` → **0 kết quả** (exit 1): badge, banner, filter "Cần chú ý" và BulkActions không hề biết đến `removed`.
- Suite: `testARemovedAppIsReportedOnceAndNotAsAnIssue` → **Passed** (assert không vào `issues`, chỉ post `extension-removed`).

## AC 3 — Confirm 2 nhịp chống false-positive khi app di chuyển — **PASS**

Tự đọc `ExtensionHealthMonitor.swift`:
- `static func splitRemovedForConfirmation(_:confirming:pending:visible:)` tại dòng 339–347: nhánh đầu (`!confirming`) luôn giữ lại toàn bộ missing; nhánh confirming chỉ áp dụng missing đã `pending` hoặc đã `visible`.
- `pendingRemovedConfirmation` (dòng 58) và `confirmDelay` (dòng 71, 5s) dùng chung nhịp với `splitForConfirmation` của `notRegistered`; trong `scan` (dòng 285–296) hai split chạy song song và cùng lên lịch confirming scan.
- Chuỗi chống false-positive khi di chuyển: lần quét 1 giữ lại (`heldBack`) → `recoverMoved` re-point đường dẫn → lần quét 2 thấy app tồn tại → missing rỗng. Suite: `testARemovalIsHeldBackUntilTheConfirmingScan` → **Passed**.

## AC 4 — `announcedKey` gộp health + removed pairs trong MỘT lần ghi — **PASS**

Tự đọc `ExtensionHealthMonitor.swift` dòng 416–424 (`announce`):
```swift
defaults.set(pairs.union(announced.intersection(heldPairs)).union(removedPairs).sorted(),
             forKey: Self.announcedKey)
```
Một lệnh `set` duy nhất gộp cả health pairs, held-back pairs và `removedPairs` (`"<uuid>:removed"`). Ngoài ra `apply` (dòng 376–390) khi chỉ có health findings (`foundRemoved == nil`) giữ `keptRemoved = removed.filter { live.contains($0) }`, nên quét sức khoẻ sau không mất trạng thái removed. Suite: `testAHealthScanKeepsTheRemovalPair` → **Passed**; `testARemovalThatStaysGoneIsAnnouncedOnce` → **Passed** (không re-notify); `testAReinstallClearsTheRemovalAndALaterDeletionIsAnnouncedAgain` → **Passed** (cặp rời announced khi cài lại, xoá tiếp báo lại đúng một lần).

## AC 5 — Notification id `extension-removed`, click → Settings → Extensions — **PASS**

Tự đọc `ExtensionHealthMonitor.swift`:
- Dòng 474: `static let extensionsRemovedID = "extension-removed"` (tách khỏi `extensionsID = "extension-health"` dòng 471).
- `page(for:)` dòng 501–507: `case extensionsID, extensionsRemovedID: return .extensions`.

## AC 6 — `InstallFolderWatcher`: DispatchSource, debounce 1.5s, skip khi bận — **PASS**

Tự đọc `Sources/Features/Health/InstallFolderWatcher.swift` (file mới, 55 dòng):
- `DispatchSource.makeFileSystemObjectSource` với `open(folder, O_EVTONLY)`, mask `[.write, .delete, .rename]` (dòng 48), `cancelHandler` đóng fd (dòng 51), queue serial riêng.
- Tự đọc `ExtensionHealthMonitor.swift`: `watcherDelay = 1_500_000_000` (dòng 73); `folderChanged()` (dòng 200–203) `guard !BulkActions.shared.resignBusy, !ConverterViewModel.shared.isRunning else { return }` rồi `scanSoon(after: Self.watcherDelay)`. Giới hạn 16 thư mục (`maxWatchedFolders`, dòng 82) và chỉ watch thư mục tồn tại/đọc được (`watchedFolders(for:)` dòng 176–190).
- Suite: `testTheWatcherReportsAChangeInAWatchedFolder` → **Passed**.

## AC 7 — Activation scan throttle ≥ 10s, đặt trong `start(history:)` — **PASS**

Tự đọc `ExtensionHealthMonitor.swift`:
- `activationThrottle: TimeInterval = 10` (dòng 78); `scanOnActivation()` (dòng 163–170) trả về sớm nếu `now.timeIntervalSince(last) < Self.activationThrottle`.
- Observer `NSApplication.didBecomeActiveNotification` đăng ký trong `start(history:)` (dòng 141–147), không phải trong `App.swift` — đúng ghi chú lệch #3 của Developer (app menu-bar resident, observer trên Window chỉ sống khi cửa sổ mở). `Sources/App.swift` không bị sửa trong wave (xác nhận qua `git show 6acc408d --stat`, không có App.swift).

## AC 8 — UI 3 bề mặt theo brief — **PASS**

Tự đọc từng file:
- `Sources/UserModeView.swift`: cột 360pt (dòng 69); `isRemoved` dòng 1577–1580 (check `healthMonitor.removed` + `installedPath` + `fileExists` lại); dấu `minus.circle` + `Theme.Colors.mute` dòng 1525–1526; subtitle `"<main.recent.removed_short> · <when>"` dòng 1587–1588; `attentionCount`/`healthyCount` dòng 1637–1645 loại `isRemoved`. Không có chip thứ ba.
- `Sources/SettingsView.swift`: `StatusPill(kind: .removed)` dòng 1000–1005 (không phụ thuộc `installed`); subtitle dòng 1027 `"\(version) • \(t("settings.extensions.row.removed"))"` (key `missing_app` hardcode đã bỏ — `grep missing_app Sources/` → 0 kết quả trong source, chỉ còn trong copy JSON như ghi chú lệch #2).
- `Sources/Design/Components.swift`: `case removed` (dòng 16), symbol `minus.circle` (24), tint `mute` (35), text `body` (46), `.fixedSize()` (69).
- `Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift`: `isRemovedExternally` dòng 46–48 (`record.installedPath != nil && installedPath == nil` — guard chưa từng cài đúng); pill `.removed` cạnh OriginLabel dòng 208–209; `app_path` hiển thị `record.installedPath ?? "—"` màu mute dòng 87–89; note `extension.detail.removed_note` dòng 102–109.

## AC 9 — Copy 7 key × 4 biến thể, đúng file, không emoji, 585 keys — **PASS**

Tự chạy:
- `python3 -I scripts/gen-copy.py` → `ok ... (585 keys)` cho cả 4 bảng (en/vi × Copy/CopyAgent).
- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (585 keys)`, exit 0.
- Tự parse JSON: tổng key 15 file copy = **585** (copy-settings 119, copy-main 97, copy-sheets 103, …). 7 key mới đúng file theo brief: 3 trong `copy-settings.json`, 1 trong `copy-main.json`, 3 trong `copy-sheets.json`; mỗi key đủ 4 biến thể `standard/agent × en/vi`; script check emoji của tôi → không có emoji. Nội dung biến thể khớp từng chữ với bảng trong designer brief (ví dụ `settings.extensions.status.removed`: "Removed outside app" / "Đã gỡ ngoài app" / "Vanished from base" / "Mất dấu khỏi căn cứ").
- Mỗi key xuất hiện đúng 1 lần trong `Resources/Localization/copy/*.json` (vòng `grep -h | wc -l` cho cả 7 key + các key cũ trong block docs → đều 1).

## AC 10 — `dueForUpdateCheck` cần app trên đĩa; "Kiểm tra store" ẩn khi app bị xoá — **PASS**

Tự đọc `Sources/ExtensionUpdater.swift` dòng 307–319:
```swift
&& rec.installedPath.map { FileManager.default.fileExists(atPath: $0) } == true
```
trong `dueForUpdateCheck`, với comment giải thích việc rebuild sẽ cài lại app người dùng vừa xoá. Tự đọc `Sources/SettingsView.swift` dòng 1038–1042: `if rec.storeId != nil, installed { Button(t("settings.extensions.row.check_store")) ... }` — ẩn khi `!installed`.

---

## Lệnh verify chính (tự chạy, kết quả thật)

| Lệnh | Kết quả |
|---|---|
| `python3 -I scripts/gen-copy.py` | `ok ... (585 keys)` × 4 bảng, exit 0 |
| `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (585 keys)`, exit 0 |
| `bash scripts/test.sh` (chạy nguyên văn, background, ~6 phút) | **exit 0**, `Test Suite 'All tests' passed … Executed 1073 tests, with 0 failures (0 unexpected)`; `** TEST SUCCEEDED **`; các bước xcodegen, appcast writer, release dry run, re-sign refusal sweep, copy tables (585 keys), localization literals (373 vi keys, 585 copy keys), batch test picker đều `ok`; dòng cuối `all green` |
| xcresult `.build/test-dd/Logs/Test/Test-Vibeduck-2026.12.13_19-55-10-+0700.xcresult` (của lần chạy trên) | 1073 test case, **0 non-Passed**; 11 test mới/đổi tên của wave (4 `testRecoverMoved*` + 7 test monitor removed) đều `Passed` |
| Block kiểm chứng `docs/features/health.md` (7 mục) | Mục 1–4, 6, 7 khớp: 15 file Health; anchors 34/136/223/354/416, watcher 12, warningWindow 25, keptReports 41, ReportExcerpt 16/19/22; monitor start ở App.swift 264/268; vòng key không in "THIẾU"; vi.strings đếm 1 cho câu `invalidSignature` (đúng trạng thái "chưa dịch" mà doc ghi); grep notarize rỗng. **Mục 5 lệch một số — xem Phát hiện ngoài AC.** |
| Block kiểm chứng `docs/features/main.md` | Khớp toàn bộ: 15 file Main; anchors 28/33/52/827/893/950/1577/1312/32/398; 3 key removed mỗi key đúng 1 lần; 12 key onboard |
| Block kiểm chứng `docs/user-guide/suc-khoe-ky-lai-go-cai.md` | Khớp: anchors scanOnActivation 163 / watcher 12; `sed -n '486,500p'` đúng `removeImmediately`; `recoverMoved` 332/371; `removed` 51; vòng 18 key không "THIẾU"; pluginkit `-r`/`-a` ở dòng 41–42 |
| `git log --format=%B 65ed06ff..main > /tmp/trailer-check.txt; grep "Generated by Mistral Vibe\|Co-Authored-By: Mistral Vibe" /tmp/trailer-check.txt` | **0 kết quả** (exit 1). 3 commit trong range: `6acc408d`, `71dedea4`, `5a45ce0a` |
| `git status --short` | Chỉ `?? plans/reports/designer-261213-1948-removed-detection-audit.md` (report audit của Designer chưa commit — không phải code, tôi không tự xử lý) |

## Phát hiện ngoài AC (doc-verify, không chặn 10 AC)

1. **`docs/features/health.md` mục 5 ghi sai kỳ vọng cho `ExtensionResignerTests`.** Lệnh trong doc: `grep -c "func test" Tests/ExtensionHealthMonitorTests.swift Tests/ExtensionResignerTests.swift …`, doc ghi "kỳ vọng: 16, 13, 7, 30, 9, 10, 11"; thực tế ra **16, 22, 7, 30, 9, 10, 11**. Số 13 là sai: `Tests/ExtensionResignerTests.swift` có 22 `func test` và file này **không đổi** trong wave (`git show 71dedea4:Tests/...` và `71dedea4^:...` đều 22). Lệch được viết vào doc trong chính commit `71dedea4` (bản `71dedea4^` chưa có dòng kỳ vọng này). 16 cho `ExtensionHealthMonitorTests` thì đúng. Reproduce: `grep -c "func test" Tests/ExtensionResignerTests.swift` → 22. Đây là lỗi accuracy của commit docs, nên sửa số 13 → 22 (hoặc đếm chặt hơn) ở lần doc-pass sau.
2. **`docs/features/extension-detail.md` block 2/4 còn neo cũ (pre-existing, Designer audit đã ghi nhận cùng nhóm lệch):** doc kỳ vọng `remove` :386, `undoRemoval` :405, `commitPendingRemoval` :420, `removeImmediately` :466 và `sed -n '460,470p'` — thực tế :406, :425, :440, :486, và dải 460–470 rơi vào `persistPendingRemoval`. Xác nhận pre-existing: các con số này giống hệt ở `71dedea4^`, commit `71dedea4` chỉ sửa anchors block 1 (:7/:156/:293/:300 — đã verify khớp) chứ không sửa block 2/4. Không phải lỗi của wave; nêu để doc-pass sau xử lý.

## Residual

- **Không verify được trực quan trạng thái removed trên GUI:** không được đụng dữ liệu thật của máy (history thật, `/Applications`, profile Chrome/Safari), nên không thể tạo trạng thái removed thật để nhìn pill/subtitle/notification trên màn hình. Hành vi được verify qua code tự đọc + 11 unit test của wave chạy Passed trong suite; phần nhìn trực quan để lại cho người dùng/PM check thủ công nếu muốn.
- Notification thật (`extension-removed` post qua UNUserNotificationCenter) không bắn được trong verify vì cùng lý do trên; test dùng seam `postNotification` đếm lần gọi.

## Câu hỏi chưa giải quyết

- Không có câu hỏi mới ngoài hai mục Developer đã nêu (dọn key chết `settings.extensions.row.missing_app`; thêm "Chuyển đổi lại" vào menu Settings) — thuộc quyết định PM, không thuộc phạm vi verify.

---

**Tổng: 10/10 PASS, 0 FAIL.** Phát hiện ngoài AC: 2 mục doc-accuracy (1 do commit docs của wave đưa vào, 1 pre-existing). Residual: verify trực quan GUI chưa thực hiện được vì ràng buộc không đụng dữ liệu thật.

Status: DONE_WITH_CONCERNS
Summary: Cả 10 AC của wave 4 removed detection đều PASS bằng lệnh tự chạy (suite 1073 tests xanh, gen-copy 585 keys, các block docs khớp) và đọc code trực tiếp; không có AI trailer trong 3 commit mới. Hai lệch nhỏ về doc-verify (số test kỳ vọng sai trong health.md do commit 71dedea4, neo cũ pre-existing trong extension-detail.md) không thuộc 10 AC và không chặn ship.
Concerns: `docs/features/health.md` mục 5 ghi "kỳ vọng 13" cho ExtensionResignerTests trong khi thực tế 22 (lỗi do commit 71dedea4 viết vào, số 16 cho ExtensionHealthMonitorTests thì đúng); khuyến nghị sửa 13 → 22 trước publish. Working tree còn 1 file chưa track: report audit của Designer (không phải code, để PM quyết).
