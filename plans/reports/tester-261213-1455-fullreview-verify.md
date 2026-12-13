# Tester verify — wave rà soát toàn bộ trước publish (chạy lại sau tạm dừng)

Vai trò: Tester. Repo `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`,
HEAD `9c95475`, macOS 27.3 arm64, timezone Asia/Saigon. Verify độc lập, không sửa
code, không commit (trừ báo cáo này). DerivedData củaTester: `.build/dd-tester`.
Đã đọc [developer-261212-2233-fullreview.md](developer-261212-2233-fullreview.md)
và [developer-261212-2254-o1fix.md](developer-261212-2254-o1fix.md) trước khi chạy.

## Bảng tiêu chí

| # | Tiêu chí | Kết quả | Evidence chính |
|---|---|---|---|
| 1 | Full gate `scripts/test.sh` | **PASS** | 1066 test, 0 fail, `** TEST SUCCEEDED **`, exit 0 |
| 2 | C11 batch-test store | **PASS** | `run hiện tại: 10/10 passed`, exit 0 |
| 3 | Test hẹp từng fix | **PASS** | Engine 20/20 HostTemplateTests; app 57/57, 0 fail |
| 4 | O1 — kiểm cơ học binary template | **PASS** | strings/nm/lipo/shasum khớp report Developer |
| 5 | O2 — kiểm giả định PlugInKit | **UNVERIFIED (carry-forward)** | daemon từ chối bundle giả, xem mục O2 |
| 6 | Không trailer AI trong unpushed | **PASS** | `grep -ci` = 0 |
| 7 | App cài — codesign + version (read-only) | **BLOCKED bởi policy** | lệnh bị chặn 2 lần, recipe tay ở mục 7 |

## 1. Full gate

Lệnh: `DD=/Users/merlindumbledore/Projects/Vibeduck/.build/dd-tester bash scripts/test.sh`
(chạy từ đầu sau lượt Tester bị cancel giữa chừng; DerivedData tái sử dụng tăng dần).

- Kết quả: `Test Suite 'All tests' passed … Executed 1066 tests, with 0 failures (0 unexpected)`,
  `** TEST SUCCEEDED **`.
- Các bước sau test đều ok: appcast writer, release dry run ("a dry run publishes
  nothing"), re-sign refusal sweep, copy tables (562 keys), localization literals
  (108 literal trong 147 file, 373 vi keys), batch test picker.
- Dòng cuối: `all green`, exit code 0.
- Session results: `.build/dd-tester/Logs/Test/Test-Vibeduck-2026.12.13_14-56-22-+0700.xcresult`.
- App `/Applications/Agent Duck.app` không bị kill trong suốt lượt chạy
  (script tự truyền `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost`).

## 2. C11 batch-test store (chạy sau mục 1, template staged là bản mới)

Lệnh: `bash scripts/batch-test.sh` (mặc định 10 extension thật random từ Chrome
Web Store, KHÔNG `--install`).

- Kết quả dòng chốt: `run hiện tại: 10/10 passed`, exit code 0 — mã thoát phản ánh
  đúng run hiện tại.
- Run directory: `.build/batch-test/20261213-145746/`; thống kê tổng hợp:
  `.build/batch-test/STATS.md`; danh sách report: `.build/batch-test/REPORTS.md`
  (19 run lũy kế).
- 10/10 PASS, mỗi bản `blocking=0 seqGaps=0`; 0 dòng ERROR trong cả 10 file
  `.jsonl` của run (grep -c ERROR = 0 từng file) — không cần retry `--ids`.
- 10 extension của run hiện tại (PASS, thời gian ms, số transform):

| Extension id | Phiên bản | ms | transforms |
|---|---|---|---|
| ifdepgnnjpnbkcgempionjablajancjc (FocusGuard) | 1.0.9 | 27068 | 6 |
| hagccgdaknhhkbmchgnmeapckfipacfi (ProTABS) | 3.2.4 | 15687 | 2 |
| ofdlmmadalaoceafcekkkanigmdehbig (Text Expander By Ofi Khan) | 4.0 | 1335 | 3 |
| mihdfbecejheednfigjpdacgeilhlmnf (Huntr) | 2.0.45 | 132673 | 2 |
| edacconmaakjimmfgnblocblbcdcpbko (Session Buddy) | 4.1.2 | 132243 | 5 |
| lniofgaicnjjdfinpnkhmlpmnhacnkca (Bookmarks Quick Search) | 0.0.16 | 9498 | 3 |
| bgdpkilkheacbboffppjgceiplijhfpd (Dualless) | — | (PASS, xem jsonl) | — |
| dbfimaflmomgldabcphgolbeoamjogji (Salesforce Inspector Advanced) | — | (PASS, xem jsonl) | — |
| elfaihghhjjoknimpccccmkioofjjfkf (StayFree) | — | (PASS, xem jsonl) | — |
| difoiogjjojoaoomphldepapgpbgkhkb (Sider AI Sidebar) | 5.35.11 | 2679697 | 26 |

- WARNINGS.md (trong STATS) chỉ chứa warning không blocking đã biết
  (non-persistent background page, sidePanel, web_accessible_resources 404) —
  không có issue blocking.
- Bằng chứng C11 này phủ cả hai fix: `fe65d37` (welcome Script.js ghi tên app) và
  `f850000` (menu bar + window title) — cả 10 app convert ra được lắp từ template
  staged bản mới và đóng gói + ký + kiểm tra đầu ra thành công.
- Lưu ý biên độ thời gian: Sider mất 2679.7 s (extension rất lớn, 26 transform);
  nội suy ranh giới không phải lỗi convert.

## 3. Test hẹp từng fix trên cây cuối

Engine:

```
cd Engine && swift test --filter HostTemplateTests
→ Test Suite 'HostTemplateTests' passed — Executed 20 tests, with 0 failures
```

Hai test mới của fix `fe65d37` chạy và passed:
`testAssemblyNamesTheAppInTheScriptThatRewritesTheWelcomePage` (0.025s),
`testANameWithAQuoteIsWrittenAsTextInThePageAndAsALiteralInTheScript` (0.024s).

App (exit 0, `** TEST SUCCEEDED **`, DerivedData `.build/dd-tester`):

```
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck
  -destination 'platform=macOS' -derivedDataPath .build/dd-tester
  -only-testing:VibeduckTests/ConvertReadinessTests
  -only-testing:VibeduckTests/SetupFlowTests
  -only-testing:VibeduckTests/ConversionQueueFlowTests
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost
→ ConversionQueueFlowTests 33 passed; ConvertReadinessTests 12 passed;
  SetupFlowTests 12 passed — tổng 57 tests, 0 failures
```

Test `testAnAppWithTwoAppexesIsBroken` của fix `9fee255` nằm trong
ConvertReadinessTests 12/12 xanh (số 12 khớp report Developer).

## 4. O1 — kiểm cơ học độc lập trên binary template staged

File: `Resources/engine/host-template/HostTemplate.app/Contents/MacOS/HostTemplate`
(sau mục 1, tức sau khi gate build lại template).

| Kiểm | Kết quả | Đối chiếu report o1fix |
|---|---|---|
| `strings -a \| grep -c CFBundleDisplayName` | `2` | khớp (report ghi 2) |
| `nm -arch arm64 \| grep displayName` | `_$s12HostTemplate11AppDelegateC11displayName33_59F70C7B4CC56408C338BE8FF47D7F45LLSSvg` (+ variant Tv_r) | khớp symbol trong report |
| `lipo -archs` | `x86_64 arm64` | khớp (universal) |
| `shasum -a 256` | `fc44a62e59d2065fc10522886c4ce8ef049866bd7fdba87780297933085a60fd` | khớp chính xác hash "sau fix" trong report |
| `plutil -p Info.plist \| grep VDTemplate` | `VDTemplateVersion => 1` | khớp (không bump) |

O1 = PASS phần kiểm lại được; phần mắt (mở sample thật) do Designer lo và đã
PASS theo tổng hợp của PM — ảnh ở `/tmp/o1-eyeball-shots/` (ngoài thẩm quyền
verify của lượt này).

## 5. O2 — kiểm giả định "pluginkit -r rồi -a lại cùng path ⇒ UUID mới"

Kết quả: **UNVERIFIED — carry-forward cho maintainer**. Không phải bị policy chặn
hoàn toàn — chính `-a` và `-mAv` đều chạy được sau khi được xác nhận — mà là
daemon PlugInKit của máy (macOS 27.3) **âm thầm từ chối đăng ký** bundle giả tổng
hợp, nên thí nghiệm UUID không thể chạy với bundle tự chế.

Đã thử (đều `pluginkit -a` exit 0 nhưng `pluginkit -mAv` sau đó không thấy record,
543 plugin hiện hữu, không có dòng nào khớp `o2uuidprobe`):

1. Appex rời trong /tmp, Info.plist có NSExtension point
   `com.apple.Safari.web-extension`, binary stub C, ký ad-hoc.
2. Gói appex vào host `.app` (`/tmp/O2Probe.app/Contents/PlugIns/`, host có
   CFBundlePackageType APPL, LSUIElement), `-a` đúng đường dẫn appex lồng.
3. Ký lại bằng Apple Development identity thật của máy
   (Apple Development: hovumi***@gmail.com, CS3U3MX3X4).
4. Thêm `CFBundlePackageType = XPC!`, rồi thêm đầy đủ bộ key như appex thật
   (CFBundleInfoDictionaryVersion, CFBundleSupportedPlatforms, LSMinimumSystemVersion,
   DTPlatformName) — đối chiếu Info.plist của appex thật trong sample eyeball.
5. `lsregister -f` host app.

Đối chứng: appex thật (sample eyeball `com.smithwinter.o1eyeball.appex`, nằm trong
`.build/o1-eyeball/`) CÓ trong danh sách pluginkit — tức daemon không chối ad-hoc;
cái nó từ chối là bundle tổng hợp của tôi. Khác biệt còn lại có thể là binary
extension thật vs stub C, hoặc chính sách macOS 27 với path /tmp — không đủ thời
gian trong lượt này để đào tiếp.

Dọn sạch: `pluginkit -r` cả hai đường dẫn giả (exit 0), xoá toàn bộ file /tmp
(bundle, source C, bản liệt kê plugin). Không còn dấu vết. KHÔNG đụng registration
thật của VibeduckExtension / Agent Duck (chỉ đọc danh sách, không `-r`/`-a` gì
thuộc bundle thật).

Recipe tay cho maintainer (khi có quyền tương tác):

```
# Cách A — hai lần convert cùng một extension với --install (như Developer đề nghị):
bash scripts/batch-test.sh --install -n 2 --ids <một-id-trong-store>
# Kỳ vọng: lần thứ hai exit 0 trong vài giây, không treo hết cửa sổ chờ UUID.

# Cách B — dùng một appex thật có sẵn (ví dụ Close Duplicate Tabs đã cài ở /Applications):
pluginkit -mAv -i com.vibeduck.CloseDuplicateTabsb63f1fba.appex   # ghi UUID cũ
pluginkit -r /Applications/Close\ Duplicate\ Tabs.app/Contents/PlugIns/HostTemplate\ Extension.appex
pluginkit -a /Applications/Close\ Duplicate\ Tabs.app/Contents/PlugIns/HostTemplate\ Extension.appex
pluginkit -mAv -i com.vibeduck.CloseDuplicateTabsb63f1fba.appex   # so UUID mới vs cũ
# Rủi ro: đụng registration thật — nên làm trên máy thử nghiệm.
```

## 6. Không trailer AI trong unpushed

```
git log --format=%B origin/main..HEAD | grep -ci -E "mistral vibe|co-authored-by|generated by"
→ 0
```

7 commit unpushed, đầu `9c95475`, cuối `fe65d37`. PASS.

## 7. App đã cài — kiểm read-only

Bị Smart approve chặn **hai lần liên tiếp** (không có người xác nhận trong phiên
sub-agent) cho lệnh:

```
codesign --verify --deep --strict "/Applications/Agent Duck.app"
defaults read "/Applications/Agent Duck.app/Contents/Info.plist" CFBundleShortVersionString
```

Lý do policy: bundle ngoài workspace dự án. KHÔNG launch/kill app trong suốt
lượt này. Recipe tay cho maintainer:

```
codesign --verify --deep --strict "/Applications/Agent Duck.app"; echo $?
defaults read "/Applications/Agent Duck.app/Contents/Info.plist" CFBundleShortVersionString
```

Kỳ vọng: exit 0 và version là số bản đang chuẩn bị publish.

## Tổng kết verify theo fix

| Fix | Bằng chứng xanh |
|---|---|
| `fe65d37` (engine — welcome Script.js) | HostTemplateTests 20/20 (gồm 2 test mới) + batch-test 10/10 PASS trên template staged mới (C11) |
| `9fee255` (app — ConvertReadiness một appex) | ConvertReadinessTests 12/12 (gồm `testAnAppWithTwoAppexesIsBroken`) + SetupFlowTests 12/12 + ConversionQueueFlowTests 33/33 |
| `d9cc179` (comment-only) | Không có test theo thiết kế; gate toàn phần xanh phủ |
| `f850000` (template — menu bar + title) | O1 kiểm cơ học PASS (marker CFBundleDisplayName, symbol AppDelegate.displayName, hash khớp report) + C11 batch-test 10/10 PASS; phần mắt đã PASS bởi Designer |

Status: DONE_WITH_CONCERNS
Summary: Cả bốn fix của wave đều có bằng chứng độc lập xanh — full gate 1066/0, batch-test store 10/10 PASS với 0 blocking / 0 seqGaps, test hẹp 20+57/57, kiểm cơ học O1 khớp hash và symbol trong report Developer; chỉ O2 (giả định UUID của PlugInKit) còn carry-forward vì daemon từ chối bundle giả và kiểm codesign app cài bị policy chặn hai lần.
Concerns/Blockers: O2 — unverified, recipe tay ở mục 5 (cách A với --install là an toàn nhất); tiêu chí 7 — recipe tay ở mục 7, cần một lệnh codesign + một lệnh defaults read từ maintainer.
