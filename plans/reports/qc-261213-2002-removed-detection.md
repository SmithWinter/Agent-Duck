# QC Audit — Wave 4 "removed detection" (phát hiện extension bị xoá tay)

**Vai trò:** QC (read-only tuyệt đối với code/test/docs; chỉ ghi report này)
**Ngày:** 2026-12-13 20:02 (Asia/Saigon)
**HEAD khi audit:** `e805b03f` trên `main`. Base: `65ed06ff`. Không có scope-affecting flag.
**Phạm vi:** 4 commit `6acc408d`, `71dedea4`, `5a45ce0a`, `e805b03f` — toàn bộ diff `65ed06ff..main`.

---

## Verdict tổng: **SHIP**

Không tìm thấy bug chặn ship. 9/9 mục săn bug đều an toàn (có dẫn chứng). 4 commit đều ACCEPT. 3 report vai trước được re-confirm độc lập bằng lệnh của tôi. 6 deviation của Developer được re-confirm. Còn một số remaining risks nhỏ, không chặn.

---

## 1. Săn bug tiềm ẩn (9 mục)

### Mục 1 — Vòng đời InstallFolderWatcher: **AN TOÀN**

Dẫn chứng (`Sources/Features/Health/InstallFolderWatcher.swift` + `ExtensionHealthMonitor.swift`):

- **Idempotent start:** `start(history:)` có `guard self.history == nil else { return }` tại `ExtensionHealthMonitor.swift:137` — gọi nhiều lần không tạo thêm timer/observer/watcher.
- **DispatchSource đúng chuẩn:** `makeSource` dùng `open(folder, O_EVTONLY)` (chỉ đọc descriptor), `DispatchSource.makeFileSystemObjectSource` với mask `[.write, .delete, .rename]`, `setCancelHandler { close(descriptor) }` đóng fd khi huỷ, `resume()` sau khi set handler. Queue serial riêng (`vibeduck.install-folders`).
- **Không retain cycle:** closure `fire` trong `update` dùng `[weak self]`, `onChange` lưu strong nhưng được nil trong `stop()`. Monitor giữ watcher; watcher không giữ monitor strong. Không leak.
- **Tập thư mục cập nhật đúng:** `recordsWatch = history.$records.dropFirst().sink { ... watchFolders(of: records) }` tại `:152-155` — mỗi lần history đổi, `watcher.update(folders:)` chạy: folder cũ bị huỷ (`source.cancel()` + xoá khỏi dict), folder mới được thêm, folder giữ nguyên không re-arm (kiểm tra `sources[folder] == nil`).
- **Thư mục không tồn tại:** `watchedFolders(for:)` tại `:182-190` chỉ nhận thư mục `fileExists && isDirectory`; `makeSource` trả nil nếu `open` thất bại (volume mất, không quyền) — im lặng, không watch, activation + chu kỳ 6h vẫn phủ (đúng như doc comment).
- **Giới hạn:** `maxWatchedFolders = 16` tại `:82`, `Set(folders.sorted().prefix(16))`.

### Mục 2 — Announce gộp 1 lần ghi: **AN TOÀN**

Dẫn chứng (`ExtensionHealthMonitor.swift:416-452`):

- Một lệnh `defaults.set(pairs.union(announced.intersection(heldPairs)).union(removedPairs).sorted(), forKey: Self.announcedKey)` tại `:425` — gộp cả health pairs (`id:healthRaw`) và removed pairs (`id:removed`) trong một lần ghi.
- **Record vừa removed vừa có health issue:** hai loại pair dùng format khác nhau (`id:healthRaw` vs `id:removed`), cùng tồn tại trong mảng đã lưu — không xung đột. Tuy nhiên, trong thực tế một record hoặc là app còn trên đĩa (có thể có health issue) hoặc là app mất (removed) — không thể cùng lúc cả hai, vì `scan()` phân vào `targets` hoặc `missing` rõ ràng (`:238-245`).
- **Removal rồi reinstall trong cùng cửa sổ announce:** đã trace qua logic — nếu app được cài lại trước confirming scan, `removed` về rỗng, `removedPairs` rỗng, cặp `id:removed` rơi khỏi `announcedKey`, không thông báo. Nếu xoá lại sau, thông báo lại đúng 1 lần. Test `testAReinstallClearsTheRemovalAndALaterDeletionIsAnnouncedAgain` (`:285`) ghim hợp đồng này.

### Mục 3 — recoverMoved: **AN TOÀN**

Dẫn chứng (`Sources/ConversionHistory.swift:332-368`):

- **Nhiều record trùng bundle id:** `found.remove(at: i)` tại `:358` — mỗi app chỉ bị claim bởi một record (theo thứ tự `judgeable`, record mới nhất trước vì `records` newest-first). `owned` set tại `:350` loại app đã có record khác trỏ tới.
- **Trùng path:** `standardizedPath` (`:393-396`) resolve symlink + NFD normalize, so sánh chính xác.
- **Race với watcher callback:** watcher trigger scan sau 1.5s (`watcherDelay`); `recoverMoved` chạy trên refresh/launch/updateIfNeeded. Cơ chế confirm 2 nhịp của monitor (`splitRemovedForConfirmation`) giữ app đang di chuyển không bị báo removed sai. Hai cơ chế bổ trợ nhau, không xung đột.
- **`installedPath == nil`:** guard tại `ExtensionHealthMonitor.swift:239` (`guard let path = rec.installedPath, !path.isEmpty else { continue }`) — record chưa từng cài không bao giờ vào tập `missing`. Test `testARecordThatNeverInstalledIsNeverRemoved` (`:335`) ghim.

### Mục 4 — Activation throttle 10s: **AN TOÀN**

Dẫn chứng (`ExtensionHealthMonitor.swift:163-170`):

- `lastActivationScan` cập nhật trước khi schedule scan (`:168`), throttle check đơn giản `now.timeIntervalSince(last) < 10` — không có state cũ sót.
- **Watcher bypass đúng:** `folderChanged()` tại `:200-203` gọi `scanSoon(after: watcherDelay)` trực tiếp, KHÔNG đi qua `scanOnActivation()` — sự kiện watcher không bị throttle 10s. Throttle chỉ áp cho `didBecomeActive`. Thiết kế đúng: watcher phát hiện xoá cần phản ứng nhanh (1.5s), activation chỉ là mạng lưới an toàn.

### Mục 5 — Tương tác removed với auto-update: **AN TOÀN**

Dẫn chứng (`Sources/ExtensionUpdater.swift:309-319, 338-342`; `Sources/SettingsView.swift:1038-1040`):

- `dueForUpdateCheck` tại `:316` thêm `&& rec.installedPath.map { FileManager.default.fileExists(atPath: $0) } == true` — record app đã xoá bị loại khỏi danh sách cần check.
- `updateIfNeeded` tại `:341` gọi `history.recoverMoved()` trước, re-point app di chuyển trước khi filter — app di chuyển sang folder khác vẫn được update bình thường.
- Settings menu ẩn "Kiểm tra store" khi `!installed` (`:1038`) — không rebuild app đã xoá qua UI thủ công.
- Không có path nào khác trong `ExtensionUpdater` đụng record gone mà không check file existence.

### Mục 6 — Thread/isolation: **AN TOÀN**

- Monitor là `@MainActor` — toàn bộ state (`issues`, `removed`, `pendingConfirmation`, `pendingRemovedConfirmation`) chỉ mutate trên main actor.
- Watcher callback chạy trên background queue, bọc `Task { @MainActor in self?.onChange?() }` — đúng isolation.
- `sweep` chạy qua `ProcessSupervisor.offPool` — off main thread.
- `postNotification` là `nonisolated static`, gọi từ callback của `UNUserNotificationCenter.requestAuthorization` (background queue) — `UNUserNotificationCenter.add()` thread-safe.
- `@Published removed` chỉ set trong `apply()` (MainActor) — không gây re-render vòng.

### Mục 7 — Notification: **AN TOÀN**

Dẫn chứng (`ExtensionHealthMonitor.swift:478-492`; `Sources/App.swift:649-670`):

- **User từ chối quyền:** `guard granted else { return }` tại `:485` — im lặng, đúng thiết kế (không spam prompt).
- **Click khi app bận:** `NotificationRouter.didReceive` tại `App.swift:658-669` dispatch main queue, gọi `HealthNotifications.openSettings(.extensions)` — chỉ mở Settings window, không xung đột với flow đang chạy.
- **ID trùng:** `extension-removed` (`:474`) khác biệt với `extension-health`, `certificate-expiry`, `certificate-renewed` — không collision. `page(for:)` route cả `extensionsID` và `extensionsRemovedID` về `.extensions` (`:501-507`).

### Mục 8 — PM docs fix e805b03f: **VERIFIED (phát hiện 1 mục nhỏ pre-existing)**

Tự chạy lại các block kiểm chứng:

| Claim trong e805b03f | Lệnh của tôi | Kết quả |
|---|---|---|
| health.md: kỳ vọng `16, 22, 7, 30, 9, 10, 11` | `grep -c "func test" Tests/ExtensionHealthMonitorTests.swift Tests/ExtensionResignerTests.swift ...` | `16, 22, 7, 30, 9, 10, 11` — khớp |
| extension-detail.md block 2/4: `:406, :425, :440, :486` | `grep -n "func remove\|func undoRemoval\|func commitPendingRemoval\|removeImmediately" Sources/ConversionHistory.swift` | `406, 425, 440, 486` — khớp |
| extension-detail.md: `sed -n '480,486p'` | `sed -n '480,486p' Sources/ConversionHistory.swift` | rơi đúng vào `removeImmediately` — khớp |
| extension-detail.md prose :33-41: `isForeign` :38, `actionButtons` :156, NSWorkspace :295, inspect :300/:306 | grep tương ứng | khớp |
| suc-khoe block 4: BulkActions `:305, :345, :390, :508` | `grep -n "func fixAll\|func resignAll\|func resignOne\|func reinstallSafariExtension" Sources/Features/Health/BulkActions.swift` | `305, 345, 390, 508` — khớp |
| suc-khoe prose: `SettingsView.swift:561` | `grep -n "reinstallSafariExtension" Sources/SettingsView.swift` | `:561` — khớp |
| suc-khoe prose: `ConverterViewModel+Lifecycle.swift:99-112` | `grep -n "func syncLoginItem" Sources/ConverterViewModel+Lifecycle.swift` | `:99` — khớp (dải 99-112 hợp lý) |
| e805b03f chỉ sửa docs | `git show e805b03f --stat` | 3 file docs, 0 file code — đúng |

**FINDING nhỏ (mức độ: cosmetic, pre-existing, không chặn ship):** `docs/features/extension-detail.md` phần prose dòng 46-73 vẫn còn neo dòng cũ: `:386` (thực tế `:406`), `:405` (`:425`), `:420` (`:440`), `:431` (`:451`), `:466` (`:486`), `SettingsView.swift:160` (`:161`), `UserModeView.swift:881` (`:1065`). Các neo này đã stale từ base `65ed06ff` (base doc ghi `:386/:405/:420/:466` trong khi actual base là `:410/:429/:444/:490`). Wave 4 không làm stale thêm — commit `6acc408d` chỉ dịch chuyển các dòng này (do thêm code ở trên). `e805b03f` sửa block kiểm chứng (block 2/4) nhưng chưa đụng phần prose. Đề xuất: PM tự fix ở doc-pass sau (chỉ sửa số dòng trong prose, không đụng code).

### Mục 9 — Re-confirm Designer 1948 và Tester 1953 bằng lệnh độc lập: **CONFIRMED**

Tự chạy (không chỉ đọc report):

- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (585 keys)`, exit 0 — khớp Tester AC 9.
- `grep -c "func test" Tests/ExtensionResignerTests.swift` → **22** (khớp số đã sửa trong health.md; Tester phát hiện đúng con số 13 sai).
- `grep -rn "pruneDeleted" Sources/ Tests/ docs/` → 0 kết quả — khớp Tester AC 1.
- `grep -n "removed" MenuBarIconState.swift HealthBanner.swift ExtensionListFilter.swift BulkActions.swift` → 0 kết quả — khớp Tester AC 2 (removed không vào badge/banner/filter/fixAll).
- 7 key mới mỗi key đúng 1 file, đủ 4 biến thể `standard/agent × en/vi` — tự parse JSON xác nhận. Script kiểm emoji: không có emoji.
- `git log --format="%B" 65ed06ff..main | grep -i "mistral\|co-author\|generated"` → 0 kết quả — không có AI trailer, khớp Tester.
- Designer 1948: token `.removed` dùng `mute`/`body` đúng brief; contrast đã có test `testStatusTextMeetsAAOnItsPillTint` với cặp `body on mute` tại `Tests/ContrastTests.swift:136` (file không đổi trong wave, cover sẵn). UI 3 bề mặt đều khớp brief. ACCEPT của Designer là đúng.

---

## 2. Chấm 4 commit

| Commit | Nội dung | Ruling |
|---|---|---|
| `6acc408d` | feat(health): code + test + copy | **ACCEPT** — implementation sạch, đúng 6 PM ruling, 16 test monitor + 4 test history đều có, không đụng gì ngoài scope |
| `71dedea4` | docs(health): 5 file doc + 2 report | **ACCEPT** — docs mô tả đúng code; có 1 lỗi accuracy nhỏ (số test 13 thay vì 22 trong health.md) nhưng đã được e805b03f sửa sau |
| `5a45ce0a` | docs(reports): sửa SHA trong developer report | **ACCEPT** — trivial, đúng (không có trailer trong commit thật) |
| `e805b03f` | docs(features): fix anchors + test count | **ACCEPT** — mọi fix đều verified bằng lệnh của tôi (xem mục 8), chỉ đụng 3 file docs |

## 3. Chấm report 3 vai trước

| Report | Verdict của họ | QC re-confirm | Objection |
|---|---|---|---|
| Designer 1948 (audit) | NO FIX NEEDED, 6/6 ACCEPT + 6 deviation ACCEPT | CONFIRMED — tự verify token, contrast, UI, copy, notification routing | Không có |
| Developer 1931 (implement) | Hoàn thành, 7 ghi chú lệch | CONFIRMED — 7 lệch đều hợp lý, có lý do (xem mục 4) | Không có |
| Tester 1953 (verify) | 10/10 PASS, DONE_WITH_CONCERNS | CONFIRMED — tự chạy lại gen-copy, grep test count, grep pruneDeleted, kiểm tra anchors; 2 phát hiện doc-accuracy của Tester là đúng (1 đã được e805b03f sửa, 1 pre-existing) | Không có |

## 4. Re-confirm 6 deviation của Developer (PM đã ruling, Designer+Tester đã accept)

| Deviation | QC re-confirm | Dẫn chứng |
|---|---|---|
| (a) Activation observer trong `start(history:)` thay vì App.swift | **CONFIRMED an toàn** | `App.swift:264` gọi `start(history:)`, observer đăng ký tại `ExtensionHealthMonitor.swift:144-147` phủ mọi lần app active (menu-bar resident) — đúng hơn so với observer trong Window body |
| (b) Watcher mask `[.write, .delete, .rename]` | **CONFIRMED an toàn** | `InstallFolderWatcher.swift:48`; O_EVTONLY read-only, cancel handler đóng fd; folder không mở được thì bỏ qua im lặng |
| (c) `folderIsUnreadable`/`announcedKey` widen module-internal | **CONFIRMED an toàn** | `ConversionHistory.swift:383` static internal; `ExtensionHealthMonitor.swift:59` static internal — cần cho test seam và chia sẻ định nghĩa giữa monitor và history |
| (d) Giữ key `missing_app` | **CONFIRMED đúng PM ruling** | `grep missing_app Sources/` → 0 call site, chỉ còn trong `copy-settings.json:262`; giữ để đúng 585 keys, cleanup candidate wave sau |
| (e) `dueForUpdateCheck` yêu cầu app trên đĩa + ẩn Check store | **CONFIRMED bắt buộc** | `ExtensionUpdater.swift:316` guard fileExists; `SettingsView.swift:1038` ẩn nút khi `!installed` — nếu không có, auto-update sẽ rebuild app user vừa xoá |
| (f) `pruneDeleted` → `recoverMoved` | **CONFIRMED đúng ruling** | `grep -rn pruneDeleted` → 0; record giữ nguyên trong history, chỉ re-point khi app di chuyển |

---

## 5. Verdict cuối

**SHIP**

### Remaining risks (không chặn ship)

1. **Doc anchor stale pre-existing:** `docs/features/extension-detail.md` prose dòng 46-73 còn neo `:386/:405/:420/:431/:466` (thực tế `:406/:425/:440/:451/:486`). Pre-existing từ base, cosmetic, doc-only. PM tự fix ở doc-pass sau.
2. **GUI visual chưa verify trực quan:** Tester đã ghi nhận — không đụng dữ liệu thật nên không thể nhìn pill/subtitle/notification trên màn hình. 11 unit test mới của wave cover hành vi; phần nhìn để PM check thủ công nếu muốn.
3. **Key chết `settings.extensions.row.missing_app`:** còn trong `copy-settings.json:262`, không call site. PM quyết định dọn wave sau (sẽ hạ 585 → 584 keys).
4. **Không có "Convert again" trong Settings row menu cho record removed:** đúng scope (PM ruling — ngoài scope wave này). Nút đã có ở RecentConversions và menu bar.
5. **Subtitle dùng `installed` (file-exists) thay vì `isRemoved` (monitor state):** trên volume chưa mount, subtitle có thể hiện "Không còn trên máy" trong khi pill chưa hiện — cosmetic nhỏ, không sai thực tế (app đúng là không truy cập được lúc đó).

### PM cần tự fix (nếu có, chỉ fix nhỏ)

- Sửa neo dòng trong prose `docs/features/extension-detail.md` dòng 46-73 (`:386→:406`, `:405→:425`, `:420→:440`, `:431→:451`, `:466→:486`, `SettingsView.swift:160→:161`, `UserModeView.swift:881→:1065`). Doc-only, không đụng code.

### Câu hỏi chưa giải quyết

Không có câu hỏi mới. Hai câu hỏi Developer nêu (dọn key `missing_app`, thêm "Chuyển đổi lại" vào Settings menu) đã có trong PM ruling — không thuộc phạm vi QC.

---

Status: DONE
Summary: Audit toàn bộ diff wave 4 (4 commit, 26 file) — 9/9 mục săn bug đều an toàn có dẫn chứng file:dòng, 4 commit ACCEPT, 3 report vai trước re-confirm bằng lệnh độc lập, 6 deviation re-confirm. Verdict SHIP, không có bug chặn; còn 1 doc anchor stale pre-existing (cosmetic) và một số remaining risks nhỏ không chặn.
Concerns: `docs/features/extension-detail.md` prose dòng 46-73 còn neo stale (pre-existing từ base, e805b03f mới fix block kiểm chứng chưa đụng prose) — PM tự fix doc-only ở pass sau.
