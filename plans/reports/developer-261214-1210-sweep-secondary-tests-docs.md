# Wave 13 — sweep: Features phụ + Design + Widget + Tests hygiene + docs anchors

- Vai trò: Developer (REVIEW-ONLY), wave 13 "rà soát toàn bộ codebase".
- Khu vực: `Sources/Features/` (AgentMode, KeepSettings, BatchConvert, Setup, ChromeImport, Migration, Resign, Intro, About, Advanced, Animation, SafariAlternatives, Shortcuts, Sound, StoreButton, Language, CompatibilityCheck), `Sources/Design/`, `Widget/`; mảng A `Tests/` (104 file, hygiene theo pattern); mảng B `docs/` (50 file).
- Base: `main` @ c429c48f, tree sạch. Không sửa code, không commit, không đụng `.build` chung.

## FINDINGS

| id | mức | file:line | bằng chứng luồng gọi | hành vi sai | cách sửa đề xuất | test pin nên thêm |
|---|---|---|---|---|---|---|
| S1 | P2 | `docs/features/main.md:87`, `:98`, `:111`, `:151`, `:175`; `docs/features/batch-convert.md:14`, `:61`, `:79`, `:119`; `docs/features/health.md:103`, `:153`; `docs/features/advanced.md:60`; `docs/features/agent-mode.md:57`; `docs/features/animation.md:67`; `docs/features/extension-detail.md:58`, `:64` | 21 anchor trỏ `Sources/UserModeView.swift` lệch 2–112 dòng so với hiện tại (bảng dưới). `python3 -I scripts/check-docs-anchors` trả rc=0 vì checker chỉ kiểm **dòng có tồn tại**, không kiểm dòng đó còn đúng thứ văn bản mô tả (đúng như header script ghi). | Người đọc docs để sửa code bị dẫn sang chỗ khác: `advanced.md:60` nói về menu debug-log nhưng `UserModeView.swift:1604` là `Group {`; `health.md:103/153` chỉ vào `}` thay vì chỗ điền tiêu đề report; 5 dòng ở `batch-convert.md:61` lệch cả một mùa refactor (198→219, 727→827, 778→881). `main.md:175` chỉ vào `summaryChips` thay vì `firstRunChecklist`. Mọi anchor này đều "pass" gate docs nên lỗi tồn tại qua nhiều wave. | Re-pin đúng dòng ở bảng dưới; ưu tiên trỏ vào **khai báo** (`private func …`, `private var …`) thay vì dòng thân hàm, để lần refactor nhỏ sau không lệch tiếp. | Không có test pin khả thi mà không đổi định dạng anchor của checker — xem OBJECTIONS. |
| S2 | P3 | `Sources/Features/Setup/SetupFlow.swift:135-147` + `Sources/Features/Intro/IntroView.swift:467-479` | Fresh install: `RootView.onAppear` gọi `SetupFlow.startIfFreshInstall` (`Sources/App.swift:696`) → người dùng bấm "Import from Chrome" trên màn welcome của setup → `finish(openImport: true)` hẹn `ChromeImport.shared.isPresented = true` lúc **+0,3 s** (`SetupFlow.swift:145`) và `IntroWindow.showIfDue()` lúc **+0,6 s** (`:141-143`). `showIfDue` chỉ kiểm `SetupFlow.isComplete && !isActive` (`IntroView.swift:470-473`), không biết sheet import đang mở. `IntroDecision.decide` trả `.welcome` cho lineage `.fresh` khi `welcomeSeen` rỗng (`IntroDecision.swift:59-61`), rồi `IntroWindow.showWindow` gọi `ActivationPolicy.present(window)` (`IntroView.swift:505`) → `makeKeyAndOrderFront` + `NSApp.activate` (`ActivationPolicy.swift:120-126`). | Sheet import người dùng vừa yêu cầu hiện ra ở 0,3 s rồi bị cửa sổ briefing (window riêng) che lên ở 0,6 s. Người dùng phải đóng briefing mới thấy lại danh sách extension để import — đúng luồng first-run lại bị một cửa sổ không được gọi chen ngang. Không mất dữ liệu, chỉ sai thứ tự/che khuất, nên xếp P3 chứ không P2. Lưu ý: tôi chứng minh bằng đường code, chưa reproduce bằng mắt trên app thật. | Trong `finish(openImport:)`: khi `openImport == true` thì hoãn `IntroWindow.showIfDue()` tới khi `ChromeImport.shared.isPresented` về false (ví dụ quan sát qua `onDismiss`/callback của sheet), hoặc truyền cờ suppress vào `showIfDue`. Giữ nguyên hành vi hiện tại cho nhánh không import. | Test trên `SetupFlow.finish(openImport:)`: với `openImport = true`, `IntroRecords.claimDuePresentation` không được gọi (hoặc được gọi với `setupReady`/cờ chặn) trước khi sheet import đóng; pin rằng thứ tự lập lịch là import → (đóng) → intro. |
| S3 | P3 | `Tests/ConfettiBurstTests.swift:11` | `XCTAssertEqual(ConfettiBurst.hash(i, salt: salt), ConfettiBurst.hash(i, salt: salt))` — hai vế là cùng một lời gọi hàm thuần với cùng tham số. | Test không chứng minh gì: nó chỉ đúng vì hàm thuần, và sẽ vẫn xanh dù công thức hash đổi hoàn toàn (kể cả khi giá trị không còn ổn định giữa các lần chạy app). Comment của file hứa "burst must be identical on every replay", điều mà test này không kiểm được — tính bất biến thật cần giá trị kỳ vọng cố định. | Pin vài giá trị literal (ví dụ `hash(0, salt: 1) == <số>` cho 5–10 cặp) để một thay đổi công thức làm đỏ test, buộc người sửa phải chủ động cập nhật. | Chính test đó, thay assert tự so sánh bằng assert với hằng số. |
| S4 | P3 | `Tests/ExtensionHealthMonitorTests.swift:269` | `monitor.scan()` → `try await Task.sleep(nanoseconds: 300_000_000) // let the whole cycle run` → `XCTAssertEqual(monitor.issues[rec.id], .notRegistered)` và `XCTAssertEqual(posted.value, 1)` (`:270-271`). Vòng confirm chạy async với `confirmDelay = 20_000_000` (`:261`), không có tín hiệu hoàn tất để chờ. | Đây là sleep cố định canh một khẳng định **dương**: trên máy tải nặng (CI, batch-test chạy song song) một cycle confirm mất >300 ms thì test đỏ dù code đúng — flake thật, không phải giả định. Cùng file đã có `waitUntil` (`:264`) nên pattern chờ đúng đã tồn tại. | Chờ trạng thái thay vì chờ thời gian: `let settled = await waitUntil { monitor.pendingConfirmation.isEmpty }` rồi mới assert `issues`/`posted`; hoặc đẩy qua `apply` như comment `:298-299` đã làm cho test removal. | Chính test đó, thay sleep bằng `waitUntil` trên trạng thái kết thúc cycle. |

### S1 — bảng anchor lệch (đối chiếu `Sources/UserModeView.swift` @ c429c48f)

| docs | doc nói về | anchor hiện tại | dòng đúng |
|---|---|---|---|
| `docs/features/advanced.md:60` | menu debug-log trong row | `:1604` | **1641** (gate `rec.debug == true`) / 1642 (nút) |
| `docs/features/agent-mode.md:57` | route row theo mode | `:193-195` | **221-223** (`if mode == .agent`) |
| `docs/features/animation.md:67` | `StampIn` trên row | `:1671` | **1708** |
| `docs/features/batch-convert.md:14` | `handleDrop` nhận nhiều file | `:727` | **827** |
| `docs/features/batch-convert.md:61` | `actionColumn` | `:198` | **219** |
| `docs/features/batch-convert.md:61` | `queue.showsWorkspaceGrid` | `:204` | **225** |
| `docs/features/batch-convert.md:61` | `showsQueuePanel` | `:230` | **251** |
| `docs/features/batch-convert.md:61` | `handleDrop` | `:727` | **827** |
| `docs/features/batch-convert.md:61` | `startBatch` | `:778` | **881** |
| `docs/features/batch-convert.md:79` | guard `canReselect` khi thêm file | `:728` | **828** |
| `docs/features/batch-convert.md:119` | `queue.showsWorkspaceGrid` | `:204` | **225** |
| `docs/features/extension-detail.md:58` | `UninstallConfirmSheet` | `:1086` | **1092** |
| `docs/features/extension-detail.md:64` | `history.remove(rec)` | `:1094` | **1096** |
| `docs/features/health.md:103` | thẻ lỗi điền sẵn tiêu đề report | `:492`, `:537` | **601**, **646** (`FeedbackSheetState.shared.present(title: vm.failureSummary)`) |
| `docs/features/health.md:153` | như trên | `:492`, `:537` | **601**, **646** |
| `docs/features/main.md:87` | `RecentConversions` thay vùng trống bằng checklist | `:1386` | **1026** (nhánh `if showsFirstRunChecklist`) / **1424** (view `firstRunChecklist`) |
| `docs/features/main.md:98` | `summaryChips` | `:1349` | **1387** |
| `docs/features/main.md:111` | `firstRunChecklist` | `:1350` | **1424** |
| `docs/features/main.md:151` | `isRemoved` | `:1630` | **1667** |
| `docs/features/main.md:151` | `summaryChips` | `:1350` | **1387** |
| `docs/features/main.md:175` | `firstRunChecklist` | `:1387` | **1424** |

Lệch nhẹ (±5 dòng, cùng sửa một lượt nhưng không tính vào 21 dòng trên):

- `docs/features/extension-detail.md:99` — `:1078` đúng (`.sheet` chi tiết); `:1086` thực ra là closure `remove:` bên trong sheet, lời gọi sheet là **1081**; `:1090` là closure `set:` của binding, sheet gỡ mở ở **1089**.
- `docs/features/store-button.md:19` — `:37` đúng, `:147` là `storePromptSeen = true`; sheet ở **146** (đã có `store-button.md:78` trỏ đúng 146).

Anchor đã kiểm và **đúng, không đụng**: `animation.md:14` (380), `:35` (221-223), `:64` (370), `:66` (380); `extension-detail.md:12` (969 `struct RecentConversions`); `main.md:28` (950), `:30` (893), và trong bảng `:111` các mục `onDrop :87`, `:423-435`, `:137-158`, `handleDrop :827`, `acceptSingleDrop :846`, `startBatch :881`, `handleDroppedWebURL :893`, `handlePaste :907`, `refuseDrop :950`, `RecentConversions :969`; `setup.md:145` (`UserModeView.swift:37`); `sound.md:10` (873 `SoundPlayer.play(.reveal)`), `:14` (954 `.error`, 115 `.error`); `store-button.md:21` (142-143), `:34` (81), `:78` (146); `user-guide/convert-extension.md:14`/`:179` (827), `:212` (225 và 245).

## DEFERRED / NON-ISSUES

**Quyết định đã chốt — không mở lại**: heuristic mount "folder rỗng" trong `ConversionHistory`; key `search.extensions.removal_pending` + gate `nativeExtensionsLoaded`; ghi chú flake LaunchServices ở `docs/runbook/test-gate.md`; convention commit/tag/anchor.

**Không phải finding (đã kiểm, cố ý hoặc không có tác động thật):**

- `CompatibilityCheck.refusal` tìm dấu `"$ viaduct"` (`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:67`) trong khi log thật mở đầu bằng `"$ vibeduck-engine"` (`Sources/ConverterViewModel.swift:835`). Hệ quả hiện tại: không có — engine native không in `blocking error(s)` và `run(path:)` cố ý trả `nil` (`:52-54`), comment `:44-51` đã ghi rõ là giữ chỗ cho analyzer sau này; `logLines` chỉ chứa attempt hiện tại (`ConverterViewModel+Logging.swift:25-27`) nên không có đường đọc nhầm log cũ. Fixture test (`Tests/CompatibilityRefusalTests.swift:12…75`) dùng đúng dấu `$ viaduct` nên cũng không sai lệch trong nội bộ. Ghi nhận thêm: tên CLI đối thủ còn nằm trong source ship — nằm ngoài khu vực này để PM quyết (một chuỗi, không phải identifier `__viaduct*` hay path `~/.viaduct` mà AGENTS.md cấm).
- Sleep canh khẳng định **âm** (chỉ có thể pass sai, không gây đỏ): `Tests/MenuBarIconStateTests.swift:146` (`RunLoop.main.run(until: +0.1)`), `Tests/ExtensionHealthMonitorTests.swift:429` (200 ms), `Tests/ConversionQueueFlowTests.swift:704` (200 ms). Đáng dọn cùng S4 nhưng không phải flake.
- Poll có deadline (pattern đúng, giữ nguyên): `Tests/ProcessSupervisorTests.swift:222`, `:289`, `:299`; `Tests/SafeUnzipTests.swift:121`; `Tests/BulkActionsTests.swift:127`; toàn bộ helper `waitUntil`.
- `Tests/ConfettiBurstTests.swift:26-31` (`values.count > 30`) là guard thô chống hash suy biến, có comment nói rõ — không phải tautology.
- Không có test function nào thiếu assert (parse theo brace trên 104 file); không có `try!`, `as!`, force-unwrap trong `Tests/`.
- `Widget/` localize qua `Widget/vi.lproj/Localizable.strings` và được `project.yml` include bằng `- path: Widget` — đúng pipeline đơn biến thể, không hardcode chuỗi.
- `Sources/Design/Tokens.swift` chỉ thêm 2 màu additive (`gridLine`, `tealBright`) và bộ `Theme.Motion` có nhánh Reduce Motion qua `pick`/`entranceDelay`/`rowEntrance`; không thấy token trùng ngữ nghĩa hay palette dùng sai chỗ trong 17 thư mục Features đã đọc.
- Đã đọc và không thấy bug: `Design/{AppMode,Contrast,Copy,Components,WindowVisibilityReader}.swift`, `AgentMode/{AgentModeCoordinator,TransformationOverlay}.swift`, `BatchConvert/*`, `ChromeImport/*`, `Migration/*`, `Resign/ExtensionResigner.swift` (parser khớp output thật `pluginkit -mAvvv`: `Path =` rồi `UUID =`), `Setup/{SetupFlow,CertificateCreator}.swift`, `StoreButton/*`, `SafariAlternatives/OfficialVersionNotice.swift`, `Intro/{IntroDecision,IntroRecords,IntroView,WhatsNewView}.swift`, `CompatibilityCheck/*`, `Sound/SoundCue.swift`, `Animation/*`, `Advanced/*`, `KeepSettings/{SettingsCarryOver,ExtensionSettingsTransfer,Stager,SeedScriptBuilder,BackgroundHookPatcher}.swift`, `Shortcuts/VibeduckIntents.swift`, `KeepSettings/Snappy.swift` (mọi độ dài/offset đều kiểm trước khi dùng, không có đường tràn).
- Chưa đọc hết (không kết luận gì): `AgentMode/{DuckMark,DuckScene,DuckShapes}.swift` (711 dòng vẽ), `KeepSettings/{LevelDBReader,StoreSnapshotReader,LegacySeedScrub}.swift` (chỉ rà `LevelDBReader` ở mức pattern: mọi đọc đi qua `ByteReader` có bound, manifest/log record đều kiểm CRC), `Intro/IntroTourPages.swift`, `About/*`, phần lớn `Setup/SetupView.swift`.

## OBJECTIONS

1. **Anchor là lỗi hệ thống, không phải 21 lỗi lẻ.** `scripts/check-docs-anchors` chỉ xác nhận file:line tồn tại, nên mỗi lần refactor `UserModeView.swift` (file 1700+ dòng, đã đổi liên tục nhiều wave) là mọi anchor trong docs trôi mà gate vẫn xanh. Đề nghị PM cho một lượt re-pin riêng có owner, thay vì vá lẻ trong wave sau. Nếu muốn chặn tái diễn, cách rẻ nhất là anchor trỏ vào **khai báo** (`private func handleDrop`) thay vì dòng thân hàm — tên khai báo grep được, số dòng thì không. Việc mở rộng checker để kiểm nội dung dòng là quyết định convention, tôi không tự đề xuất đổi.
2. **S2 cần Designer/PM xác nhận ý định**: nếu sản phẩm *muốn* briefing hiện ngay sau setup kể cả khi người dùng vừa bấm Import, thì S2 chỉ còn là chuyện thứ tự che khuất và nên hạ xuống DEFERRED; còn nếu briefing là "sau khi mặt chính trở lại" (đúng như comment `SetupFlow.swift:139`) thì nó phải chờ sheet import đóng.
3. **S1 nằm ở docs, không ở code** — nếu PM muốn chỉ giữ finding code trong wave này thì hạ S1 xuống DEFERRED kèm bảng anchor, nhưng đừng bỏ bảng: đó là dữ liệu duy nhất để lượt re-pin sau không phải dò lại.

## TESTS

Chạy trên `main` @ c429c48f, không build app (không cần: bốn finding đều chứng minh bằng đọc code + script sẵn có; build sẽ đụng tranh chấp với 3 delegate song song).

| lệnh | kết quả |
|---|---|
| `python3 -I scripts/check-docs-anchors` | rc=0, `ok docs anchors hold (638 anchors in 50 docs, 2 warning(s))`; 2 warning là `Sources/Core/EnginePin.swift:6: no such file` ở `docs/adr/0001-native-engine.md:42` và `docs/specs/compatibility-model.md:17` — historical, được phép |
| `python3 -I scripts/gen-copy.py --check` | rc=0, `ok copy tables match the JSON (596 keys)` |
| `bash scripts/test-localization-literals.sh` | rc=0, `108 String(localized:) literals in 151 files; 373 vi keys` + `448 copy() literals; 596 copy keys`, mọi literal đều có entry |
| đối chiếu anchor | 49 lần nhắc `UserModeView.swift` trong `docs/` được in từng dòng nguồn đối chiếu với văn bản docs; 21 dòng lệch (bảng S1), 2 dòng lệch nhẹ, phần còn lại đúng |
| rà pattern Tests | tìm `Thread.sleep`/`usleep`/`RunLoop`/`XCTAssert(true)`/`XCTFail()`/`try!`/`as!` trên `Tests/`; không có test rỗng, 1 tautology (S3), 1 sleep canh khẳng định dương (S4), 3 sleep canh khẳng định âm |

Status: DONE_WITH_CONCERNS
Summary: Docs anchor của `UserModeView.swift` lệch ở 21 chỗ trên 6 file feature trong khi gate docs vẫn rc=0, và ba lỗi nhỏ hơn: cửa sổ briefing fresh-install đè lên sheet import người dùng vừa mở, một test confetti tự so với chính nó, và một sleep 300 ms canh khẳng định dương trong `ExtensionHealthMonitorTests`.
Concerns/Blockers: S1 cần một owner cho lượt re-pin toàn bộ anchor `UserModeView` (checker không bắt được loại lệch này); S2 cần Designer/PM xác nhận briefing có được phép chen ngang sheet import hay không.
