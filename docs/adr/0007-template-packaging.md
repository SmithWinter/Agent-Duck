# ADR 0007 — Bỏ phụ thuộc Xcode khi convert bằng host template dựng sẵn

- Trạng thái: **đã chốt** — maintainer duyệt 2026-12-11. Phase 1 xanh (Tester
  8/8, QC SHIP), phase 2 đảo default và viết lại C1.
- Ngày: 2026-12-11
- Liên quan: [0001](0001-native-engine.md), [0005](0005-license-path.md),
  [../constraints.md](../constraints.md) (C1, C2, C3),
  [../../plans/261211-2033-xcode-free-packaging/plan.md](../../plans/261211-2033-xcode-free-packaging/plan.md)

## Tóm tắt

Bỏ bước `xcodebuild` khỏi pipeline convert. Wrapper app/appex được build **một
lần** trong build pipeline của Agent Duck, đóng vào Resources dưới dạng host
template; một lần convert biến thành: transform (nguyên) → lắp bundle từ template
→ ghi Info.plist → `.icns` bằng `sips`/`iconutil` → `codesign` → install →
register. Xcode chỉ còn cần một lần ở setup để tạo chứng chỉ cho người dùng ký
paid; ad-hoc không cần Xcode.

## Bối cảnh

Stage packaging là nơi duy nhất gọi Xcode
([Packaging.swift](../../Engine/Sources/EngineCore/Packaging.swift)):
`xcodebuild -version` → `security find-identity` → `xcrun
safari-web-extension-packager` (sinh project) → `XcodeProject.patch` →
`xcodebuild -list` → `xcodebuild build` với DerivedData lạnh trong workspace
temp **mỗi lần convert** → `codesign`. Quan sát trên stats và report user
2026-12-09: 11–22 giây một lần convert, trong đó phần native (giải nén,
transform, emit) chỉ ~1–3 giây.

Hai bằng chứng mới từ wave registration 2026-12-10/11 thay đổi tính toán so với
lần cân nhắc 2026-12-10 ([options
report](../../plans/reports/options-261210-1731-xcode-speed-dependence.md)):

1. **Stub bất biến.** Hai lần convert khác nhau cho ra cùng một Mach-O UUID
   (`2CE8C7A8`) cho binary wrapper. Mọi thứ phụ thuộc extension — bundle id,
   tên, icon, resources — đều là dữ liệu nằm ở Info.plist và file. Phần biên
   dịch thực chất là một stub tĩnh bị build lại y nguyên mỗi lần convert.
2. **Build-per-conversion là nguồn rỉ Launch Services.** Mỗi lần `xcodebuild`
   build trong temp workspace, Launch Services giữ lại record cùng bundle id
   trỏ tới path đã chết (`vibeduck-engine-*`…). PlugInKit daemon reconcile
   bundle id qua Launch Services, đâm vào garbage record, và có thể prune
   record appex của app đang sống — nghi ngờ cơ chế gây bug `notRegistered`
   gốc của người dùng. Đường template không có build tree: không workspace,
   không DerivedData, không garbage — loại bỏ cả class lỗi, không chỉ thời
   gian.

ADR-0001 xếp `xcodebuild` vào "công cụ hệ thống của Apple" và không từng cân
nhắc hướng template: đây là đề xuất mới, không đảo một quyết định cũ.

## Quyết định đề xuất

- **Template artifact.** Thêm vào `project.yml` một target build host
  template: cặp stub app + appex universal (arm64 + x86_64), hardened runtime,
  entitlements đúng hiện trạng, ký ad-hoc lúc build, staged vào Resources cạnh
  engine binary. C2 cho phép binary đã compile đóng trong bundle — engine
  binary đã đi đường này.
- **Convert mới.** Stage packaging rẽ theo cờ `--packaging template|xcode`;
  mặc định là `template` từ phase 2 (phase 1 giữ `xcodebuild` cho tới khi có bằng
  chứng sống). Nhánh template: copy
  template → ghi hai Info.plist với đúng các giá trị `XcodeProject.patch` tính
  hôm nay → copy extension đã transform vào `Resources` của appex → tạo
  `AppIcon.icns` bằng `sips`/`iconutil` → `codesign` inside-out bằng identity
  đã chọn → install → register **kèm registration confirmation** của commit
  `850f46e`. Không gọi `xcodebuild`, không gọi packager.
- **Công cụ còn cần khi convert:** `codesign`, `sips`, `iconutil`, `security`,
  `pluginkit` — đều ship với macOS. Không cần Command Line Tools, không cần
  Xcode.
- **Fallback.** Đường xcodebuild giữ nguyên sau cờ `--packaging xcode`; default
  đảo ở phase 2, sau khi các bằng chứng sống xanh.

## C1

| | Nội dung |
|---|---|
| Hiện tại | "Một lần convert chỉ thành công khi máy có Xcode đầy đủ (không phải Command Line Tools), vì bước build và ký `.appex` gọi `xcodebuild` và `xcrun`." |
| Đề xuất | "App chỉ chạy trên macOS. Convert không cần Xcode — `codesign` có sẵn trong macOS. Xcode chỉ cần một lần ở setup để tạo chứng chỉ Apple Development cho người dùng ký paid; người dùng ad-hoc không cần Xcode." |

C1 **đã** được viết lại ở phase 2 (2026-12-11), sau khi bằng chứng sống xanh, và
là quyết định của maintainer. Câu kiểm chứng tương ứng (`needsXcode` và
`xcodeHeadlineKey`, nay ở `Sources/ConverterViewModel+Xcode.swift`) đổi thông điệp thành "Xcode chỉ cần
cho chứng chỉ (tuỳ chọn)"; card đó giờ chỉ hiện khi người dùng đi tạo chứng chỉ
mà Xcode không dùng được, không còn chặn một lần convert.

## Hệ quả

- Convert 11–22s → ước ~1–3s; bỏ rào cản cài Xcode 6+ GB cho người dùng cuối.
- Không còn DerivedData churn mỗi lần convert; mặt lỗi hẹp lại: vấn đề scheme
  NFD (lý do `xcodebuild -list` tồn tại) biến mất cùng đường build.
- Loại bỏ cơ chế LS-garbage: follow-up `lsregister -u` (dọn record build-tree)
  chỉ còn cần cho đường fallback, không còn là việc bảo trì vĩnh viễn.
- C3 clean-room giữ nguyên: cấu trúc bundle lấy từ Apple public docs và từ
  chính output pipeline hôm nay; không tham chiếu engine cũ.
- Template đi theo app: khi macOS tương lai yêu cầu cấu trúc mới, template tái
  sinh ở bản build app kế tiếp — cùng nhịp bảo trì như hôm nay.

## Rủi ro phải kiểm chứng trước khi đảo default

1. Safari 27 đăng ký và load appex hand-assembled giống appex build bằng
   xcodebuild. Cấu trúc bundle là public, nhưng phải chứng minh sống: batch-test
   10 extension thật + health check `pluginkit` máy thật.
2. Parity hành vi stub: nguồn stub là chính template packager sinh hôm nay,
   compile một lần rồi freeze; hai lần convert phải cho stub cùng Mach-O UUID
   với template.
3. Đường update: app cũ build bằng xcodebuild được thay bằng app assembled cùng
   bundle id — verify re-sign, keep-settings, health check.
4. Universal: Intel chạy được trên macOS 15–26 như đường hiện tại
   (`lipo -archs` trên stub template).

## Trạng thái triển khai

- Phase 1 (2026-12-11): `HostTemplate/`, `HostTemplate.swift`, cờ
  `--packaging`/`--host-template`, stage template trong `project.yml`, tests và
  batch-test. Xanh — Tester 8/8 AC, QC SHIP; bằng chứng sống ở
  [../constraints.md](../constraints.md) C1 và
  [báo cáo tester](../../plans/reports/tester-261211-2228-template-phase1-verify.md).
- Phase 2 (2026-12-11): default đảo sang `template`, C1 viết lại, docs và thông
  điệp UI theo vai trò mới (Xcode chỉ còn để tạo chứng chỉ). Route
  `--packaging xcode` vẫn là fallback hợp lệ.

Kế hoạch và phân công: [plans/261211-2033-xcode-free-packaging/plan.md](../../plans/261211-2033-xcode-free-packaging/plan.md).
