# Tester verify vòng 2 — batch-test 20 extension thật + narrow test

Thời điểm verify: 2026-12-13 16:20–16:45 (Asia/Saigon). HEAD `cc0b5f2`
(branch `main`), timezone Asia/Saigon. Đối tượng: 5 commit vòng 2
(`d85e77f`, `c67783f`, `68dc3e3`, `d0c070f`, report `cc0b5f2`) trên nền
`027c9ea` — xem [developer-261213-1603-round2.md](developer-261213-1603-round2.md),
[developer-261212-2233-fullreview.md](developer-261212-2233-fullreview.md).

Kết luận ngắn: **mọi tiêu chí PASS.** Batch-test 20/20 exit 0, gate copy()
xanh, engine 371 test xanh, specs khớp code, không trailer AI trong unpushed.

## 1. Bảng tiêu chí

| # | Tiêu chí | Verdict | Evidence chính |
|---|---|---|---|
| 1 | Batch-test 20 extension thật từ store | **PASS** | `.build/batch-test/20261213-162616/`: 20/20 PASS, 0 blocking, 0 seqGaps; exit script 0; bảng chi tiết ở mục 2 |
| 2 | Gate `copy()` mới | **PASS** | `scanned 426 copy() literals in 147 files; 562 copy keys` + `ok`; pass 2 và logic exit 1 xác nhận trong script; exit 0 |
| 3 | Test engine mới + full suite | **PASS** | `HostTemplateTests` 21/21 (gồm `testANameWithMarkupCannotOpenATagOnTheWelcomePage`); full `swift test` 371 tests, 3 skip, 0 failures |
| 4 | Specs khớp code (68dc3e3, c67783f) | **PASS** | Chi tiết mục 3 — cả 5 claim (a–e) khớp trên cây thật |
| 5 | Không trailer AI trong unpushed | **PASS** | `git log --format=%B origin/main..HEAD \| grep -ci …` = **0** |

## 2. Batch-test 20 extension thật

Lệnh: `bash scripts/batch-test.sh -n 20 -j 3` (không `--install`). Run dir
`.build/batch-test/20261213-162616/`, ghi log JSONL, summary.tsv và
`.build/batch-test/STATS.md` của repo. Engine debug build hiếm có tệ hơn qua
các lượt convert, mọi extension đều PASS: exit code script 0, dòng
`run hiện tại: 20/20 passed` xác nhận run này (không phải cache kết quả cũ —
20 dòng được sinh trong phiên này, mỗi dòng có `.jsonl.exit` = 0 đọc lại độc
lập). Không có STORE_DOWNLOAD_FAILED trong run này nên không cần retry.

| id | tên | duration | transforms | ghi chú |
|---|---|---|---|---|
| ofobaelkgcpicbdoabokjlnmdcbjellg | Weather Forecast | 1531ms | 2 | |
| oppflpnigmhkldmdmmbnopidlhahanji | Snake | 542ms | 3 | |
| icpgjfneehieebagbmdbhnlpiopdcmna | New Tab Redirect | 24742ms | 2 | |
| ldgfbffkinooeloadekpmfoklnobpien | Raindrop.io | 56268ms | 5 | |
| oeopbcgkkoapgobdbedcemjljbihmemj | Checker Plus for Gmail™ | 34056ms | 5 | |
| okkpmekocmfambbdiieimopoccpdfbef | Outdoor photos by Hipcamp | 5340ms | 1 | |
| heifjnlfhcndklgdnbjkailkipkfgkpm | Weatherly (AI Weather Forecast) | 115143ms | 4 | |
| cehdjppppegalmaffcdffkkpmoflfhkc | Popup Tab Switcher | 6615ms | 3 | |
| bljkbinljmhdbipklfcljongikhmnneh | Rossum SA extension | 181566ms | 4 | |
| edacconmaakjimmfgnblocblbcdcpbko | Session Buddy - Tab & Bookmark Manager | 152302ms | 5 | |
| djpjelklgmhjghmkhapcbojhchnfibaf | GoSlash | 1133ms | 3 | |
| hagccgdaknhhkbmchgnmeapckfipacfi | ProTABS - The Tab Manager for Pros | 17253ms | 2 | |
| cnkdjjdmfiffagllbiiilooaoofcoeff | Tab Manager Plus for Chrome | 24386ms | 3 | |
| ailcmbgekjpnablpdkmaaccecekgdhlh | Tab Manager by Workona | 5567ms | 2 | |
| ibnjhiipcjlebggficnjfanodgpabpcm | The Switcher[ドメイン切り替え] | 965ms | 2 | |
| befflofjcniongenjmbkgkoljhgliihe | TinaMind - The most powerful AI Assistant! | 300264ms | 2 | |
| elfaihghhjjoknimpccccmkioofjjfkf | StayFree - Website Blocker, Web Usage Stats, Shorts Blocker | 413271ms | 3 | |
| hddnkoipeenegfoeaoibdmnaalmgkpip | Toby: Tab Manager & Session Saver | 69414ms | 6 | |
| ebinkajedpnlladdjjjedfcdfjfijflo | Nature Of The World Extension | 11548ms | 2 | |
| bgdpkilkheacbboffppjgceiplijhfpd | Dualless | 8521ms | 2 | |

Cả 20 extension: `blocking=0 seqGaps=0`. Issues (nếu có) là non-blocking
(transform metadata, JSON data về …). Verdict dòng log:
`run hiện tại: 20/20 passed`.

## 3. Spec khớp code (spot-check)

| Claim | Kết quả |
|---|---|
| `Subprocess.installStopForwarding()` tại `Engine/Sources/EngineCore/Subprocess.swift:296`, signal forwarding + `exit(128 + sig)` | **Khớp** — hàm tồn tại đúng chỗ, `exit(128 + sig)` tại :315 |
| `EngineMain/main.swift:11` gọi `installStopForwarding()` | **Khớp** |
| `Tests/ExtensionUpdaterCancelTests.swift:63,176` pin exit 143 | **Khớp** — `XCTAssertEqual(engine.exitCodes, [143])` ở cả hai chỗ |
| `Sources/Conversion/ConversionPipeline.swift:340-347` — `knownCodes` 6 code | **Khớp** — 6 entry: BUILD_FAILED, PACKAGER_NO_OUTPUT, BUNDLE_ID_MISMATCH, INPUT_NOT_FOUND, INPUT_UNREADABLE, CONVERSION_INCOMPLETE |
| `QuirkFixtureTests.swift` chạy mọi record trong `Quirks.all` | **Khớp** — 3 test, mỗi test iterate `Quirks.all` / map trên nó |
| Line number trong `compatibility-model.md` khớp grep thật | **Khớp** — `hasPrefix("✗")` tại :300, `knownFailures` tại :303 và :327 của `ConversionPipeline.swift` |

## 4. Nhận xét

- Batch-test này đúng như yêu cầu maintainer: **bằng chứng cuối lấy từ cây
  thật**, không phụ thuộc route template (route template vẫn khớp vì cùng
  engine, nhưng run này chứng minh ở mức store thật với 20 id khác nhau).
- `run hiện tại: 20/20 passed` — không có STORE_DOWNLOAD_FAILED, không cần
  retry bằng `--ids`.

Status: DONE
Summary: Batch-test 20 extension thật 20/20 PASS exit 0 (0 blocking, 0 seqGaps), gate copy() xanh (426 call-site / 562 key), engine 371 test xanh, specs khớp code, không trailer AI — mọi tiêu chí PASS.
Concerns/Blockers: không có.
