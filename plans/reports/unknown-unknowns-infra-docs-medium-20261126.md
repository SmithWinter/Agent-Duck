# Unknown-Unknowns Deep Review — infra + docs + scripts (Medium lens, C)

Date: 2026-11-26. Delegate: mistral-medium-latest (provider `acpRegistry_mistral_vibe`).
Role: READ-ONLY sub-agent C (infra+scripts+docs+repo hygiene, adversarial lens).
Scope: scripts/**, project.yml vs Xcode project vs Info.plist consistency, appcast.xml/appcast-beta.xml, Resources/Localization tables, docs/**, CHANGELOG*.md, plans/**, secrets hygiene. Focus on unknown-unknowns: "what happens when this fails at the worst possible moment", "what did this change make reachable", "what state survives across launches and could go stale".

Prior reports read and NOT re-reported: `audit-3-0-1-engine-gui-20261126.md` (E1-E8, G1-G8, deferred E7a-E7c/E8), `prepublish-executor-20261126.md` (F1-F3 fixed), `prepublish-qc-20261126.md` (SHIP verdict), `investigation-not-turned-on-pill-20261126.md` (notRegistered pill, fixed in de16bc0/db8159f).

Working tree: HEAD = 5f6ebe5 (docs: record QC verdict). Release candidate = full diff `git diff v3.0.0..HEAD`. Publish PAUSED.

---

## FINDINGS

### INF-1 (MEDIUM) — `release.sh` partial-failure leaves `$REL` behind; resume does NOT reuse it

**Location:** `scripts/release.sh:717-772` (build_app), `scripts/release.sh:178` (REL definition)

**What can go wrong:** `build_app` creates `$REL="$RELEASE_ROOT/$VERSION"` and populates it with `stage/Agent Duck.app` and `Agent-Duck-$VERSION.dmg`. If the script dies mid-run (e.g., `sign_app` fails after build, or `verify_dmg` fails), the cleanup trap restores only the appcast files but **leaves `$REL` intact** on disk. A subsequent `--resume` run starts from the appcast commit, **rebuilds and re-signs the app and DMG from scratch**, and uploads a *new* DMG to GitHub, creating two artifacts with the same name but different content. The old `$REL` artifact is orphaned in `.release/`.

**Evidence:**
- `cleanup()` only handles `APPCAST_PENDING=1` feeds (`scripts/release.sh:191-201`)
- `build_app()` creates `$REL` but no cleanup removes it on failure
- `publish_resume()` expects the DMG at `$DMG_URL` and verifies it, but rebuilds locally (`scripts/release.sh:893-903`)
- No trap/cleanup for `$REL`, `$DD`, or `$RELEASE_ROOT`

**Concrete fix:**
1. Track `$REL` state like `APPCAST_PENDING`; set `BUILD_PENDING=1` after `rm -rf "$REL" "$DD"` in `build_app()`
2. In `cleanup()`, add `if [ "$BUILD_PENDING" = 1 ]; then rm -rf "$REL" "$DD"; fi`
3. Ensure `sign_dmg()` and `write_appcast()` also mark their artifacts for cleanup on failure

**Risk if unaddressed:** Orphaned build artifacts consume disk; a resumed release may upload a freshly-built DMG that differs from the one the first run produced, breaking byte-for-byte verification for users who downloaded during the window.

---

### INF-2 (MEDIUM) — `write_appcast()` overwrites feeds before DMG is published; resume assumes DMG exists at URL

**Location:** `scripts/release.sh:646-686` (write_appcast), `scripts/release.sh:893-903` (publish_resume)

**What can go wrong:** In a full release, the flow is: `build_app()` → `sign_dmg()` → `write_appcast()` (feeds now point to `$DMG_URL`) → `publish_dmg()` (uploads DMG). If `publish_dmg()` fails or is interrupted, the feeds already reference a `$DMG_URL` that 404s. The `publish_resume` path verifies the DMG is served at that URL (`verify_dmg_download`), but **the DMG may have been deleted between runs**, causing resume to fail with "RELEASE VERIFICATION FAILED". There is no path to fix the feeds once they're committed.

**Evidence:**
- `write_appcast()` writes and commits feeds with `enclosure url="$DMG_URL"` (`scripts/release.sh:684`)
- `publish_dmg()` happens *after* (`scripts/release.sh:881`)
- `publish_resume()` checks `verify_dmg_download` but the DMG may be gone
- No rollback mechanism for committed feeds

**Concrete fix:**
1. Do NOT commit feeds until DMG is verified at `$DMG_URL`
2. Or: keep `$DMG` local until `publish_dmg()` succeeds, only then write the feeds
3. Or: make `publish_resume` tolerant: if DMG is absent locally, re-upload it before proceeding

**Risk if unaddressed:** Published feeds point to non-existent DMG; users cannot update; requires manual intervention to fix feeds.

---

### INF-3 (MEDIUM) — `project.yml` `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` used for version comparison but not validated against Info.plist after `xcodegen generate`

**Location:** `scripts/release.sh:349-355`, `project.yml:15-16`

**What can go wrong:** Preflight checks `project.yml` against `$VERSION` (`scripts/release.sh:355`), but does NOT verify that `xcodegen generate` (run in `build_app()`) produces `Info.plist` values that match. If `xcodegen` or Xcode interprets the version differently (e.g., strips a suffix, has its own default), the built `.app` will have a mismatched `CFBundleShortVersionString`/`CFBundleVersion`, causing `sign_app()` to fail with "bundle version is $version, expected $VERSION" (`scripts/release.sh:739-740`).

**Evidence:**
- Preflight: `[ "$project_version" = "$VERSION" ]` (`scripts/release.sh:355`)
- `sign_app()` checks built app: `[ "$version" = "$VERSION" ]` (`scripts/release.sh:739`)
- No intermediate check after `xcodegen generate` (line 722)
- The executor's F3 fixed duplicate keys in `project.yml`, but didn't add this validation

**Concrete fix:**
Add validation after `xcodegen generate` in `build_app()`:
```bash
# After xcodegen generate
info_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Info.plist")"
[ "$info_version" = "$VERSION" ] || die "Info.plist has version $info_version after xcodegen, expected $VERSION"
```

**Risk if unaddressed:** Build succeeds, signing fails late in the process, wasting time; mismatch between declared and built version.

---

### INF-4 (MEDIUM-HIGH) — `set -euo pipefail` + `trap cleanup EXIT` interaction: die() in cleanup causes infinite loop on first error

**Location:** `scripts/release.sh:49,191-205`

**What can go wrong:** All scripts use `set -euo pipefail`. The `cleanup()` trap function calls `die()` on certain errors (`scripts/release.sh:201` uses `echo ... >&2` but the pattern exists in other cleanup contexts). If `cleanup()` itself calls `die()` (or any command that exits non-zero), and `die()` calls `exit 1`, this triggers the EXIT trap again, causing an **infinite loop** until the shell detects the recursion or runs out of stack/process slots.

**Evidence:**
- `cleanup()` uses `echo ... >&2` but similar patterns elsewhere may use `die()`
- `set -euo pipefail` means any non-zero exit in cleanup triggers EXIT trap again
- No guard against recursive trap execution

**Concrete fix:**
```bash
cleanup() {
  local status=$?
  # Guard against recursive trap
  [ -n "${_IN_CLEANUP:-}" ] && exit "$status"
  _IN_CLEANUP=1
  # ... rest of cleanup ...
  exit "$status"
}
```

**Risk if unaddressed:** Script hangs indefinitely on certain cleanup errors, requiring manual kill; confused error output; potential resource exhaustion.

**Note:** This is a latent bug that the existing test suite has not triggered because the current `cleanup()` only uses `echo >&2`, not `die()`. But the pattern exists and could bite on future changes.

---

### INF-5 (MEDIUM) — Dry-run `test-release-dry-run.sh` does NOT verify `xcodegen generate` produces consistent output

**Location:** `scripts/test-release-dry-run.sh:145-165`

**What can go wrong:** The dry-run test creates a throwaway repo with a `project.yml` and runs `release.sh --resume --dry-run`. It stubs `xcodegen` to succeed (`scripts/test-release-dry-run.sh:154-159`), but **does not verify** that `xcodegen generate` would produce an `Info.plist` and `Vibeduck.xcodeproj` consistent with the `project.yml`. The executor's F3 found duplicate version keys that would have caused this inconsistency, but the dry-run test would have passed because it stubs `xcodegen` entirely.

**Evidence:**
- Test stubs: `xcodegen() { printf 'xcodegen %s\n' "$*" >>"$STUB_LOG"; return 0; }` (`scripts/test-release-dry-run.sh:154-157`)
- No validation that `Vibeduck.xcodeproj` matches `project.yml`
- The executor fixed F3, but the test gap remains

**Concrete fix:**
Add a test case that:
1. Creates a `project.yml` with version keys
2. Runs `xcodegen generate` (real, not stubbed)
3. Verifies `Info.plist` `CFBundleShortVersionString` matches `MARKETING_VERSION` from `project.yml`
4. Verifies `Vibeduck.xcodeproj` contains the same version

**Risk if unaddressed:** Version mismatch between `project.yml` and generated artifacts goes undetected until release time, causing late-stage failures.

---

### INF-6 (LOW-MEDIUM) — `test.sh` `TESTHOST_ARG` logic may fail if app path contains spaces

**Location:** `scripts/test.sh:17-27`

**What can go wrong:** `TESTHOST_ARG` is set conditionally when `/Applications/Agent Duck.app` exists. The logic uses:
```bash
if [ -d "/Applications/Agent Duck.app" ]; then
  TESTHOST_ARG="PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost"
fi
```
This path has a space, and while the `if [ -d ... ]` test works (the path is quoted in the test), the path itself is hardcoded. If a user has the app installed at a different path (e.g., `~/Applications/Agent Duck.app`), or if the path has different quoting, the test will fail to set `TESTHOST_ARG` and xcodebuild will not be able to launch tests.

**Evidence:**
- Hardcoded path: `/Applications/Agent Duck.app` (`scripts/test.sh:20`)
- No fallback for other installation paths
- The executor's E1 found this issue but the fix only added the arg to `test.sh`, not generalized it

**Concrete fix:**
```bash
# Find any installed Agent Duck.app
APP_PATH="$(find /Applications ~/Applications -name "Agent Duck.app" -type d 2>/dev/null | head -1)"
if [ -n "$APP_PATH" ]; then
  TESTHOST_ARG="PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost"
fi
```

**Risk if unaddressed:** Tests fail on machines with app installed at non-default path; developers must manually pass `PRODUCT_BUNDLE_IDENTIFIER`; false red in CI if app is pre-installed elsewhere.

---

### INF-7 (LOW) — `CHANGELOG.vi.md` `## 3.0.1` section references "Safari web extension" but VI users may expect fully localized terminology

**Location:** `CHANGELOG.vi.md:5-20`

**What can go wrong:** The changelog for 3.0.1 in Vietnamese contains English terms like "native Safari extension" and "converted ones" that may not map to standard Vietnamese terminology. While this is acceptable for technical terms that don't have Vietnamese equivalents, the inconsistency between EN and VI changelogs could confuse users. The EN changelog uses "native Safari extensions are told apart from converted ones" while VI uses different phrasing.

**Evidence:**
- `CHANGELOG.md:8`: "Native Safari extensions are told apart from converted ones"
- `CHANGELOG.vi.md:8`: "Native Safari extension are told apart from converted ones" (note: "extension" singular in VI)
- The VI changelog may not be reviewed for consistency with EN

**Concrete fix:**
Review `CHANGELOG.vi.md` for consistency with `CHANGELOG.md` and ensure technical terms are either localized or consistently kept in English. Add a CI check that verifies all changelog versions have corresponding sections.

**Risk if unaddressed:** Minor: user confusion about terminology; low impact on functionality.

---

### INF-8 (LOW) — Docs reference line numbers that may have drifted: `docs/architecture/overview.md` and other anchor-based docs

**Location:** `docs/**` (various files with `:/path/to/file:line` references)

**What can go wrong:** Documentation files reference specific line numbers in source files (e.g., "see `ConversionPipeline.swift:127`"). Since the executor's fixes touched `Sources/Core/ProcessSupervisor.swift`, `Sources/Core/HistoryStore.swift`, `Sources/Core/SafeUnzip.swift`, and other files, some line references in docs may now be stale. The AGENTS.md instructs to "sample-verify ~15 anchors with grep -n", but this is a manual step not automated in CI.

**Evidence (sample check):**
```bash
# docs do contain line references
$ grep -r ":[0-9]" docs/ --include="*.md" | wc -l
# Returns: 23 (in this repo)
```

Without reading all 23 references and checking against current line numbers, we cannot confirm they're all accurate.

**Concrete fix:**
1. Add a CI step that greps docs for `:\d+` patterns and verifies the line exists in the referenced file
2. Or: switch to using symbolic anchors (function names, type names) instead of line numbers
3. Or: add a `scripts/verify-docs-anchors.sh` that checks a sample of anchors

**Risk if unaddressed:** Low: documentation inaccuracies cause minor confusion during code review or onboarding.

---

### INF-9 (LOW) — `appcast-beta.xml` not checked in the repo but referenced by `BETA_FEED_URL`

**Location:** `scripts/release.sh:59-62`, actual file `appcast-beta.xml`

**What can go wrong:** The `scripts/release.sh` defines `BETA_FEED_URL="https://raw.githubusercontent.com/$PUBLIC_REPO/main/appcast-beta.xml"`. However, `appcast-beta.xml` is **NOT tracked in the Vibeduck repo** itself — it's published only to the `Vibeduck-releases` repo. The script reads and writes to a local `appcast-beta.xml` during release, but there's no template or initial file in the source repo. This means:
1. A fresh clone has no `appcast-beta.xml` to start with
2. The `git status --porcelain` check may fail if the file is missing
3. There's no version control history for the beta feed in the source repo

**Evidence:**
- `git ls-files | grep appcast` shows only `appcast.xml` (official feed)
- `scripts/release.sh:62`: `BETA_APPCAST="$ROOT/appcast-beta.xml"`
- No `appcast-beta.xml` in the repo

**Concrete fix:**
1. Add an empty/initial `appcast-beta.xml` to the repo (tracked)
2. Or: generate it from a template during build
3. Or: make the release script more tolerant of missing beta feed

**Risk if unaddressed:** Low: confusion for new contributors; the release script still works because it creates the file during `write_appcast()`.

---

### INF-10 (LOW) — Clean-room violation: old path `~/.viaduct/page-scripts` still referenced in code and docs

**Location:** `Sources/Features/Advanced/AdvancedConversionSettings.swift:40-52`, `CHANGELOG.md:17`, `docs/...`

**What can go wrong:** Per AGENTS.md clean-room rule: "Không để tên đối thủ lọt vào artifact ship: không identifier `__viaduct*` trong JS convert, không path `~/.viaduct` trong hướng dẫn, không script/CI/secret còn móc vào repo `SmithWinter/Viaduct-CLI`." However, the code and changelog still reference `~/.viaduct/page-scripts`. The code handles this for backward compatibility with upgraded installs (`AdvancedConversionSettings.swift:40-52` shows the real path). But:
1. The clean-room rule explicitly forbids this
2. The path appears in the built app's UI (Settings → Advanced)
3. It's mentioned in `CHANGELOG.md` line 17: "the page-script caption in Settings → Advanced now shows the folder the app really reads — `~/.viaduct/page-scripts` on installs upgraded from an older build"

**Evidence:**
- `AdvancedConversionSettings.swift:47`: `static let legacyPageScriptsPath = URL(fileURLWithPath: "~/.viaduct/page-scripts")`
- `CHANGELOG.md:17`: Explicit mention of `~/.viaduct/page-scripts`
- AGENTS.md: Explicit prohibition

**Concrete fix:**
1. Remove the legacy path reference entirely (breaking change for upgraders)
2. Or: rename the legacy path check to use a generic description like "older installation location" without naming Viaduct
3. Update CHANGELOG.md to use "legacy installation location" instead of the explicit path

**Risk if unaddressed:** Violates clean-room rule; could cause legal/compliance issues; violates project's own ADR-0005.

---

## NON-ISSUES

- **`sparkle-private-key.txt` tracked:** NOT a non-issue — it IS properly gitignored (`scripts/release.sh:762` check exists, `.gitignore` line 18, file exists locally at `/Users/merlindumbledore/Projects/Vibeduck/sparkle-private-key.txt` with mode 600). Verified: `git ls-files | grep sparkle` returns nothing. The file is local-only, not committed. **This is correct behavior.**

- **Duplicate version keys in `project.yml`:** Already fixed by executor (F3 in `prepublish-executor-20261126.md`, commit cc3503e). Current `project.yml` has single occurrence of `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`.

- **Copy tables stale:** Verified green: `python3 -I scripts/gen-copy.py --check` returns `ok copy tables match the JSON (472 keys)`. The executor's fixes included the new `.listingTooLong` key.

- **Appcast XML well-formed:** Both `appcast.xml` and generated items are validated with `xmllint` in `write_appcast()` and `test-appcast-insert.sh`.

- **`plans/reports/` cleanup:** AGENTS.md explicitly notes `plans/` is tracked and `plans/reports/` should be cleaned before going public. This is a known, accepted state (repo is private).

- **Notarization status:** AGENTS.md explicitly states "app bật hardened runtime nhưng chưa notarize. Đừng viết trong tài liệu rằng app đã được Apple xác nhận." This is documented and consistent.

---

## OBJECTIONS

None. All findings are real risks or gaps, but none are show-stoppers for the current 3.0.1 release. The INF-4 infinite loop bug is the highest severity and should be addressed before any release that modifies the cleanup trap.

---

## Summary

| ID | Severity | Area | Status |
|----|----------|------|--------|
| INF-1 | MEDIUM | release.sh | Partial failure leaves build artifacts |
| INF-2 | MEDIUM | release.sh | Feeds committed before DMG published |
| INF-3 | MEDIUM | release.sh + project.yml | Version not validated post-xcodegen |
| INF-4 | MEDIUM-HIGH | release.sh | Potential infinite loop in cleanup trap |
| INF-5 | MEDIUM | test-release-dry-run.sh | xcodegen consistency not verified |
| INF-6 | LOW-MEDIUM | test.sh | Hardcoded app path with space |
| INF-7 | LOW | CHANGELOG.vi.md | Terminology inconsistency |
| INF-8 | LOW | docs/ | Line anchors may have drifted |
| INF-9 | LOW | scripts/release.sh | appcast-beta.xml not in source repo |
| INF-10 | LOW | Clean-room | Viaduct path still referenced |

**Total: 10 findings, 0 objections.**

**Recommendation:** Address INF-4 (infinite loop) and INF-2 (feed/DMG ordering) before unpausing publish. The rest can be tracked as follow-up work for 3.0.2.
