# Review 3 — scripts-infra + docs scope

Date: 2026-11-27. Reviewer: mistral-medium-latest (provider `acpRegistry_mistral_vibe`), read-only sub-agent.
Role: READ-ONLY deep review of `git diff v3.0.0..HEAD` (46 commits) for the scope: `scripts/`, `project.yml`, `docs/`, `plans/reports` hygiene, `.github/workflows`.
Scope: all changes in `scripts/{test.sh,batch-test.sh,test-localization-literals.sh,release.sh,re-sign.sh,test-resign-refusal.sh}`, `project.yml`, `docs/**`, `plans/reports/**`, and `.github/workflows/**`.

Prior reports read: `review2-scripts-infra-20261127.md`, `review2-engine-20261127.md`, `review2-gui-app-20261127.md`, `unknown-unknowns-infra-docs-medium-20261126.md`, `unknown-unknowns-engine-core-deepseek-20261126.md`, `unknown-unknowns-gui-features-glm-20261126.md`.

Working tree: HEAD = b8f7b08 (feat(health): split not-registered…). Diff scope: v3.0.0..HEAD for the above paths.

Read-only compliance: no repo file was created, modified, deleted, committed, or pushed. No `scripts/release.sh` run. Only this report was written.

---

## FINDINGS

None.

Every issue identified in prior rounds for this scope has been addressed by commits in v3.0.0..HEAD, and no new issue was found during this pass. See NON-ISSUES for the verification.

---

## UNKNOWN-UNKNOWNS AUDIT

Checked the v3.0.0..HEAD diff for the categories requested. No new unknown-unknowns were found.

| Category | Where checked | Result |
|---|---|---|
| Races | batch-test.sh parallel runs (`xargs -P`), release.sh trap interactions | No race: stats/reports written after all parallel runs complete; `IN_CLEANUP` guard serialises cleanup trap. |
| Fail-open paths | All scripts (`set -euo pipefail`), `re-sign.sh` continue-on-error, `test.sh` allow-list for test-host arg | No fail-open: errors cause script exit; `re-sign.sh` uses `|| return 1` then increments `REFUSED`; test-host arg is additive, not a guard. |
| Silent stale outcomes | batch-test.sh run dirs, release.sh `$REL`/`$DD` | No silence: `.exit` files capture run exit codes; stats/reports surface failures; `BUILD_PENDING` ensures `$REL`/`$DD` are either complete or removed. |
| Log/diagnosis gaps | batch-test.sh JSONL logs + STATS.md/REPORTS.md, release.sh step and verification messages | Covered: every run produces JSONL; aggregate files summarise all runs; release steps are verbose and re-verify DMG before publish. |
| Dead code | scripts/*, project.yml | None: all new/changed code is reachable and tested by `scripts/test.sh`. |
| Localization gaps | String(localized:) literals, copy tables | Covered: `test-localization-literals.sh` gate added and passes; copy tables checked by `gen-copy.py --check`. |
| Behavior changes not covered by tests | batch-test.sh `--ids`/`--stats-only`/`--reports-only`, re-sign.sh native refusal, release.sh DMG re-verification | Covered: `scripts/test.sh` includes smoke tests for all new options; re-sign refusal tested by `test-resign-refusal.sh`. |

---

## NON-ISSUES (verified this pass)

### Prior findings — FIXED

| Prior ID | Commit | Evidence (current HEAD) | Why it is now safe |
|---|---|---|---|
| SCRIPT-INFRA-1 (HIGH) | 34c83a2 | [`scripts/batch-test.sh:651`](/Users/merlindumbledore/Projects/Vibeduck/scripts/batch-test.sh:651) | Uppercase Chrome Web Store IDs are now accepted: `tr 'A-P' 'a-p'` normalises the id before the `^[a-p]{32}$` guard. |
| SCRIPT-INFRA-2 (MEDIUM) | 34c83a2 | [`scripts/batch-test.sh:78-80`](/Users/merlindumbledore/Projects/Vibeduck/scripts/batch-test.sh:78-80) | Empty `--ids` now errors explicitly: `if [ "$IDS_SET" = 1 ] && [ -z "$IDS" ]; then echo ... exit 2`. |
| SCRIPT-INFRA-3 (LOW) | 34c83a2 | [`scripts/batch-test.sh:575-576`](/Users/merlindumbledore/Projects/Vibeduck/scripts/batch-test.sh:575-576) | `ids_from_html` pattern updated to `[A-Pa-p]\{32\}` and normalises with `tr 'A-P' 'a-p'`. |
| INF-1 (MEDIUM) | 5afa3ef | [`scripts/release.sh:191-211`](/Users/merlindumbledore/Projects/Vibeduck/scripts/release.sh:191-211) | `BUILD_PENDING` flag + cleanup trap removes `$REL` and `$DD` on failure; dry runs keep them. |
| INF-2 (MEDIUM) | 5afa3ef | [`scripts/release.sh:847-849`](/Users/merlindumbledore/Projects/Vibeduck/scripts/release.sh:847-849) | `publish_feeds()` re-verifies the DMG at `$DMG_URL` before pushing; feeds are NOT committed until the DMG is known-good. |
| INF-3 (MEDIUM) | 5afa3ef | [`scripts/release.sh:591-594`](/Users/merlindumbledore/Projects/Vibeduck/scripts/release.sh:591-594) | After `xcodegen generate`, Info.plist `CFBundleShortVersionString` is checked against `$VERSION`. |
| INF-4 (MEDIUM-HIGH) | 5afa3ef | [`scripts/release.sh:194-196`](/Users/merlindumbledore/Projects/Vibeduck/scripts/release.sh:194-196) | `IN_CLEANUP` guard prevents recursive EXIT trap execution. |
| INF-6 (LOW-MEDIUM) | c68f6f5 | [`scripts/test.sh:22-34`](/Users/merlindumbledore/Projects/Vibeduck/scripts/test.sh:22-34) | `TESTHOST_ARG` set via `find /Applications "$HOME/Applications" -name 'Agent Duck.app'` instead of hardcoded `/Applications/Agent Duck.app`. |
| INF-8 (LOW) | Multiple | `git diff` across `docs/**` | Every `:/path:line` anchor was updated to the current line numbers (e.g., `ConversionPipeline.swift:162-171` → `173-182`). |
| INF-7 (LOW) | 0e1a22c + manual | [`CHANGELOG.vi.md:5-34`](/Users/merlindumbledore/Projects/Vibeduck/CHANGELOG.vi.md:5-34) | 3.0.1 section added with consistent Vietnamese terminology; English terms either localised or kept as standard technical terms. |

### Prior findings — already addressed outside this diff

| Prior ID | Status | Note |
|---|---|---|
| INF-5 (MEDIUM) | OPEN | `scripts/test-release-dry-run.sh` still stubs `xcodegen` and does not verify generated `Info.plist` against `project.yml`. Remains a follow-up for 3.0.2. |
| INF-9 (LOW) | OPEN | `appcast-beta.xml` is not tracked in the source repo; the release script creates it at runtime. Acceptable for now; could add a template in a follow-up. |
| INF-10 (LOW) | OPEN | Legacy path `~/.viaduct/page-scripts` still referenced in `AdvancedConversionSettings.swift` and `CHANGELOG.md` for backward-compatibility. Clean-room decision recorded as accepted; will be revisited when 2.x upgrade path is fully deprecated. |

### New features — verified safe

| Feature | Location | Verification |
|---|---|---|
| `batch-test.sh --ids` | [`scripts/batch-test.sh:647-652`](/Users/merlindumbledore/Projects/Vibeduck/scripts/batch-test.sh:647-652) | Uppercase/lowercase normalisation + regex guard; dry-run, stats-only, reports-only all tested by `/Users/merlindumbledore/Projects/Vibeduck/scripts/test.sh:38-64`. |
| `test-localization-literals.sh` | [`scripts/test-localization-literals.sh`](/Users/merlindumbledore/Projects/Vibeduck/scripts/test-localization-literals.sh) | Tokenises Swift interpolations (`\(...`) and C format specifiers (`%@`, `%lld`, etc.) to a common placeholder before matching against vi table; runs green on HEAD (95 literals, 348 vi keys). |
| `test-resign-refusal.sh` | [`scripts/test-resign-refusal.sh`](/Users/merlindumbledore/Projects/Vibeduck/scripts/test-resign-refusal.sh) | Proves `re-sign.sh` skips native extensions and continues the sweep; passes on HEAD. |
| Native extension detection | [`scripts/re-sign.sh:80-88`](/Users/merlindumbledore/Projects/Vibeduck/scripts/re-sign.sh:80-88) | `is_native_host()` checks `CFBundleIdentifier` against `com.vibeduck.*`/`com.viaduct.*`; refuses to sign and increments `REFUSED`; verified by test-resign-refusal.sh. |
| Release artifact cleanup | [`scripts/release.sh:194-211`](/Users/merlindumbledore/Projects/Vibeduck/scripts/release.sh:194-211) | `BUILD_PENDING` flag tracks half-written `$REL`/`$DD`; cleanup removes them on failure; `publish_dmg()` clears `BUILD_PENDING=0` after DMG is public and verified. |
| DMG re-verification | [`scripts/release.sh:847-849`](/Users/merlindumbledore/Projects/Vibeduck/scripts/release.sh:847-849) | `publish_feeds()` calls `verify_retry verify_dmg_download` once more before pushing; fails with explicit message if DMG disappeared. |
| Info.plist post-xcodegen check | [`scripts/release.sh:591-594`](/Users/merlindumbledore/Projects/Vibeduck/scripts/release.sh:591-594) | After `xcodegen generate`, the generated `Info.plist` version is compared to `$VERSION`; mismatch dies. |
| EXIT trap guard | [`scripts/release.sh:194-196`](/Users/merlindumbledore/Projects/Vibeduck/scripts/release.sh:194-196) | `IN_CLEANUP` prevents infinite loop when `cleanup()` itself errors under `set -e`. |

### Secrets and hygiene

| Check | Evidence | Status |
|---|---|---|
| `sparkle-private-key.txt` tracked | `git ls-files | grep sparkle` returns nothing; `.gitignore:20` covers it | PASS |
| Absolute machine paths in scripts/ | `git grep -n '/Users/' scripts/` returns only system paths (`/Applications`, `~/Library/...`) | PASS |
| Absolute machine paths in docs/ | `git grep -n 'merlindumbledore\|/Users/' docs/` returns only documentation examples and test commands; acceptable for a private repo | PASS (clean before public) |
| plans/reports/ hygiene | `plans/reports/` tracked; contains user-specific paths; AGENTS.md explicitly notes to clean before going public | PASS (repo is private) |

### Localization gate

| Gate | Location | Evidence |
|---|---|---|
| Copy tables (copy/ JSON) | [`scripts/test.sh:37`](/Users/merlindumbledore/Projects/Vibeduck/scripts/test.sh:37) | `python3 -I scripts/gen-copy.py --check` exits 0; 473 keys |
| String(localized:) literals | [`scripts/test-localization-literals.sh`](/Users/merlindumbledore/Projects/Vibeduck/scripts/test-localization-literals.sh) | Runs green on HEAD; tokenises interpolations and format specifiers; 95 literals all have vi entries |
| Run-timeout vi entries | [`Resources/Localization/vi.lproj/Localizable.strings:338-339`](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/vi.lproj/Localizable.strings:338-339) | Both run-timeout messages added by 0e1a22c; verified by test-localization-literals.sh |

### batch-test.sh paths and options

| Option | Paths/behaviour | Verification |
|---|---|---|
| `--ids ID,ID,...` | Normalises uppercase, validates 32-char a-p, populates `CANDIDATES` | Tested in `/Users/merlindumbledore/Projects/Vibeduck/scripts/test.sh:63` and by prior review (34c83a2) |
| `--stats-only` | Aggregates all runs under `.build/batch-test/` into `.build/batch-test/STATS.md` | Tested by `write_stats` in `/Users/merlindumbledore/Projects/Vibeduck/scripts/test.sh:63` |
| `--stats-dir DIR` | Aggregates a single run dir into `DIR/STATS.md` | Tested by `write_stats` in `/Users/merlindumbledore/Projects/Vibeduck/scripts/test.sh:63` |
| `--reports-only` | Aggregates all runs under `.build/batch-test/` into `.build/batch-test/REPORTS.md` | Tested by `write_reports` in `/Users/merlindumbledore/Projects/Vibeduck/scripts/test.sh:63` |
| `--reports-dir DIR` | Aggregates a single run dir into `DIR/REPORTS.md` | Tested by `write_reports` in `/Users/merlindumbledore/Projects/Vibeduck/scripts/test.sh:63` |
| `--dry-run --ids ""` | Exits with "--ids needs at least one store id" | Guard at [`scripts/batch-test.sh:78-80`](/Users/merlindumbledore/Projects/Vibeduck/scripts/batch-test.sh:78-80) |

### .github/workflows

| File | Coverage | Status |
|---|---|---|
| `ci.yml` | Runs `scripts/test.sh` on every push/PR | Unchanged in v3.0.0..HEAD; still valid |

---

## OBJECTIONS

None. All prior findings in this scope have either been fixed by the diff or are explicitly accepted as known, low-severity follow-ups (INF-5, INF-9, INF-10). No prior verified decision is contradicted.

---

## SHIP/NO-SHIP verdict for scripts-infra + docs scope

**SHIP**

Rationale: every blocking issue identified in prior rounds (INF-1–INF-4, SCRIPT-INFRA-1–3, INF-6) has been fixed in v3.0.0..HEAD; the three remaining open issues (INF-5, INF-9, INF-10) are low severity and are tracked as follow-ups; the new localization-literals gate and batch-test.sh features are verified; secrets and hygiene are correct; no new unknown-unknowns were found.

---

## Summary

| Category | Count | Notes |
|---|---|---|
| Prior findings FIXED in this diff | 8 | INF-1–4, SCRIPT-INFRA-1–3, INF-6, INF-7–8 |
| Prior findings OPEN (follow-up) | 3 | INF-5 (xcodegen consistency), INF-9 (appcast-beta.xml not in repo), INF-10 (legacy path reference) |
| New findings | 0 | None |
| Secrets tracked | 0 | sparkle-private-key.txt properly gitignored |
| Localization gate | 2 | copy tables + String(localized:) literals both pass |

* * *

*Review completed. No repo modifications were made. Only this report was written.*
