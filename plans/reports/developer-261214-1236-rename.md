# Rename the bundle ids to agentduck

Nhánh `main`, base `c429c48f` + 14 commit của wave 13, cộng 7 commit local của
lần này. Chưa push. Không chạy batch-test (Tester chạy cho cả wave).

## Commit

| # | Commit | Nội dung |
|---|---|---|
| 1 | `c12abe0a` `feat(packaging)` | stamp `com.agentduck.` ở `ConversionRequest` + engine `Packaging.resolveBundleID`, HostTemplate project nguồn + `HostTemplate.xcodeproj` generate lại, engine tests + fixture contract |
| 2 | `2bde0d8c` `feat(recovery)` | `ExtensionRecovery` nhận ba tiền tố, `bundleIDs(forAppName:)` một id mỗi tiền tố |
| 3 | `b57f1bfc` `chore(project)` | bundle id app/appex/widget/tests + `CFBundleURLName` + sed stamp host id + `background.js` + `SafariWebExtensionHandler` + `scripts/test.sh`/`release.sh` + `AGENTS.md`, `xcodegen generate` |
| 4 | `57ce3b42` `refactor(app)` | id dự phòng trong source, nhãn queue/thread, probe certprobe, `releaseBundleID`, `scripts/re-sign.sh`, test fixtures |
| 5 | `d90cddca` `feat(migration)` | `LegacyMigration` mang defaults từ domain cũ sang domain hiện tại, `Tests/LegacyMigrationTests.swift` (7 test), `xcodegen generate` để test mới vào project |
| 6 | `e2f57d76` `docs` | features/specs/runbook/user-guide + re-pin line anchors |
| 7 | `8038193d` `docs(changelog)` | section `## Unreleased` cho cả bốn bản changelog |

## A–F: từng khu vực

| Khu vực | Thay đổi | Commit | Kiểm chứng |
|---|---|---|---|
| A1 stamp app | `ConversionRequest.bundleIDPrefix = "com.agentduck."`, doc comment nói rõ hai tiền tố cũ; `Packaging.resolveBundleID` mặc định `com.agentduck.<slug>` | 1 | `PackagingTests.testDerivedBundleIDIsAValidSegment` đỏ trước (2 failure), xanh sau |
| A2 HostTemplate | `HostTemplate/project.yml` (`bundleIdPrefix`, hai `PRODUCT_BUNDLE_IDENTIFIER`) + `xcodegen generate` trong `HostTemplate/`; pbxproj sửa **qua** project.yml | 1 | `git diff` chỉ 4 dòng id trong pbxproj, Info.plist của template không đổi |
| A3 cơ chế stamp | Engine ghi `CFBundleIdentifier` đích vào bản copy (`HostTemplate.swift:272,286`), id của template không lọt ra sản phẩm — nên đổi id template chỉ để nhất quán | — | đọc code |
| A4 recovery | `convertedBundleIDPrefixes = [agentduck., vibeduck., viaduct.]`, `bundleIDs(forAppName:)` ba id, comment :10 | 2 | `ExtensionRecoveryTests` đỏ trước (2 failure), xanh sau |
| B5–B6 project.yml | sáu `PRODUCT_BUNDLE_IDENTIFIER` + `CFBundleURLName`, sed stamp `com\.smithwinter\.agentduck\.Extension`, comment "bundle id giữ vibeduck" viết lại | 3 | build phase "Stamp native host id" chạy trong gate; `background.js` trong sản phẩm build mang `com.smithwinter.agentduck.testhost` (gate truyền testhost), tức sed khớp |
| B7 lại toàn repo `smithwinter.vibeduck` | `scripts/test.sh:52,56`, `scripts/release.sh:388,391`, `AGENTS.md:140`, `background.js` (3), `SafariWebExtensionHandler:21`, `Info.plist` (generate), source fallback (`InstallProgressBridge`, `StoreButton` ×2), `HistoryStore` suite test-host, `ProcessSupervisor` 3 nhãn, `WidgetSnapshot` comment, `CertificateCreator` (probe project), `LegacyMigration.releaseBundleID` | 3, 4 | grep mục F.15 |
| C8 migration | `LegacyMigration.migrateRenamedDomain()` chạy **trước** `migrateDefaults()`, đọc `persistentDomain(forName: "com.smithwinter.vibeduck")`; cờ riêng `migratedFromPreviousBundleID`; helper `carry(_:flag:into:adapt:)` dùng cho cả hai tầng; `isSystemStateKey`; copy mọi key app sở hữu, **kể cả** `SUFeedURL` và mọi `SU*` | 5 | `Tests/LegacyMigrationTests.swift` 7 test xanh; full gate xanh |
| C9 AppPaths | **Không** có đường dẫn nào dựng từ bundle id: `folderName(forBundleID:)` chỉ đọc hậu tố `.dev` rồi trả tên thư mục literal `"Vibeduck"` / `"Vibeduck Dev"`. Giữ nguyên tên thư mục (đổi sẽ mồ côi archive của mọi bản cài, và item 20 cấm đụng `~/.vibeduck`/`~/.viaduct`) | — | `Tests/AppPathsTests` xanh |
| D10 changelog | `## Unreleased` trên `## 3.0.16`, mục `### Changed` / `### Thay đổi`, ba ý mỗi bản: id app mới, dấu mới cho conversion, định danh cũ của extension đã chuyển giữ nguyên, settings mang sang một lần | 7 | `ChangelogBundleTests` vẫn thấy `## 3.0.16` (gate xanh) |
| E11–E14 test | engine `PackagingTests`; app `ConversionArgumentsTests`, `ExtensionRecoveryTests` (3 tiền tố + `bundleIDs`), `LegacyMigrationTests` (mới), `AppPathsTests`, `WidgetSnapshotTests`, `ProcessSupervisorTests`, `ExtensionResignerTests`, `ArchiveSlotMigrationTests`, `EngineEventTests`; test host rule theo id mới | 1, 2, 4, 5 | xem TESTS |
| F16 anchors | `python3 -I scripts/check-docs-anchors` rc=0, 638 anchors, 2 warning cũ (`EnginePin.swift` đã xoá, nằm ở adr/spec — warning-only) | 6 | rc=0 |
| F17 engine | `swift test --package-path Engine` | 1 | 375 test, 3 skip, 0 failure |
| F18 full gate | `bash scripts/test.sh` | tất cả | xem TESTS |

## F.15: các hit còn lại và lý do

`com.smithwinter.vibeduck` (5 hit, ngoài `plans/`):

| Vị trí | Lý do |
|---|---|
| `Sources/Features/Migration/LegacyMigration.swift:18` | `previousBundleID` — domain nguồn của tầng migration mới |
| `Tests/LegacyMigrationTests.swift:111` | pin đúng domain nguồn đó |
| `docs/features/migration.md:17` | tài liệu nói rõ domain cũ được đọc |
| `CHANGELOG.agent.md:220`, `CHANGELOG.agent.vi.md:220` | entry lịch sử (3.0.14) kể lại `scripts/test.sh` truyền testhost id **lúc đó**; sửa sẽ thành nói sai về quá khứ |

`com.vibeduck` (còn lại đều có lý do):

| Vị trí | Lý do |
|---|---|
| `Sources/Features/Shared/ExtensionRecovery.swift:10,175,184` | tiền tố cũ phải nhận để app đã chuyển trước đó không mất nhận diện |
| `Sources/Core/ConversionRequest.swift:32` | doc comment nói hai tiền tố cũ là legacy |
| `Tests/ExtensionRecoveryTests.swift:165,184` | pin ba tiền tố |
| `scripts/re-sign.sh:80,88` | cửa chặn native: `com.agentduck.*` **cộng** hai tiền tố cũ |
| `docs/features/{shared,resign,health}.md`, `docs/user-guide/suc-khoe-ky-lai-go-cai.md` | liệt kê ba tiền tố |
| `CHANGELOG*.md` (4 dòng, mục 3.0.x) | lịch sử: lần đặt tên `com.vibeduck.<extension>` |
| `appcast-beta.xml:1184,1202` | feed đã phát hành, giữ nguyên nội dung lịch sử |

Ngoài phạm vi grep nhưng cùng chủ đề, giữ nguyên theo item 20: tên binary
`vibeduck-engine`, marker log `$ vibeduck-engine`, `com.magicelk235.viaduct`,
`com.viaduct.`, `~/.vibeduck`, `~/.viaduct`, URL scheme `vibeduck://`, tên module
Swift `Vibeduck`, tên thư mục Application Support.

## TESTS

- Engine: `Executed 375 tests, with 3 tests skipped and 0 failures` (10.9s).
- App gate: `Executed 1178 tests, with 0 failures` (`** TEST SUCCEEDED **`), rồi
  `ok: appcast writer`, `ok: a dry run publishes nothing`,
  `ok: re-sign sweep continues past refusals and exits non-zero`,
  `ok copy tables match the JSON (597 keys)`,
  `ok: every String(localized:) literal has a vi entry`,
  `ok: every copy() literal has an entry in the copy JSON`,
  `ok docs anchors hold (638 anchors in 50 docs, 2 warning(s))`,
  `ok: batch test picker + stats + reports + store id parser`, `all green`
  (exit 0). Chạy một lần, không flake LaunchServices.
- Gate chạy khi `/Applications/Agent Duck.app` (id **cũ**) vẫn cài: `scripts/test.sh`
  tự tìm app, thấy nó, và truyền `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost`
  (đã đổi ở B7) — đúng nhánh.
- Test viết trước: engine (`PackagingTests`) và recovery (`ExtensionRecoveryTests`)
  đều đỏ trước khi sửa, xanh sau — xem log ở trên. `LegacyMigrationTests` viết
  trước phần implement, nhưng trạng thái "đỏ" là compile fail chứ tôi không chạy
  được một lần đỏ thật; ghi nhận để khỏi nói quá.

## Chỗ phải phán đoán

1. **Lọc key khi mang defaults**: tầng mới copy mọi key **app sở hữu**, kể cả
   `SUFeedURL` và mọi `SU*`; vẫn bỏ `Apple*`/`NS*` vì đó là system state, cùng
   quy tắc tầng Viaduct đã dùng. Tầng Viaduct giữ nguyên việc bỏ thêm
   `SULastCheckTime`/`SUFeedURL` để Sparkle kiểm lại sớm.
2. **Thứ tự hai tầng**: rename chạy trước Viaduct, nên khi cả hai domain có cùng
   key thì giá trị mới hơn thắng và tầng Viaduct chỉ lấp chỗ trống. Hệ quả:
   domain cũ đã có `migratedFromViaduct = true` thì nó được copy sang domain mới
   và tầng Viaduct thành no-op trên máy đó (đúng ý, và rẻ).
3. **`re-sign.sh` không chỉ là docs**: `case` chặn native phải thêm
   `com.agentduck.*`, nếu không app do bản mới chuyển sẽ bị từ chối ký lại. Đã
   sửa; không thêm test dương tính (script sẽ thật sự `codesign`, ngoài phạm vi).
4. **Re-pin anchor nhiều hơn +1 dòng**: các anchor vào `ConversionRequest.swift`
   trong `docs/specs/engine-contract.md` đã lệch sẵn ~20 dòng từ trước; tôi pin
   chúng vào đúng symbol hiện tại (`stripANSI` `:136-156`, `installedPath`
   `:158-168`, `arguments(cliVersion:)` `:93-109`, `nativeArguments` `:75-82`)
   thay vì cộng 1 dòng vào một con số vốn đã sai. Tương tự `project.yml:149-176`
   → `:155-187` cho script `Build Engine`.
5. **`Logs`**: `LegacyMigration` giờ in `copied 0 preference keys` mỗi lần launch
   (trước đây chỉ in khi chạy). Giữ cho đơn giản; muốn im thì thêm một guard.
6. **`CFBundleURLName`** đổi theo id; scheme `vibeduck://` giữ nguyên (không phải
   bundle id, đổi sẽ phá link người dùng đã có).

## OBJECTIONS

1. **Safari nhận appex theo bundle id.** Appex đổi id nghĩa là Safari coi đây là
   extension khác: người dùng có thể phải bật lại trong Safari Settings, và dữ
   liệu content-script gắn container của appex có thể mất. Tôi **không** kiểm
   chứng được trong môi trường này và **không** viết vào changelog (luật: không
   nêu điều chưa xảy ra). Đề nghị PM/Tester xác nhận trước khi publish, và cân
   nhắc một dòng cảnh báo trong release notes.
2. **Đường lùi một chiều.** Sau lần chạy đầu, giá trị người dùng đổi nằm ở domain
   mới; quay lại bản cũ sẽ đọc domain cũ (đứng yên từ lúc migrate). Là hệ quả
   của thiết kế "một chiều" đã chốt, không phải lỗi.
3. **`/Applications/Agent Duck.app` trên máy này vẫn id cũ**, nên defaults thật
   của máy dev vẫn ở domain cũ cho tới khi cài bản mới — gate không đụng vào
   (testhost domain riêng).
4. **Hai nguồn của cùng một tiền tố**: `ConversionRequest.bundleIDPrefix` và
   default của engine. App luôn gửi `--bundle-id` nên default của engine chỉ là
   fallback; để nguyên như trước, không gộp (ngoài scope).
5. **Sự cố nhỏ trong lúc làm**: một vòng `sed` của tôi lỡ quét cả `Engine/.build`
   (binary), sinh file tạm `.!28085!EngineCLITests` trong test bundle và làm
   `swift test` fail codesign. Đã xoá file tạm, không file nguồn nào bị sửa
   (kiểm bằng `git status`), engine test xanh lại.
6. **`Resources/engine/host-template` (untracked, build artifact)** vẫn mang id cũ
   trong Info.plist cho tới lần build app kế tiếp; script phase dựng lại thư mục
   này nên không phải việc phải commit.

## Câu hỏi còn mở

- Có cần thêm một dòng trong changelog về việc Safari có thể phải bật lại
  extension sau khi đổi id không? (xem OBJECTIONS 1 — cần Tester xác nhận hành vi
  thật trước khi viết.)
- `## Unreleased` có cần một bước "đổi thành `## x.y.z` lúc release" trong runbook
  release không? Hiện `scripts/release.sh` không đụng heading changelog.

Status: DONE_WITH_CONCERNS
Summary: Stamp, app id, recovery, migration, docs, changelog và test đều đã đổi sang agentduck; engine 375 test và full gate 1178 test xanh, chỉ còn một concern về việc Safari nhận appex theo id mà tôi chưa kiểm chứng được.
Concerns/Blockers: Safari có thể coi appex là extension mới (phải bật lại, có thể mất storage content-script) — chưa verify, chưa ghi vào changelog; cần Tester/PM quyết trước khi publish.
