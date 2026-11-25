---
title: "Documentation chi tiet: huong dan nguoi dung + tai lieu tung feature + folder tong hop"
status: done
created: 2026-11-25
completed: 2026-11-25
---

## Outcome

Repo co bo tai lieu ky thuat noi bo (docs/architecture, specs, adr, runbook, constraints,
risk-register) nhung **thieu hai lop tai lieu**: (1) huong dan su dung cho nguoi dung cuoi
(user-guide, tieng Viet), (2) tai lieu chi tiet cho tung feature trong `Sources/Features/`
(22 thu muc, hien khong co tai lieu nao). Muc tieu dot nay: viet xong hai lop do, cap nhat
ban do `docs/README.md`, moi tai lieu ket thuc bang muc kiem chung bang lenh chay duoc.

## Scout 2026-11-25 (bang chung)

- `docs/` hien co: README.md, adr/ (5), architecture/ (4), runbook/ (1), specs/ (4),
  constraints.md, risk-register.md — tat ca noi bo ky thuat, tieng Viet, co muc kiem chung.
- Root `README.md` da bao phu install/build/release o muc co ban nhung khong co user-guide
  day du (FAQ, troubleshooting, huong dan tung man hinh).
- `Sources/Features/` co 22 feature: About, Advanced, AgentMode, Animation, BatchConvert,
  ChromeImport, CompatibilityCheck, ExtensionDetail, Health, Intro, KeepSettings, Language,
  Main, Migration, Resign, SafariAlternatives, Setup, Shared, Shortcuts, Sound, StoreButton
  (+ AgentChrome trong Main). Khong feature nao co doc rieng.
- Quy uoc viet doc (docs/README.md "Quy uoc cua bo tai lieu nay"): tieng Viet, thuat ngu
  ky thuat giu nguyen tieng Anh, moi doc ket thuc bang muc kiem chung voi lenh chay duoc,
  so dong/duong dan (`File.swift:127`) la mot phan cua khang dinh, ghi ro trang thai
  "xong/chua/code chet".

## Pham vi

### Lam

1. `docs/user-guide/` — huong dan nguoi dung cuoi bang tieng Viet:
   - `README.md` (index + doi tuong doc)
   - `cai-dat-va-lan-chay-dau.md` (tai DMG, Gatekeeper "khong the xac minh", Xcode,
     lan mo dau, nang cap tu ban cu)
   - `convert-extension.md` (keo tha .crx/.zip/.xpi/thu muc, dan link Chrome Web Store,
     batch import tu Chrome/Brave/Arc/Edge/Vivaldi/Opera, ket qua + report, queue)
   - `suc-khoe-ky-lai-go-cai.md` (health check, Fix All, re-sign, canh bao cert het han,
     go sach extension, cai lai extension Safari "Add to Safari")
   - `cai-dat-va-che-do.md` (Settings tat ca tab, ngon ngu, agent mode vs standard mode,
     debug/page scripts, phim tat, nang cao)
   - `hoi-dap-su-co.md` (FAQ + troubleshooting: thieu Xcode, khong ky duoc, Safari khong
     nhan extension, loi engine, log o dau)
2. `docs/features/` — mot file cho moi feature (kebab-case), noi dung chuan:
   ten feature, hanh vi nguoi dung thay duoc, file nguon chinh (kem `File.swift:line`),
   luong trang thai, cach kiem chung bang lenh.
   - `README.md` (ban do feature, phu luc map)
3. Cap nhat `docs/README.md`: them hai bang "Huong dan nguoi dung" va "Tai lieu feature"
   vao ban do, them hang vao bang "Doc theo thu tu nao".
4. Root `README.md`: them mot dong o muc "Ben trong can cu" hoac sau link `docs/` de chi
   toi `docs/user-guide/` cho nguoi dung cuoi.

### Khong lam

- Khong sua bat ky doc ky thuat hien co (architecture/specs/adr/runbook/constraints/risk).
- Khong viet tai lieu tieng Anh rieng — app ho tro VI/EN nhung bo doc noi bo la tieng
  Viet; user-guide cung tieng Viet (xem lai neu can ban EN sau).
- Khong noi "da notarize" o bat ky dau nao (xem AGENTS.md muc Bao mat).
- Khong them ten doi thu canh tranh vao tai lieu moi; chi nhac "ban cu 1.4.0" trong
  ngu canh migration nhu README hien dang lam (clean-room ADR-0005).
- Khong commit; chi tao/sua file trong worktree hien tai.

## Rang buoc

- Moi tai lieu moi ket thuc bang muc "Cach kiem chung tai lieu nay con dung" voi lenh
  chay duoc trong repo (grep/ls/swift test), kem ky vong dau ra trong comment.
- Moi khang dinh co `duong/dan/File.swift:line` phai duoc kiem tra that truoc khi viet.
- Khong sua code, khong sua test, khong sua `Tests/ConversionPipelineTests.swift`.
- Khong ghi chu so plan/audit vao noi dung tai lieu (quy tac Stable Code Artifacts).

## Phan cong (nhan vien song song, vung file rieng)

| Nhan vien | File cua minh |
|---|---|
| user-guide | `docs/user-guide/**` (6 file) |
| fd-convert-flow | `docs/features/README.md`, `main.md`, `batch-convert.md`, `chrome-import.md`, `compatibility-check.md`, `extension-detail.md`, `safari-alternatives.md` |
| fd-lifecycle | `docs/features/keep-settings.md`, `store-button.md`, `setup.md`, `intro.md`, `migration.md` |
| fd-health-sign | `docs/features/health.md`, `resign.md`, `shortcuts.md`, `shared.md` |
| fd-shell | `docs/features/agent-mode.md`, `advanced.md`, `about.md`, `language.md`, `sound.md`, `animation.md` |
| PM (toi) | `plans/261125-0000-docs-chi-tiet/plan.md`, cap nhat `docs/README.md` + root `README.md` sau khi nhan vien xong |

## Tieu chi chap nhan

- Moi file moi ton tai, link trong `docs/README.md` va `docs/features/README.md` khong bi gay.
- Moi doc co muc kiem chung; PM chay thu it nhat 5 lenh kiem chung moi nhom va thay xanh.
- `grep -rn "TODO\|FIXME" docs/user-guide docs/features` tra ve rong.
- Khong co emoji trong tai lieu moi (theo phong cach docs/ hien tai).
- Moi chuoi giao dien trich dan trong user-guide phai khop voi `Resources/Localization/copy/*.json` hoac `*.lproj/Localizable.strings`.

## Verification (PM)

- `ls docs/user-guide docs/features` day du 6 + 23 file.
- Link check: moi link `.md` noi bo trong docs/ resolve dung (script tuong tu docs/README).
- Chay mau lenh kiem chung: `grep -c "func test" Tests/ConversionPipelineTests.swift` = 4, `swift test --package-path Engine` xanh, cac grep tham chieu file:line trong tai lieu moi dung.
- `bash scripts/test.sh` van xanh (doc-only change, nhung xac nhan khong cham code).

## Rollback

Doc-only: `git checkout -- docs/ README.md` (neu can) va xoa thu muc moi. Khong anh huong build.

## Status 2026-11-25 (sau khi 5 nhan vien hoan tat)

- user-guide DONE: 6 file trong `docs/user-guide/` (README + 5 chuong), chuoi UI doi chieu bang copy (0 lech), moi muc kiem chung da tu chay xanh.
- fd-convert-flow DONE: `docs/features/README.md` (ban do 22 hang: 21 thu muc + AgentChrome) + 6 file luong convert.
- fd-lifecycle DONE: keep-settings, store-button, setup, intro, migration (5 file).
- fd-health-sign DONE: health, resign, shortcuts, shared (4 file). Phat hien ghi ro trong health.md: key `invalidSignature` chua co trong vi.lproj, vong scan chua co test (trang thai "chua").
- fd-shell DONE: agent-mode, advanced, about, language, sound, animation (6 file). Phat hien ghi ro trong advanced.md: toggle Advanced chua toi engine native, `DebugLog.isAvailable = false`, copy `settings.advanced.engine.subtitle` con sot "Node runtime".
- PM: tao `documentation/` (README tong hop + 7 so do mermaid trong `documentation/diagrams/`), cap nhat `docs/README.md` (bang doc theo thu tu + 3 bang moi) va root `README.md` (link user-guide/features/documentation).
- Verification cua PM: link check toan bo tai lieu moi khong gay; `ls docs/user-guide/*.md | wc -l` = 6; `docs/features` = 22 file; 7 khoi mermaid; khong TODO/FIXME, khong emoji; khong path `~/.viaduct` trong tai lieu moi (da sua 1 cho trong cai-dat-va-che-do.md); chi con ten "Viaduct OpenGUI 1.4.0" dung ngu canh migration nhu README goc; `python3 -I scripts/gen-copy.py --check` ok (473 keys); `grep -c "func test" Tests/ConversionPipelineTests.swift` = 4; `grep -rn "import Vibeduck" Engine/` sach.
- Khong chay `bash scripts/test.sh` (doc-only, thay doi khong cham code/test); cac thay doi code/test dang co trong worktree KHONG phai cua dot nay (xem git status), de nguyen.
- Tong cong: 6 + 22 + 8 file tai lieu moi/chinh sua, 5 nhan vien song song.
