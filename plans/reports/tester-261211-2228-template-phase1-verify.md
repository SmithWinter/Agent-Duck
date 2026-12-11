# Phase 1 — prebuilt host template (Tester verify)

Ngày 2026-12-11, 22:28–22:38 +0700. Verify độc lập từng AC của
[plan.md](../261211-2033-xcode-free-packaging/plan.md) trên 7 commit local kể từ
`c8d203f` (chưa push, `git status` sạch). Không sửa code. Môi trường: macOS
27.3 arm64, Xcode đầy đủ, Agent Duck.app đã cài ở /Applications.

Kết quả: **8/8 PASS**, kèm các ghi chú ở phần Bất thường.

## Bảng chấm

| AC | Tiêu chí | Verdict |
|---|---|---|
| 1 | Nhánh template không gọi xcodebuild/packager | **PASS** |
| 2 | `seconds` ≤ 5 trên binary release | **PASS** (1,25 s) |
| 3 | Health check thấy record UUID tươi sau convert --install | **PASS** |
| 4 | Batch 10 extension thật store, route template | **PASS** (10/10) |
| 5 | Mach-O UUID stub khớp template trên hai convert | **PASS** |
| 6 | lsregister trước/sau: không record mới ngoài /Applications | **PASS** |
| 7 | Route mặc định xcode không đổi | **PASS** |
| 8 | Update app đã cài qua route template | **PASS** |

## Bằng chứng từng AC

### AC1 — nhánh template không gọi xcodebuild/packager

- `swift test --package-path Engine --filter "HostTemplateTests"`: **13/13
  pass**, gồm `testTemplateStageNeverBuildsOrPackages` và
  `testTemplateSessionRunsWithoutXcodebuild` (cả hai pin bằng ScriptedToolchain).
- Đọc code: toàn repo engine chỉ có 4 điểm gọi `SystemTool.xcodebuild` /
  `SystemTool.xcrun`, tất cả trong `Engine/Sources/EngineCore/Packaging.swift`
  (dòng 322 `schemeNames`, 436 preflight `-version`, 453 packager, 503 build) —
  đều nằm trên nhánh `runXcode`. `runTemplate` (cùng file) chỉ gọi
  `resolveSigning` (`security find-identity`), `HostTemplate.assemble`
  (file-op + `sips`/`iconutil`), `sign` (`codesign`), `finish`. 
  `HostTemplate.swift` không chứa chữ xcodebuild/xcrun; đường ẩn duy nhất của
  nhánh là `sips`, `iconutil`, `codesign`, `security` — không phải hai tool bị
  cấm.

### AC2 — thời gian trên binary release

Build `swift build --package-path Engine -c release --arch arm64 --arch x86_64`
→ `Engine/.build/out/Products/Release/vibeduck-engine` (universal, 3,1 MB).
Cùng một `.crx` thật tải từ store (id `ifdepgnnjpnbkcgempionjablajancjc`,
56,7 MB, theo đúng input Developer đã đo để so trực tiếp):

| Route | durationMs (result event) | Ghi chú |
|---|---|---|
| `--packaging template` | **1 252 ms** | ≤ 5 000 ms — PASS |
| `--packaging xcode` | **21 609 ms** | cùng input, để so sánh |

Cả hai run `ok: true`. Template nhanh hơn ~17 lần, khớp bậc với số Developer
(1,83 s / 22,18 s).

### AC3 — health check máy thật (giữ app để theo dõi 24 h)

Convert `--install --packaging template`, app "VDTest Alpha" →
`/Applications/VDTest Alpha.app`. Trước install
`pluginkit -mAvvv -i com.vibeduck.vdtest-alpha.appex` trả "(no matches)". Sau
install (22:33:29 +0700):

```
com.vibeduck.vdtest-alpha.appex(1.0.9)
  Path = /Applications/VDTest Alpha.app/Contents/PlugIns/HostTemplate Extension.appex
  UUID = ECB22706-82B8-4CE3-8A0C-779C3C480F16
  Timestamp = 2026-12-11 15:33:24 +0000
```

UUID tươi (không tồn tại trước đó), path trỏ /Applications. **App để lại để
theo dõi 24 h: `/Applications/VDTest Alpha.app`** — check lại cùng lệnh lúc
~22:33 ngày 12/12/2026; record phải còn UUID này và không bị prune.

### AC4 — batch 10 extension thật từ store

`BIN=<binary release> bash scripts/batch-test.sh -n 10 --packaging template`
— nguồn mặc định store (không `--ids`, không `--local`), run dir
`.build/batch-test/20261211-223526/`.

Đọc `summary.tsv` của chính run này (không đọc dòng tổng — biết lỗi gộp run cũ
mà Developer cảnh báo): **10/10 PASS**, exit 0–0, 269 ms – 7 241 ms, 0
blockingIssues, 0 seqGaps. Mẫu gồm Dualless, LeechBlock NG, BlockSite, Toby,
Todoist, MC Navigator, Bookmarks Quick Search, Earth 3D, Focus To-Do,
Pinterest Screenshot Saver. (Dòng tổng `STATS.md` hôm nay là 13/13 vì gộp thêm
run n=3 của Developer — không dùng để chấm.)

### AC5 — Mach-O UUID stub = template trên hai convert

`dwarfdump --uuid`, so stub trong template
(`Resources/engine/host-template/HostTemplate.app`) với app lắp:

| Stub | UUID template | Convert 1 (VDTest Alpha) | Convert 2 (VDTest Beta update) |
|---|---|---|---|
| app x86_64 | FF7BFF83-5427-3539-AAB8-E0E6E966CA8E | khớp | khớp |
| app arm64 | F57A45F3-604D-342D-9CD7-84A80BE8EA53 | khớp | khớp |
| appex x86_64 | 328BD840-B61B-37BE-90BA-CAB507F3D263 | khớp | khớp |
| appex arm64 | C7B99C76-4DB5-31A6-A5A0-7684097247D0 | khớp | khớp |

Byte-for-byte khác nhau — đúng kỳ vọng, vì signature nhúng mang bundle id
riêng từng app; tiêu chí AC5 là UUID Mach-O và nó khớp tuyệt đối. Lắp, không
build lại.

### AC6 — lsregister trước/sau convert --install route template

- Baseline (`lsregister -dump`, 22:32): 1 437 path; 1 282 ngoài /Applications
  (rác có sẵn từ trước, gồm cả `HostTemplate.app` trong `.build/host-template/`
  của Developer — không phải của convert template).
- Sau cụm convert gồm template-install (Alpha), xcode-install (Beta),
  template-update (Beta): xuất hiện đúng **2** record mới ngoài /Applications,
  đều trỏ `/private/var/folders/…/vibeduck-engine-82B17F31…/build/…/VDTest
  Beta.app`, reg date 22:34:05 +0700 = chính run **xcode** tôi chạy để chuẩn bị
  AC8. Route template không sinh record nào.
- Phép thử cô lập cho chắc: snapshot → một convert `--install --packaging
  template` ("VDTest Gamma") → snapshot → diff. Record mới chỉ có
  `/Applications/VDTest Gamma.app` và appex bên trong. **PASS**, rác LS chỉ
  đến từ route xcodebuild (hành vi cũ đã biết, đúng động cơ của ADR-0007).

### AC7 — route mặc định xcode không đổi

- `swift test --package-path Engine`: **356 test, 0 fail, 3 skip**.
- `bash scripts/test.sh` (plan ghi full suite): **exit 0, "all green"** —
  app suite `** TEST SUCCEEDED **`, appcast writer, release dry run, re-sign
  refusal sweep, copy tables (562 key), localization literals (108/374),
  batch picker.
- Mapping mặc định: `Runner.swift:128` `packaging: invocation.packaging ?? .xcode`.
- Bằng chứng hành vi: convert AC8-prep **không truyền** `--packaging` đi
  xcodebuild thật (appex lắp ra mang tên "VDTest Beta Extension.appex" của
  packager, và để lại rác LS từ build tree — dấu vân xcodebuild); test
  `testXcodeStageStillBuildsWhenPackagingIsNotAsked` pin nhánh này.

### AC8 — update app đã cài qua route template

- Cài bản gốc bằng route xcode (engine **không** truyền `--packaging`):
  `/Applications/VDTest Beta.app`, bundle id `com.vibeduck.vdtest-beta`,
  record pluginkit UUID `B69ADB60-F1AA-4032-A37B-56D73F40953A`.
- Convert lại qua `--packaging template --install`, **cùng `--bundle-id`
  `com.vibeduck.vdtest-beta`**: ok, thay đúng app cũ tại cùng path.
- Health check sau update: record tươi UUID mới
  `1474ED5A-873C-4B44-8A20-3B1187CE60D3`, timestamp 22:34:19 +0700 — đăng ký
  được làm mới, không ngồi trên record cũ.
- Re-sign giữ entitlements: `codesign -d --entitlements` trên appex sau update
  vẫn đủ 3 key (`app-sandbox`, `files.user-selected.read-only`,
  `network.client`); `codesign --verify --strict` xanh cả app lẫn appex.
- Keep-settings: không có cờ riêng — setting giữ nhờ bundle id không đổi;
  kiểm chứng được phần quan sát được: container
  `~/Library/Containers/com.vibeduck.vdtest-beta.appex` tồn tại và không bị
  tạo lại trước/sau update. (Phần setting trong Safari UI không kiểm được từ
  CLI — xem Bất thường.)

## Bất thường

1. **Rác LS từ route xcode tái hiện đúng trong buổi verify** (2 record trỏ
   build tree đã xoá, từ run xcode của chính tôi). Không phải regression của
   phase 1 — ngược lại, nó củng cố động cơ ADR-0007. Route template sạch.
2. **AC8 "keep-settings" chỉ kiểm được phần quan sát được từ CLI** (bundle id
   bất biến, container giữ nguyên). Việc extension vẫn bật/setting còn trong
   Safari cần một lần mở Safari thủ công — PM nên cân nhắc khi đọc verdict.
3. `STATS.md` / exit code của batch-test vẫn gộp mọi run cũ (lỗi đã biết của
   Developer); hôm nay không nhiễu vì run cũ 3/3 PASS, nhưng chấm bằng
   `summary.tsv` của run riêng.
4. `dwarfdump --uuid`, `pluginkit`, `lsregister` không bị approve chặn trong
   buổi này — không cần lặp lệnh.

## Trạng thái máy sau verify

- Đã gỡ: `/Applications/VDTest Beta.app`, `/Applications/VDTest Gamma.app`
  (app thử nghiệm).
- **Cố ý giữ lại: `/Applications/VDTest Alpha.app`** — appex
  `com.vibeduck.vdtest-alpha.appex`, UUID
  `ECB22706-82B8-4CE3-8A0C-779C3C480F16`, cài 22:33:24 +0700 11/12/2026, để
  theo dõi 24 h theo AC3. Sau khi chốt 24 h, gỡ bằng
  `rm -rf "/Applications/VDTest Alpha.app"`.
- Không push, không sửa code, không bump version. Snapshot lsregister còn ở
  `/tmp/vd-ac2/` (sống đến lần reboot kế).

Status: DONE
Summary: Cả 8 AC PASS độc lập — template route 1,25 s so 21,6 s xcode trên cùng input release, batch store 10/10, UUID stub khớp template trên hai convert, LS sạch, route mặc định không đổi (engine 356 test + full test.sh all green), update qua template giữ entitlements và đăng ký được làm mới.
Concerns/Blockers: App "VDTest Alpha" được cố ý để lại ở /Applications cho theo dõi 24 h (AC3); keep-settings phần UI của Safari không kiểm được từ CLI, chỉ kiểm được bundle id + container bất biến.
