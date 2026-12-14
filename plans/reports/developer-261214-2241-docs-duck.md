# Docs wave cho chuỗi duck animation (B + C + D + F)

Vai trò: Developer. Phạm vi: chỉ `docs/**` (cộng báo cáo này). Không sửa code,
test, `Resources/`, `CHANGELOG`, `project.yml`. Commit local, không push.

## Kết quả

Mười tám file docs đã sửa. Sáu surface có hành vi vịt mới nay được mô tả đúng
nguồn; toàn bộ neo dòng lệch đã vá theo số in ra từ lệnh thật, không theo số
điều tra. `python3 -I scripts/check-docs-anchors` xanh: **656 neo trong 51 tài
liệu, 2 cảnh báo** (hai cảnh báo là ADR/spec nhắc `Sources/Core/EnginePin.swift:6`
đã bị xoá từ trước, không liên quan đợt này).

## Mô tả hành vi vịt mới

| File | Nội dung thêm |
|---|---|
| `docs/features/main.md` | Mục "Vịt trên bốn khoảnh khắc của thẻ": `EmptyDropCard` (vịt 64 pt cạnh `DropGlyph`, chào 0,4 s một lần khi hiện, hover `.working` + glow, thả `.sneaking` vác kiện 0,15 s), `ConvertingCard`/`DuckTrackStrip` (rail 24 pt, vịt 28 pt chạy sáu chặng, nét đứt teal, dấu xanh 6 pt mỗi chặng xong, `RM` nhảy mốc), `DeliveredCard` (`.success`, badge 20×20 trên đĩa, confetti, tem phiên bản qua `ViewThatFits`), `FailedCard` (`.fail` 56 pt, badge đỏ trên vai; nhánh Xcode `.idle` + `.gear` 52 pt) |
| `docs/features/batch-convert.md` | Mục "Vịt trưởng kho của lô": một vịt chung cho `WorkspaceGrid` và `ConversionQueueView`, chọn theo đúng một rule `QueueSupervisor.state` (all delivered → `.success`; running → `.working`; empty → `.sleeping`; có failed → `.folded`; còn lại `.idle`; prop `crate`/`gear` theo agent), `BusyMark` là vịt 18 pt `.sneaking` đứng yên (`isActive: false`) |
| `docs/features/intro.md` | Trang 0: `IntroWalkOn` one-shot 0,95 s (bốn bước nhún 0,175 s từ `offsetX -90`, rail nét đứt 200 pt mờ dần, kết `.idle` 88×88), `hasWalkedOn` chặn replay khi Back; trang 1–3 pose theo bước (`.working` + crate/puzzle, `.working` + gear, `.success` → `.idle`) |
| `docs/features/setup.md` | Header `SetupView` có `DuckStageView` 52 pt trên tiêu đề (preparing/checking → `.working` radar/gear, engine lỗi → `.fail` tĩnh, bước xong `.success` một nhịp rồi `.idle`), `SetupWelcome` 96 pt `.success` → `.idle`, checklist lần đầu vịt 40 pt thay icon `shippingbox` |
| `docs/features/updates.md` | Phase F: alert check (nhánh có window) gắn `accessoryView` 44×44 `NSHostingView` với vịt 36 pt `.working` + một vòng radar **đứng yên**; ba alert kết quả `.working`+`crate` / `.idle` / `.fail`+`badgeAlert`; cả bốn pose đều `isActive: false` |
| `docs/features/animation.md` | Mục "Sân khấu vịt dùng chung (DuckStageView)": 6 `DuckState`, 8 `DuckProp`, `DuckPose.preset` trên canvas 768, `TimelineView` pause theo `windowVisible`/`isActive`/`reduceMotion`/no-loop, blink `.task(id:)`, và hợp đồng `isActive: false` = pose tĩnh hoàn toàn |

Hợp đồng kit đặt ở `docs/features/animation.md` chứ không phải `agent-mode.md`:
`agent-mode.md` sở hữu *lớp da* (chuỗi bật/tắt, âm thanh, icon Dock) còn
`animation.md` sở hữu *chuyển động dùng chung* — mọi modifier, timing và Reduce
Motion đã nằm ở đó. Đặt hợp đồng cạnh các chủ đề chuyển động giữ một chủ đề một
nhà, và `agent-mode.md` chỉ thêm một đoạn trỏ sang.

## Neo dòng đã vá

Mỗi con số dưới đây là output thật của lệnh tương ứng, không phải số ước lượng.

- `animation.md`: `StampIn` ở `MainCards.swift:225` và `:391`; `bounceSymbol` ở
  `MainCards.swift:265`; `pulseSymbol` ở `MainCards.swift:469`;
  `replaceSymbol`/`bounceSymbol`/`runningGear` ở `PhaseStepper.swift:204/206/210`;
  `Pulse` ở `UserModeView.swift:374`, `Shake` ở `:384`, `StampIn` ở `:1787`,
  `Pulse` ở `IntroView.swift:80`. Khối kiểm chứng đổi từ "12 dòng" sang danh sách
  16 dòng có thật.
- `setup.md`: toàn bộ neo `SetupView` (`body :68`, `header :142` với vịt `:147`,
  `card :183`, `row :198`, `stepHeader :226`, `extra :264`, `diagnostic :284`,
  `signingInstructions :314`, `trailing :342`, `actions :404`, `primary :453`,
  `perform :532`, `fixXcode :560`, `reinstall :582`,
  `diagnosticKey/titleKey/descriptionKey :660/:670/:679`, `SetupWelcome :741`,
  `SetupDuck :891`), `App.swift :638/:684/:696`, `hasBrowsers :93/:116` và
  `ChromeImportView.swift:15`, `ConvertReadiness` `:69/:73/:76/:84/:90/:104/:138`,
  test 14 và 12.
- `intro.md`: `recordLaunchLineage :650-653`, `showIfDue :658-671`,
  `IntroView :12-348`, `IntroWindowChrome :602-633`, `clampedSize :628-632`,
  `Staggered :581-596`, `items :43-50`, `pageCount :53`, `footer :224`,
  `pageDots :281`, `goTo :325`, `IntroWindow :638`, `contentSize :640`,
  3 `circle.fill` ở `:44/:46/:48`.
- `main.md`: `DropRejection.check :28`, `WebStoreLink.parse :33` và
  `chromewebstore.google.com :52`, `UserModeView :839/:905/:962`, `:1746`,
  `:1402`, `signingStepKey :32`, `downloadAndConvert :398`,
  `receiveContractLine :208`, `firstRunChecklist :1439`, `StepBadge :347`;
  đếm file feature `Main` là 16.
- `batch-convert.md`: `ConversionQueueView` `:8/:113/:118/:134/:149`,
  `QueueSupervisor :333`, `BusyMark :371`, `WorkspaceGrid :11/:21/:39/:93/:123/:201/:234`,
  `UserModeView :223/:229/:255/:839/:893`, `ConverterViewModel :1091/:388`.
  Khối kiểm chứng sửa từ "đúng ba file" thành bốn: `Sources/Features/BatchConvert`
  in ra `BatchConvert.swift, ConversionQueue.swift, ConversionQueueView.swift,
  DockProgress.swift`.
- `updates.md`: `UpdaterUserDriver` `:513/:527/:563/:568/:632`, `setPhase` chín
  dòng `:237 :261 :287 :302 :404 :430 :435 :449 :460` (8 pha, `installing` và
  `installsOnQuit` lặp), `accessoryView` `:101/:171/:206/:217`,
  `UpdateCheckDuck` `:49/:51/:74` và `:28/:29/:30`.
- File phụ: `sound.md` (`UserModeView 119/885/966`, `MainCards 245/247`,
  `SoundCue` 5–9, `project.yml:63`), `keep-settings.md` (`SettingsCarryOver.apply
  :56/:431`, `ConversionQueue :416`, `App.swift :454/:263`, `maxSnapshotBytes :19`,
  `seedMarker :13`), `store-button.md` (`:17/:25/:38/:43/:50`, `UserModeView :150`,
  `BulkActions :512`, `ConverterViewModel :276/:279`, reinstaller `:8-9/:96`),
  `health.md` (`ExtensionHealthMonitor :34/:137/:255/:398/:460`,
  `ReportStore write :43 fileURL :53 keptReports :60`), `extension-detail.md`
  (`UndoRemovalWindow :10/:30/:81/:122/:142`, `ConversionHistory :527/:549/:577/:753`,
  sed đọc `744,787p`), `compatibility-check.md` (`ConverterViewModel :911/:961/:1082`,
  `MainCards :149`), `safari-alternatives.md` (`MainCards :156`,
  `ConverterViewModel :361/:379`, thứ tự `OfficialVersionNotice :6/:37/:68/:72/:105/:146/:177`),
  `user-guide/convert-extension.md` (`handleDrop :839`, `pickInput :1091`,
  `WebStorePaste :70`, `showsWorkspaceGrid :229/:249`),
  `specs/report-format.md` (`MainCards :491` và `:610`).

Hai chỗ tôi sửa ngoài danh sách PM đưa, vì khối kiểm chứng của chính tài liệu đó
sai sự thật khi chạy:

- `docs/features/migration.md`: `gen-copy.py --check` in `639 keys`, không phải 595.
- `docs/features/language.md`: cùng lý do — hai dòng "595 key" đổi thành 639.

Không đụng `docs/features/README.md` (bảng index) và không đổi con số tổng neo nào
trong tài liệu khác.

## Lệnh đã chạy lại

Với mỗi tài liệu đã sửa, tôi trích đúng khối "Cách kiểm chứng tài liệu này còn
đúng" rồi chạy nguyên khối bằng bash, đọc output và so từng kỳ vọng:

```bash
awk '/^## Cách kiểm chứng/{f=1} f&&/^```bash/{p=1;next} p&&/^```/{exit} p' docs/features/<file>.md > /tmp/block.sh
bash /tmp/block.sh
```

Kết quả khớp ở: `main.md`, `batch-convert.md`, `intro.md`, `setup.md`,
`updates.md`, `animation.md`, `agent-mode.md`, `extension-detail.md`,
`compatibility-check.md`, `safari-alternatives.md`, `sound.md`,
`keep-settings.md`, `store-button.md`, `health.md`, `language.md`,
`user-guide/convert-extension.md`.

Ba khối gọi công cụ nặng nên không chạy riêng đến hết: `setup.md` mục 9
(`xcodebuild -only-testing`), `report-format.md` mục 2 (`xcodegen` + cả
`scripts/test.sh`), `architecture/migration.md` (build engine + engine tests).
Chúng đã chạy một phần (output `true`, `xcodegen` sinh lại project y hệt, engine
build xanh) và toàn bộ phần chúng kiểm nằm trong lần chạy gate đầy đủ bên dưới.

Kiểm tĩnh:

```bash
python3 -I scripts/check-docs-anchors
# ok docs anchors hold (656 anchors in 51 docs, 2 warning(s))
python3 -I scripts/gen-copy.py --check
# ok copy tables match the JSON (639 keys)
git status --porcelain           # chỉ docs/**
wc -l <các file đã sửa>          # file dài nhất docs/specs/report-format.md 588 dòng, dưới 800
```

## Gate

`bash scripts/test.sh` sau khi sửa xong: exit 0, bốn bước đều xanh.

```
== appcast writer
== release dry run
== re-sign refusal sweep
== copy tables
ok copy tables match the JSON (639 keys)
== localization literals
== docs anchors
ok docs anchors hold (656 anchors in 51 docs, 2 warning(s))
== batch test picker
	 Executed 1271 tests, with 0 failures (0 unexpected) in 40.963 (41.348) seconds
** TEST SUCCEEDED **
```

`git status --porcelain` sau gate chỉ còn `docs/**` đã sửa và báo cáo này; gate
không để lại thay đổi trong `Vibeduck.xcodeproj` hay `.build/`.

## Câu hỏi còn mở

- Bảng index `docs/features/README.md` không nhắc tới mục "Sân khấu vịt dùng
  chung"; nếu muốn index dẫn thẳng tới mục đó thì là một dòng thêm, tôi để PM quyết.
- `DockProgress.swift` (111 dòng, tiến độ lô trên icon Dock) chưa có tài liệu
  riêng ở đâu; đợt này chỉ sửa con số "ba file" thành bốn cho đúng sự thật.
