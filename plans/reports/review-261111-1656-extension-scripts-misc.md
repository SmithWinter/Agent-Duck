# Review — Extension, scripts, build, và các feature phụ

- **Ngày:** 2026-11-11 16:56 (Asia/Saigon)
- **Phiên bản đang xét:** 2.0.10-beta (`MARKETING_VERSION` trong `project.yml`)
- **Vai trò:** review sub-agent, chế độ READ-ONLY. Không sửa file nào ngoài báo cáo này. Không chạy `release.sh`, `build.sh`, không commit, không push.
- **Phạm vi:** `Sources/Features/{AgentMode,ChromeImport,Intro,About,Advanced,Animation,BatchConvert,CompatibilityCheck,Language,SafariAlternatives,Shortcuts,Sound,StoreButton}`, `Extension/`, `scripts/` (`release.sh`, `re-sign.sh`, `pin-engine.sh`, `gen-copy.py`, `gen-sounds.py`), `build.sh`, `dmg/make-dmg.sh`, `project.yml`, `Info.plist`, `Vibeduck.entitlements`, `Resources/Localization` (chỉ tính nhất quán key en/vi).
- **Ngoài phạm vi:** phần còn lại của `Sources/` — chỉ đọc để xác nhận finding.
- **Đã biết, không báo lại:** release chính thức không ghi vào `appcast-beta.xml` (agent khác đang sửa `release.sh`).

## Cách kiểm chứng

Mọi finding dưới đây đều đọc trực tiếp code. Ba điểm được kiểm chứng bằng thực nghiệm:

1. `git ls-files` + `git check-ignore` cho `sparkle-private-key.txt`.
2. `python3 -I scripts/gen-copy.py --check` (chỉ đọc, exit 0 — bảng copy khớp JSON).
3. Một snippet Swift để xác nhận ngữ nghĩa `URL.appendingPathComponent` với `..` (dùng cho finding #3).

## Findings

### 1. `--resume` bỏ qua `--dry-run` và publish thật — HIGH, confirmed

**Vị trí:** `scripts/release.sh:783-799`, `scripts/release.sh:747-756`

```
783  preflight
784  if [ "$RESUME" = 1 ]; then
785    publish_resume
786    step "Released Agent Duck $VERSION"
787    exit 0
788  fi
789
790  build_app
791  sign_dmg
792  write_appcast
793
794  if [ "$DRY_RUN" = 1 ]; then
795    dry_run_summary
796    exit 0
797  fi
```

Cổng `DRY_RUN` nằm **sau** nhánh `RESUME`. `publish_resume` (`:747`) gọi `tag_release`, `push_source`, `publish_feeds`, `source_release` — tất cả đều là thao tác thật:

- `push_source` (`:682-685`): `git push origin main` + `git push origin refs/tags/v$VERSION`
- `publish_feeds` (`:690-720`): clone repo public, commit, `git push`, và `gh api -X PATCH gists/$LEGACY_GIST_ID` (`:716`)
- `source_release` (`:760-781`): `gh release create` / `gh release edit` (`:775`)

**Kịch bản thất bại:** một release chết sau bước commit appcast (ví dụ `publish_feeds` timeout). Người vận hành muốn "xem trước" nên chạy:

```
scripts/release.sh 2.0.10-beta --beta --resume --dry-run
```

`preflight` cho qua vì `--dry-run` nới lỏng kiểm tra branch (`:289-291`) và working tree (`:296-302`), rồi script **push main, push tag, push appcast lên repo public, PATCH legacy Gist, tạo GitHub release**. Trái hoàn toàn với hợp đồng đã ghi trong header (`:29-31`: "No commit, tag, push, Gist or GitHub changes") và trong usage (`:85-87`).

Đây là loại lỗi tệ nhất trong một script phát hành: một flag an toàn lại kích hoạt đúng thứ nó hứa sẽ không làm.

**Đề xuất:** đặt `if [ "$DRY_RUN" = 1 ]` **trước** nhánh `RESUME`, hoặc `die` khi cả hai flag cùng bật.

---

### 2. App không phản hồi bị đọc thành "chưa cài đặt" — sai trạng thái nút và báo "Removed ✓" giả — MEDIUM-HIGH, confirmed

**Vị trí:**
- `Extension/SafariWebExtensionHandler.swift:61-63` — payload timeout
- `Extension/Resources/content.js:126`, `:134-135` — cache câu trả lời
- `Extension/Resources/content.js:164-168` — vòng poll của remove

Handler trả về, khi hết 2 giây không có app trả lời:

```swift
let timeoutPayload: [String: Any] = type == "installed"
    ? ["installed": false, "state": "unreachable"]
    : ["state": "unreachable"]
```

`content.js` chỉ kiểm tra kiểu, không kiểm tra `state`:

```js
if (res && typeof res.installed === 'boolean') {
  installedById.set(id, res.installed);   // :135
  apply();
}
// No definitive answer (app unreachable): leave uncached so a later tick retries.
```

Comment nói "leave uncached", nhưng `false` **là** boolean nên nó bị cache như một câu trả lời dứt khoát. Tệ hơn, `refreshInstalled` (`:126`) thoát sớm khi `installedById.has(id)`, nên không bao giờ hỏi lại trong phiên trang đó.

**Kịch bản A (trạng thái nút sai):** người dùng mở một trang extension trên Chrome Web Store khi Agent Duck chưa chạy. Sau 2 giây handler timeout → `installedById[id] = false` → nút hiện "Add to Safari" dù extension **đã** có trong Safari. Người dùng bấm vào và cài lại lần nữa. Mở app lên cũng không sửa được: cache đã chốt, phải reload trang.

**Kịch bản B (báo thành công giả):** người dùng bấm "Remove from Safari" đúng lúc app đang bận (một conversion giữ main actor, hoặc appex bị spawn nguội vượt 2 giây). Vòng poll ở `:164` nhận `installed: false` từ timeout, rồi `:167-168`:

```js
if (installed === false) {
  installedById.set(id, false);
  setState(msg('removed'), msg('goneFromSafari'), 1, '#B23B32');
```

Trang hiện "Removed ✓ / Gone from Safari" trong khi **không có gì bị xoá**. Người dùng tin là đã gỡ.

**Đề xuất:** bỏ `installed` khỏi `timeoutPayload` (chỉ trả `["state": "unreachable"]`), và ở `content.js` chỉ nhận câu trả lời khi `res.state !== 'unreachable'`.

---

### 3. `IntentFile.filename` không được làm sạch → ghi file ra ngoài thư mục tạm — MEDIUM, confirmed

**Vị trí:** `Sources/Features/Shortcuts/VibeduckIntents.swift:50-58`

```swift
let dir = FileManager.default.temporaryDirectory
    .appendingPathComponent("vibeduck-shortcut-\(UUID().uuidString)", isDirectory: true)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let dest = dir.appendingPathComponent(file.filename.isEmpty ? "extension.zip" : file.filename)
try file.data.write(to: dest)
```

`file.filename` đến từ input của Shortcuts và không được kiểm tra. Đã xác nhận bằng snippet Swift:

```
"../../evil.zip" -> /tmp/vibeduck-shortcut-ABC/../../evil.zip
```

`appendingPathComponent` **không** chuẩn hoá `..`; filesystem giải quyết khi ghi, nên `dest` trỏ ra ngoài thư mục tạm. App **không** sandbox (`Vibeduck.entitlements`: `com.apple.security.app-sandbox` = `false`), nên `file.data.write` ghi được vào bất kỳ đâu user ghi được — ví dụ `~/Library/LaunchAgents/`.

**Kịch bản:** một Shortcut được chia sẻ (import từ ngoài) dựng một `IntentFile` với `filename` độc hại rồi gọi action "Convert Chrome Extension". Nội dung file do kẻ tấn công chọn, đường dẫn do họ chọn.

Repo đã có đúng công cụ cho việc này: `SafeName.fileName` (`Sources/Core/SafeName.swift:17`), được dùng ở `InputValidation.swift:43` cho tham số `name` của `vibeduck://`. Chỗ này bỏ sót.

**Đề xuất:** `SafeName.fileName(file.filename)`.

---

### 4. Release beta bị chặn bởi yêu cầu legacy Gist mà nó không dùng — LOW, confirmed

**Vị trí:** `scripts/release.sh:199-210` (gọi ở `:270`), so với `:711-713`

`check_github_access` chạy vô điều kiện trong `preflight` và bắt buộc:

```bash
gh api "gists/$LEGACY_GIST_ID" --jq .id >/dev/null 2>&1 \
  || die "could not read the legacy Gist ..."
grep -qx gist <<<"$scopes" || die "the active gh token lacks the gist scope ..."
```

Nhưng với `--beta`, `publish_feeds` bỏ qua Gist hoàn toàn (`:711-713`: "legacy Gist appcast left alone (beta)").

**Kịch bản:** maintainer có token thiếu scope `gist` (hoặc mất quyền đọc Gist) không thể cắt **bất kỳ** bản beta nào, dù bản beta không bao giờ ghi vào Gist. Họ phải `gh auth refresh -s gist` chỉ để chạy một đường code không dùng tới.

**Đề xuất:** chỉ kiểm tra Gist khi `BETA = 0`.

---

### 5. Bản dịch tiếng Việt còn key của tên cũ "Vibeduck" → các chuỗi đó hiện tiếng Anh — LOW, confirmed

**Vị trí:** `Resources/Localization/vi.lproj/Localizable.strings:139`, `:300-302`

`Localizable.strings` dùng chính chuỗi tiếng Anh làm key. Sau khi đổi tên sản phẩm, code đã đổi sang "Agent Duck" nhưng key trong bản vi thì không, nên tra cứu trượt và người dùng Việt thấy tiếng Anh:

| Code | Key thực tế trong code | Key còn trong vi.lproj |
|---|---|---|
| `Sources/Features/Shortcuts/VibeduckIntents.swift:9` | `Agent Duck isn't ready yet. Open it once, then run the shortcut again.` | `Vibeduck isn't ready yet. …` (`:301`) |
| `Sources/Features/Shortcuts/VibeduckIntents.swift:25` | `Agent Duck is busy converting something else.` | `Vibeduck is busy converting something else.` (`:300`) |
| `Sources/Features/StoreButton/SafariExtensionReinstaller.swift:34` | `Agent Duck.app doesn't contain a Safari extension.` | `Vibeduck.app doesn't contain a Safari extension.` (`:302`) |
| `Sources/Features/StoreButton/SafariExtensionReinstaller.swift:53` | `Launch Services couldn't re-read Agent Duck.app: %@` | `Launch Services couldn't re-read Vibeduck.app: %@` (`:139`) |
| `Sources/Features/Language/AppLanguage.swift:96` | `Couldn't relaunch Agent Duck. Quit it and open it again to switch languages.` | *(không có)* |

Quét toàn bộ `Sources/` cho `String(localized:)` không nội suy: **16 chuỗi / 9 file** không có key trong `vi.lproj`. Trong phạm vi review này là 4 chuỗi ở trên; phần còn lại thuộc reviewer khác (`App.swift:326`, `CLIRunner.swift:370`, `ConverterViewModel+Xcode.swift:15,21`, `Core/SafeUnzip.swift:30-40`, `ExtensionUpdater.swift:453`, `Features/Migration/MigrationArchive.swift:65`).

Bốn key "Vibeduck …" ở trên giờ là **dead entry** — không còn call site nào.

**Đã kiểm tra và đạt:** `en.lproj` và `vi.lproj` có **cùng tập key** cho `Copy.strings`, `CopyAgent.strings`, `InfoPlist.strings` (diff rỗng). `python3 -I scripts/gen-copy.py --check` trả về `ok copy tables match the JSON (460 keys)`. `Extension/Resources/_locales/{en,vi}/messages.json` có cùng 26 key.

---

### 6. Mỗi lần reload danh sách import xoá sạch lựa chọn của người dùng — LOW, confirmed

**Vị trí:** `Sources/Features/ChromeImport/ChromeImportView.swift:86-89`, `:285-306`

```swift
.onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
    guard !blocked.isEmpty else { return }
    Task { await load() }
}
```

`load()` (`:285`) luôn gán lại `selected` (`:296`) theo bộ mặc định.

**Kịch bản:** sheet hiện thông báo "macOS đang chặn Chrome" (`blocked` khác rỗng). Người dùng tick 3 extension, bấm "Open System Settings", bật Full Disk Access, quay lại app. `didBecomeActive` bắn → `load()` chạy → 3 dấu tick biến mất, không có thông báo. Người dùng phải tick lại.

**Đề xuất:** chỉ gán `selected` khi nó còn rỗng, hoặc giữ lại các id đã có trong `found`.

---

### 7. `make-dmg.sh` nén image khi vẫn còn mount — LOW, plausible

**Vị trí:** `dmg/make-dmg.sh:118-125`

```bash
for i in 1 2 3 4 5 6 7 8 9 10; do
  hdiutil detach "$DEV" >/dev/null 2>&1 && { DEV=""; break; }
  [ "$i" -gt 3 ] && hdiutil detach "$DEV" -force >/dev/null 2>&1 && { DEV=""; break; }
  sleep 1
done

echo "==> Compressing DMG..."
hdiutil convert "$RW" -format UDZO ...
```

Sau 10 lần thất bại, `DEV` vẫn khác rỗng nhưng script vẫn đi tiếp sang `hdiutil convert` mà không kiểm tra. (Đã kiểm chứng `set -e` **không** thoát sớm trong vòng lặp này — AND-list thất bại ở vị trí không phải lệnh cuối được miễn trừ — nên vòng lặp chạy đủ 10 lần đúng như thiết kế.)

Thường `hdiutil convert` sẽ fail vì "Resource busy" và `set -e` dừng script, nên hậu quả thường là một release thất bại to. Nhưng nếu convert thành công trên image đang mount, DMG sinh ra có thể không nhất quán, và `release.sh:502` sẽ `cp` nó đi tiếp.

**Đề xuất:** `[ -z "$DEV" ] || die "could not detach $DEV"` trước bước convert.

---

### 8. `ChromeImport.hasBrowsers` là `static let` — chỉ đánh giá một lần — LOW, confirmed

**Vị trí:** `Sources/Features/ChromeImport/ChromeImportView.swift:13`

```swift
static let hasBrowsers = !BrowserProfiles.installed().isEmpty
```

Được đọc ở `UserModeView.swift:205`, `SetupFlow.swift:93,97`, `StatusItemController.swift:112`. Cài một trình duyệt Chromium sau khi app đã chạy thì mục menu, bước setup và nút trên card chính vẫn ẩn cho tới lần khởi động sau. Comment ngay trên nói mục đích là "never sets off the privacy prompt just by drawing a button" — mục tiêu đó vẫn giữ được nếu đổi thành computed property, vì `installed()` chỉ kiểm tra tồn tại thư mục.

---

### 9. Hai lần phát cùng một cue chưa cache sẽ load và phát hai lần — LOW, confirmed

**Vị trí:** `Sources/Features/Sound/SoundCue.swift:23-40`

Khi cache miss, `play` khởi động một `Task.detached` load `NSSound`; hai lần gọi sát nhau (ví dụ `stamp` ngay sau `reveal` khi người dùng bấm nhanh) tạo hai task, cả hai đều `restart(loaded)` sau khi xong. Kết quả là hai bản phát chồng lên nhau thay vì restart một bản.

**Đề xuất:** đánh dấu "đang load" theo cue và bỏ qua lần gọi thứ hai, hoặc dùng một `Task` được lưu lại.

---

### 10. Bullet không có dòng message sẽ nuốt dòng kế tiếp — LOW, plausible

**Vị trí:** `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:105-124`

```swift
if let category = pending {
    blocking.append(BlockingError(category: category, message: trimmed))
    pending = nil
    continue
}
```

`pending` được tiêu thụ bởi **bất kỳ** dòng nào tiếp theo. Nếu CLI in một bullet không kèm dòng message thụt lề (ví dụ bullet cuối ngay trước dòng `✗ N blocking error(s). Refusing to convert.`), thì dòng refusal trở thành `message`, và vì `continue` bỏ qua nhánh `if !line.hasPrefix(" ")`, `inErrors` không được reset.

Định dạng hiện tại (theo `Tests/CompatibilityRefusalTests.swift:14-22`) luôn có dòng message, nên đây là lỗi tiềm ẩn chứ không phải lỗi đang xảy ra. Test hiện có không phủ trường hợp bullet thiếu message.

---

### 11. `--resume` không kiểm tra lại DMG trên repo public — LOW, confirmed

**Vị trí:** `scripts/release.sh:747-756`

`publish_resume` bỏ qua `publish_dmg` (và do đó bỏ qua `verify_dmg_download`) rồi `publish_feeds` đẩy appcast trỏ tới `$DMG_URL`. Nếu release hoặc asset trên `SmithWinter/Vibeduck-releases` đã bị xoá giữa hai lần chạy, feed sẽ trỏ vào 404 và mọi client Sparkle nhận một update không tải được. Comment ở `:744-746` nói "the DMG and the verified download are all from the earlier run" — đúng cho lần chạy đó, không đúng cho trạng thái hiện tại của repo public.

**Đề xuất:** thêm một `verify_retry verify_dmg_download` (hoặc tối thiểu `gh release view`) vào đầu `publish_resume`.

---

### 12. Dọn registration cũ xoá theo path, không theo identifier — LOW, plausible

**Vị trí:** `Sources/Features/StoreButton/SafariExtensionReinstaller.swift:56-62`

```swift
let legacy = run(pluginkit, ["-mAvvv", "-i", legacyIdentifier])
for path in registeredPaths(in: legacy.output) {
    _ = run(pluginkit, ["-r", path])
}
```

`pluginkit -r <path>` xoá registration **theo path**, không theo identifier. Nếu một registration cũ trỏ đúng vào path của appex hiện tại (ví dụ người dùng đã đổi tên app tại chỗ, hoặc một bản Dev và bản release dùng chung đường dẫn), lệnh này gỡ luôn registration vừa được `-a` thêm ở `:41`, khiến bước reinstall tự phá kết quả của chính nó. Không có kiểm tra nào sau đó xác nhận appex hiện tại vẫn còn đăng ký.

---

## Dead code đáng xoá

- `Resources/Localization/vi.lproj/Localizable.strings:139`, `:300`, `:301`, `:302` — bốn key "Vibeduck …" không còn call site (xem finding #5).
- `Resources/Localization/vi.lproj/Localizable.strings:3` — `"" = "";`, một entry key rỗng, không có tác dụng.
- `Sources/Features/StoreButton/SafariExtensionReinstaller.swift:14` — `legacyIdentifier` chỉ dùng cho bước dọn dẹp ở `:58`; nếu bỏ bước đó (theo finding #12) thì hằng này cũng đi.

## Đã kiểm tra và không có vấn đề

- **`sparkle-private-key.txt`:** **không** bị track (`git ls-files` không có entry nào khớp `sparkle|private|key|.pem|.p12|secret`), và bị ignore bởi `.gitignore:23`. Mode là `600`, và `release.sh:273-277` từ chối chạy nếu mode không phải `600`/`400`. Key đi vào `sign_update` qua stdin (`:513`), không qua argv, không bị in ra. Không đọc nội dung file.
- **`vibeduck://` input validation:** `Sources/Core/InputValidation.swift:14-18` ép id đúng 32 ký tự `a`–`p`; `:43` làm sạch `name` bằng `SafeName.fileName`; `:41-48` chỉ chấp nhận host `install`/`remove`. `App.swift:260-296` từ chối request khi đang có flow khác chạy, và luôn hỏi người dùng ở `remove` (`:295`). Token headless là 128 bit ngẫu nhiên mỗi lần chạy (`:73-75`), và mô hình đe doạ của nó được ghi rõ ở `Sources/InstallProgressBridge.swift:34-44` (chống web page, không chống tiến trình local) — hợp lý.
- **Message passing từ web extension:** `SafariWebExtensionHandler.swift:30-33` chỉ trả về đúng bộ key `progressKeys`; `:86` chỉ nhận reply có `forId` khớp, nên bus broadcast không lẫn dữ liệu giữa các truy vấn. `content.js` chỉ dùng `textContent` khi render dữ liệu từ app (`:532-534`), không có `innerHTML` với dữ liệu ngoài.
- **Shell injection trong scripts:** mọi biến đều được quote; `VERSION` bị ràng buộc bởi regex `^[0-9]+\.[0-9]+\.[0-9]+(-beta)?$` (`release.sh:112-113`) trước khi đi vào `sed`/`awk`/`gh`; `pin-engine.sh:17-20` ràng buộc semver trước khi `sed`; `gen-copy.py` và `gen-sounds.py` không dựng shell string nào từ input.
- **`project.yml` / `Info.plist` / entitlements:** `SUPublicEDKey` khớp giữa hai file; `CFBundleURLSchemes` khớp; `MARKETING_VERSION` = `2.0.10-beta` và `CURRENT_PROJECT_VERSION` = `2.0.10` khớp với `SPARKLE_VERSION` mà `release.sh:120` tính ra; `app-sandbox: false` cho app và `true` cho appex là có chủ đích và có comment giải thích; script stamp `manifest.json` (`project.yml:212-220`) chỉ khớp key `"version"` thật, không khớp `"manifest_version"`, và có `grep -q` xác nhận sau khi stamp.
- **`gen-copy.py`:** `--check` sạch; script bắt được key trùng giữa các file copy, thiếu ngôn ngữ, và placeholder lệch giữa en/vi hoặc giữa standard/agent.
- **`CompatibilityCheck`:** logic parse khớp với `Tests/CompatibilityRefusalTests.swift` (message nằm ở dòng thụt lề kế tiếp bullet), và các trường hợp auto-fixed / content-blocker / run cũ đều có test.

## Câu hỏi chưa giải quyết

1. **`manifest.json` `version` = `"2.0.10-beta"`** (`project.yml:212-220` stamp `$MARKETING_VERSION`). Chrome's manifest spec yêu cầu `version` là 1–4 số cách nhau bằng dấu chấm, không có hậu tố (hậu tố chỉ hợp lệ ở `version_name`). Nếu Safari áp cùng quy tắc, extension sẽ không load được ở mọi bản beta. Tôi **không** kết luận được vì không chạy được Safari ở đây, và các bản beta trước đã ship theo cách này nên nhiều khả năng Safari chấp nhận. Cần một người xác nhận bằng cách mở Safari → Settings → Extensions trên một máy cài 2.0.10-beta và đọc `manifest.json` trong bundle. Nếu Safari chấp nhận, nên ghi lý do vào comment cạnh script stamp để lần sau không ai "sửa" nó thành số thuần.

2. **`ENABLE_HARDENED_RUNTIME: false`** (`project.yml:127`, `:199`). Có comment giải thích cho sandbox nhưng không cho hardened runtime. Đây là lựa chọn có chủ đích hay hệ quả của việc phải exec `node`/`xcodebuild`? Nếu là chủ đích, nên ghi lý do; nếu không, đây là một bề mặt tấn công bị bỏ ngỏ trên một app không sandbox.

3. **`SafariExtensionReinstaller` chạy `pluginkit -e use -i StoreButton.identifier`** (`:49`) — lệnh này ghi trạng thái "enabled" cho extension. Trên macOS 13+, Safari tự quản lý trạng thái này và có thể ghi đè. Không rõ lệnh này còn tác dụng thực tế nào không, hay chỉ là di sản. Không đủ căn cứ để báo là bug.

4. **`ChromeImportView` `.onTapGesture` trên cả row** (`:199`) cộng với `Toggle` bên trong (`:206-208`). Về lý thuyết click vào checkbox có thể bị đếm hai lần (Toggle xử lý, rồi tap gesture của row toggle ngược lại). SwiftUI thường để control con nuốt sự kiện, nên tôi không kết luận được nếu không chạy thử. Cần một lần click tay trên bản build thật.
