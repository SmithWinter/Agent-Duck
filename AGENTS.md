# Agent Duck — quy ước làm việc

App macOS native (Swift 5 / SwiftUI, macOS 15+) chuyển extension Chrome thành
Safari Web Extension. Project sinh bằng XcodeGen: sửa `project.yml`, không sửa
`Vibeduck.xcodeproj` hay `Info.plist` (cả hai bị ghi đè ở lần `xcodegen generate`).

## Bốn tầng và chiều phụ thuộc

```
Features → Conversion → Core → (không phụ thuộc gì)
```

Một chiều, không vòng. `Core/` và `Conversion/` không được tham chiếu type của
`Features/`.

Gốc `Sources/` còn 22 file: `App.swift`, hai view gốc (`SettingsView`,
`UserModeView`), `ConverterViewModel` (chia phần bằng extension trong
`ConverterViewModel+*.swift`), và một nhóm type cũ chưa chuyển vào bốn tầng —
`CLIRunner`, `ConvertPhase`, `ConversionHistory`, `ConvertOptions`,
`ExtensionInfo`, `ExtensionUpdater`, `Feedback`, `InstallProgressBridge`,
`SettingsWindowController`, `SigningAccount`, `StoreButton`, `Theme`,
`UpdatePolicy`, `Updater`, `UpdaterUserDriver`. Đừng thêm file mới ở gốc: file mới
vào một trong bốn tầng theo bảng dưới.

## File mới vào đâu

| Loại | Thư mục |
|---|---|
| Chạy tiến trình, đọc/ghi đĩa, validate input, khoá | `Sources/Core/` |
| Pipeline convert, ký code, log | `Sources/Conversion/` |
| Token, component, copy, contrast | `Sources/Design/` |
| Một tính năng có UI riêng | `Sources/Features/<Tên>/` |
| Test | `Tests/`, một file cho một đơn vị |

## Hai pipeline localization

- Chuỗi cần biến thể agent mode → `Resources/Localization/copy/*.json`, đọc bằng
  `copy()` / `T()`. Sửa xong chạy `python3 -I scripts/gen-copy.py`.
- Chuỗi chỉ một biến thể → `String(localized:)` với
  `Resources/Localization/<lang>.lproj/Localizable.strings`.
- `LocalizationParityTests` và `scripts/gen-copy.py --check` giữ hai bảng khớp nhau.

## Chạy test

```bash
bash scripts/test.sh
```

Bốn bước, dừng ở bước đỏ đầu tiên. `DD=/đường/dẫn` để dùng lại DerivedData.
Test bundle đặt ở cùng deployment target 15.0 với app nên chạy test cần macOS 15+.

Test đồng loạt theo yêu cầu (không nằm trong gate): `bash scripts/batch-test.sh`
lấy ngẫu nhiên 10 extension **thật** từ Chrome Web Store (quét trang listing, tải
`.crx` theo id; `--local` mới đọc profile Chrome), convert bằng engine, stream log
JSONL và ghi report vào `.build/batch-test/<timestamp>/`. File thống kê duy nhất
để theo dõi là `.build/batch-test/STATS.md` (tự viết lại sau mỗi lần chạy; làm
mới tay bằng `--stats-only`). Xem `docs/runbook/batch-test.md`.

**Ràng buộc C11** (`docs/constraints.md`): mọi thay đổi đụng tới đầu ra convert
— transform, packaging, ký, install, register — phải được kiểm chứng end-to-end
bằng batch-test lấy mẫu ngẫu nhiên từ store trước khi coi như xong. Fixture tự
chế chỉ đủ cho unit test, không bao giờ là bằng chứng cho một thay đổi như vậy.

## Commit

Conventional commits, thể mệnh lệnh, scope rõ, mỗi commit một ý.
Ví dụ: `fix(history): stop losing records when a read fails`

## Singleton

Singleton mới phải có `init` injectable, như `ToolchainProbe` và `CLILease`.
View nhận phụ thuộc qua `@EnvironmentObject` hoặc `init`, không đọc `.shared`
trong `body`.

## Bảo mật

- Không commit `sparkle-private-key.txt` (đã gitignore, chưa từng vào history).
- `plans/` được track và chứa đường dẫn tuyệt đối của máy người viết. Repo đang
  private; **rà `plans/reports/` trước khi chuyển sang public**.
- App bật hardened runtime nhưng **chưa notarize**. Đừng viết trong tài liệu rằng
  app đã được Apple xác nhận.

## Team dev chuẩn (đầy đủ vai trò)

Mọi đợt làm việc nhiều bước — feature, fix wave, rà soát trước publish — điều
phối qua MỘT team dev đầy đủ năm vai trò, từ PM tới Designer. Controller session
giữ vai trò PM (model chuẩn: GLM 5.3); bốn vai trò còn lại spawn bằng
`delegate_task` với `mode: "async"`, provider `acpRegistry_mistral_vibe` trừ khi
ghi rõ khác.

| Vai trò | Model | Nhiệm vụ | Được phép |
|---|---|---|---|
| PM | controller (`zai-glm-5-3`, thinking `max`) | Chốt scope + acceptance criteria, phân việc theo đúng vai trò, tổng hợp, tự fix finding nhỏ (không tách delegate cho fix nhỏ), chạy full suite, quyết định ship và push | Sửa code, push |
| Designer | `gemini-4-hydrogen` (provider `antigravity_gemini`) | Brief UI mới, audit mọi diff đụng giao diện: token, layout, contrast, motion, screenshot regression; thiết kế phải ra từ token gốc của app (clean-room với Viaduct) | Read-only với code |
| Developer | `deepseek-v4-1-flash-1017` (thinking `high`) | Implement, fix, refactor, viết test, chạy test hẹp, commit local | Sửa code, KHÔNG push |
| Tester | `zai-glm-5-3-flash` (thinking `high`) | Verify độc lập theo acceptance criteria: chạy test hẹp, reproduce bug, `scripts/batch-test.sh` khi cần, báo PASS/FAIL từng tiêu chí | KHÔNG sửa code, chỉ chạy lệnh verify |
| QC | `mistral-large-4-0` (thinking `medium`) — đổi vai theo cặp dưới | Audit read-only toàn bộ diff, chấm từng fix, ruling các objection, verdict SHIP/NO-SHIP + remaining risks | Read-only tuyệt đối |

**PM và QC phải khác họ model** — auditor không được yếu hơn PM nó chấm,
nên hai vai này đi theo cặp:

- PM GLM 5.3 (`zai-glm-5-3`, thinking `max`) ⇔ QC Mistral Large 4
  (`mistral-large-4-0`, thinking `medium`) — cặp mặc định.
- PM Mistral Large 4 (`mistral-large-4-0`, thinking `high`) ⇔ QC
  `zai-glm-5-3` (thinking `max`) — khi controller chạy Mistral.

Không dùng model hạng trung (Medium, Small, Flash) cho QC; nếu buộc phải dùng,
verdict của QC chỉ mang tính tư vấn và PM tự chịu trách nhiệm ship.

Luồng một đợt việc: PM chốt scope → Designer brief (khi đụng UI) → Developer
thực thi → Tester verify → QC audit → PM tổng hợp, fix nhỏ, chạy lại full suite,
quyết định. Vai trò không dính tới đợt việc được bỏ qua (ví dụ Designer khi diff
không đụng UI), nhưng không bao giờ gộp hai vai trò vào một delegate.

Mỗi delegate nhận đủ context theo Orchestration Protocol: task, file đọc, file
được sửa, acceptance criteria, constraints, reports path (`plans/reports/`),
và mọi scope-affecting flag (`--yagni`).

## Rà soát đa agent trước khi publish

Trước mỗi lần publish bản mới, bắt buộc chạy đủ team qua diff kể từ tag bản trước:

1. **Developer deep-review**: săn bug chưa được test nào đếm, fix + thêm test,
   commit **local, không push**, chạy app + engine tests, báo cáo
   FINDINGS/TESTS/OBJECTIONS.
2. **Designer UI audit** (khi diff đụng UI): audit layout/token/motion theo
   design gốc, chỉ ra regression, không sửa code.
3. **Tester verify**: chạy test hẹp cho từng fix, broaden khi contract dùng chung
   thay đổi, báo PASS/FAIL theo acceptance criteria.
4. **QC ruling** (read-only): chấm từng fix, ruling các objection, verdict
   SHIP/NO-SHIP + remaining risks.
5. **PM ship**: tổng hợp verdict, tự fix finding nhỏ, chạy lại full suite xanh,
   rồi mới bump version + changelog + `xcodegen generate` + `scripts/release.sh`.

Quy tắc mechanics: gọi `orchestrator_capabilities` một lần mỗi thread trước
`delegate_task` đầu tiên; delegate chạy `mode: "async"`, không poll — completion
tự đánh thức thread; child không bao giờ push hay watch PR; mỗi lượt review hoặc
re-check mới luôn là một `delegate_task` mới, không dùng `t3_thread_send`. Lệnh
test app khi `/Applications/Agent Duck.app` đang chạy phải truyền
`PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost` như một **argument**
của xcodebuild (env var không ăn). `scripts/test.sh` tự truyền argument này khi
app đang được cài ở `/Applications/Agent Duck.app`.

## Clean-room với Viaduct (cả code lẫn UI/UX)

ADR-0005 chọn clean-room cho engine: không dùng Viaduct (đối thủ) làm tài liệu
tham chiếu hành vi. Quy tắc này áp dụng cả với giao diện: không soi/sao chép
UI của Viaduct để né hay để làm khác — khác biệt phải đến từ token/design gốc
của app. Không để tên đối thủ lọt vào artifact ship: không identifier
`__viaduct*` trong JS convert, không path `~/.viaduct` trong hướng dẫn,
không script/CI/secret còn móc vào repo `SmithWinter/Viaduct-CLI`.
