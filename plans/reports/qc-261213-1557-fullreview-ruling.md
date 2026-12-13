# QC ruling — wave rà soát toàn bộ trước publish (full review)

Vai trò: QC (read-only tuyệt đối). Branch `main`, HEAD `75d5716`, timezone
Asia/Saigon. Phạm vi: diff `v3.0.13-beta..HEAD` (78 commit unpushed so với
`origin/main`). Method: đọc 6 report tiền nhiệm, `git show` từng fix commit,
grep/plutil read-only trên cây, kiểm tra file batch-test. Không sửa file nào
ngoài report này, không build, không đụng `/Applications`, không đụng PlugInKit.

Đã đọc: [developer-261212-2233-fullreview.md](developer-261212-2233-fullreview.md),
[developer-261212-2254-o1fix.md](developer-261212-2254-o1fix.md),
[designer-261212-2302-fullreview-audit.md](designer-261212-2302-fullreview-audit.md),
[tester-261213-1455-fullreview-verify.md](tester-261213-1455-fullreview-verify.md),
[pm-261212-2232-risk-elimination.md](pm-261212-2232-risk-elimination.md),
[qc-261212-2151-risk-elimination-ruling.md](qc-261212-2151-risk-elimination-ruling.md).

## 1. Chấm từng fix trên diff thật

| Commit | Verdict | Evidence của QC |
|---|---|---|
| `fe65d37` fix(engine) welcome Script.js | **PASS** | Đọc kỹ hai hàm escape trong [HostTemplate.swift:354-373](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/HostTemplate.swift): `scriptLiteral` escape `\` **trước** rồi mới tới `"`, `'`, `\n`, `\r` — đúng thứ tự, không tự double-escape chính các backslash nó vừa sinh. `markupName` giữ nguyên 4 entity như cũ cho `.html`. Case lọt: `resolveAppName` đã loại `/ \ : \n \r` upstream nên các ký tự nguy hiểm thật sự chỉ còn `"` và `'` — đều được test pin bằng tên `Say "Hi"` (page ra `&quot;`, script ra `\"`). Filter thêm `.js` nhưng vẫn `guard text.contains(placeholder)` nên file không chứa placeholder không bị đụng — đúng O4. Scoped tối thiểu: 1 filter + 2 helper + 2 test, không chạm file nào khác. |
| `9fee255` fix(setup) đúng-một-appex | **PASS** | Đối chiếu trực tiếp: `HostTemplate.open` guard `appexes.count == 1` tại [HostTemplate.swift:204-213](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/HostTemplate.swift) — guard mới của `ConvertReadiness` khớp chính xác cả về điều kiện lẫn thông điệp lỗi. `docs/features/setup.md` đổi nhất quán cả hai chỗ ("đúng một", "không có đúng một appex"). Test `testAnAppWithTwoAppexesIsBroken` dựng đúng 2 appex và assert `.broken(.noAppex)`. Không đụng đầu ra convert. |
| `d9cc179` docs(queue) comment-only | **PASS** | Diff đúng một dòng comment trong `ConversionQueue.swift:435`, khớp hành vi thật (đã xoá `RunEnd.needsXcode`/`StopReason.needsXcode` khỏi range này; Developer kiểm tra 0 key mồ côi trong `Sources/` + `Resources/`). Không test theo thiết kế, được gate toàn phần phủ. |
| `f850000` fix(template) menu bar + window title | **PASS** | Cách tiếp cận đúng: thay tên lúc runtime trong `AppDelegate.applicationDidFinishLaunching` (đệ quy menu + title cửa sổ), **không** vá nib keyed archive. Nguồn tên `CFBundleDisplayName` → `CFBundleName` → fallback `"HostTemplate"`; đối chiếu assembly ghi cả hai key = `assembly.appName` tại [HostTemplate.swift:272-273](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/HostTemplate.swift) (appex kèm hậu tố `Extension` ở :286-287) — ba chỗ (trang chào, Script.js, menu/title) cùng một nguồn nên không thể lệch tên. Chỉ đụng `title`, không đụng cấu trúc menu/key equivalent/action. Không bump `VDTemplateVersion`: kiểm tra thấy cả `HostTemplate/HostTemplate/Info.plist` và bản staged `Resources/engine/host-template/.../Info.plist` đều đang `VDTemplateVersion => "1"` — hợp lý vì stamp canh hợp đồng bố cục bundle (không đổi), template cũ vẫn lắp được app (chỉ tái hiện bug cosmetic), bump sẽ biến bản cài được thành `ENGINE_MISSING`. Bằng chứng đủ để chấp nhận khi không có unit test pin được nib: hash `fc44a62e…` + symbol `AppDelegate.displayName` + universal (x86_64 arm64) do Tester đối chiếu khớp, Designer eyeball PASS bằng 3 ảnh `/tmp/o1-eyeball-shots/`, và C11 batch-test 10/10 trên cây cuối. |

Không có regression nào trong 4 fix.

## 2. Ruling các objection / carry-forward

| Mục | Ruling | Lý do |
|---|---|---|
| **O2** — giả định "add mới ⇒ UUID mới" của PlugInKit chưa có bằng chứng daemon thật | **Chấp nhận carry-forward kèm recipe** | Tester đã thử 5 biến thể bundle giả, daemon macOS 27.3 âm thầm từ chối (không phải policy chặn hoàn toàn), đã dọn sạch. Recipe an toàn nhất là cách A: `bash scripts/batch-test.sh --install -n 2 --ids <cùng một id>` — kỳ vọng lần hai exit 0 trong vài giây. Đây là risk thật cho ca re-convert với `--install`, nhưng không chặn việc đóng wave; phải có trong remaining risks. |
| **Tiêu chí 7** — codesign app cài `/Applications/Agent Duck.app` | **Chấp nhận** | Bị policy chặn 2 lần ở cả Tester lẫn PM (bundle ngoài workspace). QC wave trước ([qc-261212-2151](qc-261212-2151-risk-elimination-ruling.md) §4) đã verify read-only: `3.0.14-beta`, `codesign --verify --deep --strict` exit 0, hardened runtime, TeamIdentifier `DVCPG68JM5`. Wave này không chạy `--install` lần nào (batch-test chạy không `--install`) nên app không thể bị đổi; PM ghi carry-forward kèm recipe tay là đúng. |
| **O3** — re-sign vẫn add trước lsregister, không đọc lại | **Chấp nhận carry-forward (đã biết, cố ý ngoài scope)** | Kiểm lại thấy thứ tự vẫn như cũ tại [ExtensionResigner.swift:186-188](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift): `pluginkit -a` rồi `lsregister -f` rồi `readBack`. Hệ quả đã biết: dòng sức khoẻ có thể báo `.notRegistered` tạm thời sau re-sign cho tới khi bấm Fix. Sửa nó mở lại vòng verify registration — quyết định đúng là không đụng. |
| **O4** — escape tên không chạm file trong appex | **Đúng, cố ý** | Filter `contains(placeholder)` + chỉ đụng `Contents/Resources` của app bundle; file extension của người dùng không bị sửa. |
| **4 polish của Designer** | **Ghi nhận backlog, không chặn ship** | Kiểm lại cả 4 đều đúng mô tả: (1) pill wrap ở [SetupView.swift:176-182](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift) vẫn flush-left thiếu thụt 40pt (đã biết từ wave trước, cố ý không sửa trong wave); (2) `StepBadge` mở dùng `primary` trên tint primary (pre-existing, decorative, accessibilityHidden); (3) [UpdaterUserDriver.swift:123](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift) bản đo `ideal` thiếu `.withAppMode()` trong khi `hosting` có — hiện không ảnh hưởng vì copy `agent` ngắn hơn `standard`; (4) `"tuỳ chọn"` tại [copy-settings.json:115,119](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json) lệch dấu thanh với `"Tùy chọn"` tại [copy-onboarding.json:465,469](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-onboarding.json). Đều là polish, không phải blocker. |

## 3. Đối chiếu quy ước

- **Conventional commits, không trailer AI:** `git log --format=%B origin/main..HEAD | grep -ci -E "mistral vibe|co-authored-by|generated by"` = **0** (78 commit unpushed, tự kiểm lại bằng cách riêng, khớp Tester). Tất cả 78 subject đều match pattern `type(scope): subject`. 14 hit trailer nằm ở phần đã push (`v3.0.13-beta..origin/main`) — đúng ranh giới maintainer decision đã được QC wave trước chấp nhận.
- **Không plan-ID/phase label trong 4 fix:** grep trong `git show` của cả `fe65d37`, `9fee255`, `d9cc179`, `f850000` không hit `wave|phase-N|261212|261213|plan-id` nào.
- **Bốn tầng AGENTS.md:** file đổi của 4 fix nằm đúng tầng — `Engine/Sources/EngineCore`, `Engine/Tests`, `Sources/Conversion`, `Sources/Features/BatchConvert`, `Tests/`, `HostTemplate/`, `docs/`; không file mới ở gốc `Sources/`.
- **Clean-room ADR-0005:** `grep -ril viaduct Resources/ Engine/ HostTemplate/` = 0 hit; `Sources/` ngoài các file migration/recovery/reinstaller/compatibility/redactor (ngoại lệ có chủ đích cho migrate người dùng cũ) cũng 0 hit. Không tên đối thủ trong artifact ship.

## 4. C11 đủ chưa

**Đủ.** Ràng buộc C11 đòi bằng chứng batch-test lấy mẫu ngẫu nhiên từ store trên cây cuối sau mọi thay đổi đụng đầu ra convert:

- Run `.build/batch-test/20261213-145746/` (sau cả `fe65d37` lẫn `f850000`): đủ **10 file `.jsonl.exit`, tất cả = 0**, 0 dòng `ERROR` trong cả 10 jsonl, `blocking=0 seqGaps=0` theo STATS — QC đã tự đọc lại file exit thay vì tin báo cáo.
- Full gate `scripts/test.sh`: 1066 test, 0 fail (Tester, DerivedData riêng `.build/dd-tester`).
- Test hẹp: Engine HostTemplateTests 20/20 (gồm 2 test mới của F1), app 57/57 (ConvertReadiness 12, SetupFlow 12, ConversionQueueFlow 33, trong đó có test mới của F2).

Vậy C11 đã thoả cho range `v3.0.13-beta..HEAD`.

## 5. Verdict

**SHIP** — đóng wave rà soát toàn bộ trước publish. Cả 4 fix đều làm đúng claim, scoped tối thiểu, không regression; đủ bằng chứng độc lập (gate 1066/0, batch-test 10/10 trên cây cuối, test hẹp 77/77, kiểm cơ học + eyeball cho O1); quy ước repo đều thoả; C11 thoả. "Ship" ở đây nghĩa là chốt wave — không push, không release; quyết định publish thuộc maintainer.

### Remaining risks hợp nhất (wave trước + wave này)

1. GUI convert sau setup cần ~30 giây thao tác tay maintainer trên máy sạch (chưa tự động hoá được).
2. Absolute paths trong `plans/` + `docs/` (49 + 15 file) — dọn trước khi chuyển repo public.
3. Trailer AI trong history đã push (~342 commit ở origin) — quyết định maintainer (force-push + tag).
4. **O2**: giả định UUID mới sau `pluginkit -r` + `-a` chưa được daemon thật xác nhận — recipe: `bash scripts/batch-test.sh --install -n 2 --ids <cùng id>` (hoặc cách B với appex thật trên máy thử nghiệm).
5. Tiêu chí 7 (codesign app cài) chưa được kiểm lại ở wave này do policy — dựa trên verify của QC wave trước + việc wave này không `--install`; recipe tay trong report Tester mục 7.
6. O3: re-sign add trước lsregister — health line có thể báo `.notRegistered` tạm thời sau re-sign.
7. 4 polish của Designer: pill wrap SetupView:176-182; StepBadge contrast (pre-existing); `UpdaterUserDriver.swift:123` thiếu `.withAppMode()`; dấu thanh "tuỳ chọn"/"Tùy chọn" trong copy-settings.

---

Status: DONE
Summary: QC chấm 4/4 fix PASS trên diff thật (escape đúng thứ tự, guard khớp engine, comment-only đúng, runtime rename an toàn với VDTemplateVersion giữ 1), ruling O2 và tiêu chí 7 là carry-forward hợp lệ, quy ước (trailer=0, conventional, 4 tầng, clean-room) đều thoả, C11 đủ bằng batch-test 10/10 exit 0 trên cây cuối — verdict SHIP để đóng wave.
Concerns/Blockers: không có blocker; 7 remaining risks hợp nhất ở mục 5, trong đó O2 là risk thật duy nhất cần maintainer chủ động chạy recipe trước hoặc sau publish.
