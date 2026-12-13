# Review 2 — engine scope (3 new fixes + prior U findings + new unknowns)

Date: 2026-11-27. Reviewer: `deepseek-v4-1-flash-1017` (provider `acpRegistry_mistral_vibe`), review sub-agent, **read-only**.
Scope: `2292da4` (Inflate), `c68f6f5` (XcodeProject descent), `8b40e65` (web_accessible_resources warn-only) line by line; status of U1/U4/U7 (plus U2/U5/U6, which I verified while there); new unknown-unknowns in `EngineArchive`, `EngineCore` (Emit, Packaging, XcodeProject, Subprocess) and `EngineManifest`.

Read first: `unknown-unknowns-engine-core-deepseek-20261126.md` (U1–U7), `prepublish-executor-20261126.md` (F1–F3), `unknown-unknowns-gui-features-glm-20261126.md`, `unknown-unknowns-infra-docs-medium-20261126.md`.

Read-only compliance: no repo file created, modified or deleted except this report. No commit, tag, push, `scripts/release.sh`, no CRX download. Probes were standalone Swift programs under `/tmp/duckrev2/` (deleted-at-the-end throwaways, listed in the appendix) plus one filtered test run:

```
cd Engine && swift test --filter "ArchiveTests|EmitTests|XcodeProjectTests"
  Executed 40 tests, with 0 failures (0 unexpected)   [09:48, load avg 31]
```

---

## FINDINGS

### E-1 — MEDIUM: the warn-only carve-out removes the **blocking** gate for any path that is also a `web_accessible_resources` entry, so a missing service worker or content script now converts clean

`Engine/Sources/EngineCore/Emit.swift:222-239`

```swift
let accessible = Set(ReferencedPaths.collectWebAccessible(from: manifest))   // :222
for path in accessible where !exists(path) { …warning… }                     // :223-235
let missing = ReferencedPaths.collect(from: manifest).filter { path in       // :236
    !accessible.contains(path)                                               // :237
        && !exists(path)                                                     // :238
}
guard missing.isEmpty else { throw … .conversionIncomplete … }               // :240-250
```

`collect()` still contains the WAR paths (it re-inserts them at `ReferencedPaths.swift:73-75`), so the subtraction at `:237` is evaluated over a set that includes every non-WAR path too. Any path that appears **both** in a required field and in WAR is therefore dropped from `missing` and never blocks.

Evidence — this collision is not hypothetical, it is in the commit's own test fixture:

- `Engine/Tests/EngineCLITests/EmitTests.swift:196` builds `{"background":{"service_worker":"bg.js"}, "web_accessible_resources":[{"resources":["bg.js","options/news.json"]}]}`. `bg.js` is in the required set *and* in WAR.
- Delete `bg.js` from that zip and the emit stage does not refuse: `collect()` → `["bg.js","options/news.json"]`, `accessible` → `{"bg.js","options/news.json"}`, so `missing` is empty for both and the run proceeds into packaging with a service worker that is not in the appex. (Whether the run then returns `.ok` depends on the packager and the machine; the gate this finding is about has already been passed.) The only trace is a warning, and warnings have **no user-facing surface** — `Sources/Conversion/ConversionPipeline.swift:252-255` deliberately drops `.issue` events from the screen and the log ring, so neither the UI nor "Copy the log" shows it. The report file is the only place it lands.
- The same holds for a content script (`content_scripts[].js`), a popup, or an icon whose path a store extension also lists as web-accessible.

Why it matters: `Emit.swift:209-217` states the check's purpose — "a bundle that installs and then 404s is the worst failure in the pipeline", and its job is to catch a file the **transform/staging** stage dropped. A missing background service worker is the most severe instance of that failure, and it is now the one shape the gate cannot see. Two new tests cover "WAR-only missing ⇒ warn" and "non-WAR missing ⇒ block"; nothing covers the overlap.

Suggested fix (keeps the intent, restores the gate): compute the required set without the WAR block instead of subtracting WAR from the union.

```swift
// ReferencedPaths
public static func collectRequired(from manifest: Manifest) -> [String]  // collect() minus the :73-75 insert
// Emit
let required = ReferencedPaths.collectRequired(from: manifest)
let missing = required.filter { !exists($0) }
```

Then a path in both lists is still blocked, and a WAR-only path still only warns. Regression test: the existing `bg.js` fixture with `bg.js` deleted must be `CONVERSION_INCOMPLETE`.

### E-2 — MEDIUM-LOW: the process-group kill added for U6 never engages; only the 2 s drain deadline is doing the work

`Engine/Sources/EngineCore/Subprocess.swift:145-157`

```swift
private static func signalGroup(_ process: Process, _ signal: Int32) {
    let pid = process.processIdentifier
    if setpgid(pid, pid) == 0 { _ = kill(-pid, signal) }   // :152-153
    else { _ = kill(pid, signal) }                         // :154-155
}
```

Called from the watchdog at `:101` (SIGTERM) and `:103` (SIGKILL, +5 s), i.e. only after `timeout` seconds have elapsed. POSIX allows a parent to `setpgid` a child **only before that child execs**; Foundation's `Process.run()` execs immediately, so at watchdog time the call always fails and the code takes the `kill(pid)` fallback. Measured on this machine (`/tmp/duckrev2/probe3.swift`, child `/bin/sh -c "sleep 20"`, `setpgid` 300 ms after `run()`):

```
setpgid(child, child) after exec -> -1 errno 13 Permission denied
```

Consequences: (a) the hang U6 described **is** fixed — by `_ = drained.wait(timeout: .now() + 2)` at `:128`, which is real and is what the new test measures; (b) a grandchild that inherited the pipe write ends now *survives* the timeout, still holding the pipes, and nothing reaps it. For `safari-web-extension-packager` that means an orphaned `xcodebuild`/`codesign` chain running after the engine gave up, on a bundle the engine may then leave half-written. `Engine/Tests/EngineCLITests/SubprocessTests.swift:31-41` asserts the *duration*, not the group, so no test can see the difference.

Fix: set the group at spawn, not at kill — `posix_spawn` with `POSIX_SPAWN_SETPGROUP` (Foundation exposes nothing for this), or spawn through a helper that calls `setpgid(getpid(), getpid())` before exec. Otherwise delete `signalGroup` and say plainly in the comment that the drain deadline is the whole mitigation, so the next reader does not trust a mechanism that cannot fire.

### E-3 — LOW: `Inflate.raw`'s `written == expectedSize` guard cannot detect an over-long stream for any entry ≥ 64 bytes; the CRC is the only thing refusing it

`Engine/Sources/EngineArchive/Inflate.swift:22-38`. `compression_decode_buffer` returns the **destination capacity** both when the data exactly fills it and when it was truncated, so `capacity = max(expectedSize, 64)` (`:22`) makes `written == expectedSize` (`:33`) satisfiable by a truncated decode whenever `expectedSize >= 64`. Measured (`/tmp/duckrev2/probe2.swift`, a verbatim copy of the guard shape):

```
declared 100, stream inflates 5000 -> written 100, threw false, returned 100 bytes
declared 1                      -> thrown true (written 64 != 1)          # the new test's shape
declared 0, stream inflates 200  -> threw true, written 64                # refused, message says "64 of 0"
declared 0, garbage 4-byte payload -> threw false, written 0              # accepted; used to be corrupt
```

So `testDeflatedEntryProducingTooManyBytesIsRefused` (`ArchiveTests.swift:72-99`) only passes because it declares **1** byte, which puts the decode into the 64-byte scratch floor. For a real declared size the over-run is caught later, by `Zip.swift:81-86`'s CRC — which the archive author writes. Net effect: an honest over-long stream fails with a misleading `checksumMismatch` instead of "produced more bytes"; a crafted one (directory CRC = CRC of the first `expectedSize` bytes; I computed the matching value for the probe) is accepted and silently truncated. No security boundary crosses — the author controls the extracted bytes either way — but the guard and the test both over-claim, and the fourth probe line shows the fix also widened acceptance: a **corrupt** payload on a zero-length entry used to be `corrupt("deflate stream for an empty entry")` and is now accepted.

Fix: one extra byte of capacity makes truncation always visible, and costs nothing:

```swift
let capacity = max(expectedSize, 64) + 1     // a decode that fills it overran; a stream that ends reports its length
```

### E-4 — LOW: zip entry names are decoded as UTF-8 unconditionally, ignoring the UTF-8 flag and the CP437 fallback

`Engine/Sources/EngineArchive/Zip.swift:143` — `String(decoding: bytes[…], as: UTF8.self)`. The general-purpose flag word that carries bit 11 (the UTF-8-name flag) sits at `offset + 8` and is never read at all (`:130` reads the *method* at `offset + 10`), and the Info-ZIP Unicode Path extra field (`0x7075`) is ignored too, so an archive written by a CP437-era Windows tool becomes U+FFFD-filled names on disk. The manifest still names the original bytes, so every affected file then looks missing: blocking `CONVERSION_INCOMPLETE` for an icon or script (`Emit.swift:240`), a bare warning for a WAR entry. No test covers a non-UTF-8 name; `ZipBuilder` only ever writes ASCII.

Severity is low because real Chrome extensions are UTF-8, and the failure is loud rather than silent. Worth one test and a comment, or an explicit "UTF-8 only" line in `docs/specs/transform-contract.md`.

### E-5 — LOW: the WAR warning loop iterates a `Set`, so the report is not deterministic across runs

`Emit.swift:223` — `for path in accessible where …`, with `accessible` a `Set<String>` built from a sorted array (`:222`). Swift's `Set` iteration order depends on the per-process hash seed, so converting the same extension twice writes the same warnings in a different order into `CONVERSION_REPORT.json` (and its Markdown), while every other collection in this file is `sorted()` (`ReferencedPaths.swift:77`, `:115`). The report is an artifact the project treats as diffable evidence (`Engine/Sources/EngineCore/XcodeProject.swift:359-363` makes the same argument for pretty-printed JSON).

Fix: `for path in accessible.sorted() where …`.

### E-6 — LOW: two comments assert a second referenced-paths check that does not exist

`Emit.swift:212-217` says "**Verify runs it again after the packager**, because the packager can drop a file the staging step kept", and the new doc block carries the sentence forward. `Verifier` never touches `ReferencedPaths` (`Engine/Sources/EngineCore/Verify.swift:9-11` says the opposite: "The other two (manifest paths on disk, …) belong to emit"), `checkReferencedPaths` is `private` and has exactly one caller (`Emit.swift:78`), and the stage order is emit → packaging → verify (`Pipeline.swift:115-136`). So nothing inspects the tree after the packager, and the "packager can drop a file" hole the sentence describes is open. This predates `8b40e65`, but that commit rewrote the surrounding comment and re-asserted it.

Fix: either add the second call against `product`'s appex payload (the honest reading of §Stage 7) or delete the sentence from `Emit.swift` and let `Verify.swift`'s version stand.

### E-7 — LOW: `ExtensionModel.missingReferencedPaths()` still documents itself as the emit gate, and now disagrees with it

`Engine/Sources/EngineCore/ExtensionModel.swift:36-42` — "Files the manifest names that are not on disk. Empty is the only healthy value; **the emit stage refuses to build when this is not**." After `8b40e65` that is false for WAR paths, because `referencedPaths` still includes them (`ReferencedPaths.swift:73-75`) while the gate excludes them (`Emit.swift:237`). Only `EmitTests.swift:176-182` calls the method, so this is a documentation trap rather than a behaviour bug — but it is the exact seam a future reader would use to "restore" the check and re-break the store case. (`scriptPaths`/`htmlPaths`, `:32-33`, have no reader at all.)

### E-8 — LOW (code shape): `ReferencedPaths.add` is duplicated verbatim in the two collectors

`ReferencedPaths.swift:19-31` and `:89-99` are the same eleven lines. `collect()`'s correctness now depends on the two normalisers agreeing *exactly*, because `Emit.swift:237` subtracts one set from the other: if a future edit to one closure changes a path's spelling (say, collapsing `a/./b`), that path silently returns to the blocking set — the regression E-1 is about. Make `collectWebAccessible` return the raw strings and have one `normalise` do the work, or have `collectRequired`/`collectWebAccessible` share one private helper.

### E-9 — LOW: `XcodeProject.project(in:)`'s descent prefetches `.isDirectoryKey` and then ignores it

`Engine/Sources/EngineCore/XcodeProject.swift:116-119` asks `contentsOfDirectory` for `.isDirectoryKey`, but the new filter at `:128-133` calls `manager.fileExists(atPath:isDirectory:)` instead — one extra `stat` per directory entry per level, three levels deep, for a value already fetched. Use `entry.resourceValues(forKeys: [.isDirectoryKey])?.isDirectory`. Not a correctness problem; noted because the fix's whole comment is about "real directories" and the prefetched answer is right there.

### E-10 — LOW (unbounded output, new): one issue event + one report row per missing WAR entry, with no cap

`Emit.swift:223-235` emits and records an `Issue` per missing path. `Ledger.record` (`ReportStage.swift:49-62`) appends unconditionally, so a manifest listing N unresolvable WAR entries produces N JSONL lines and N report rows, where the previous code produced at most one error naming six paths. N is bounded only by the manifest size. Side effect worth knowing: every issue is also a log line, so such a manifest can push the 5,000-line ring (`Sources/Conversion/ConversionLog.swift:15`) past its capacity in a single run — which is the reachability U7 was worried about, now reachable from a manifest rather than only from a pathological extension. A cap (`prefix(20)` plus "… and N more") would keep both the report and the ring honest.

---

## Prior findings — status

| id | status | evidence |
|---|---|---|
| **U1** `unzip` exit-2 tolerance read a capped stderr | **FIXED** — `88044fd` | `Sources/Core/SafeUnzip.swift:186` passes `result.truncated`; `:202-206` is `guard !truncated else { return false }`, and the comment states why. Mirrors `listingFailure` (`:102-103`). |
| **U2** installer deleted the working app before copying | **FIXED** — `38b53e7` | `EngineCore/Packaging.swift:391-418` copies into `.vibeduck-install-<uuid>` on the same volume, then `replaceItemAt`/`moveItem`, removing the staging folder on any failure. `EngineCore/Install.swift:75-107` does the same with `ditto`, so both copies of the pattern moved. |
| **U4** re-sign vs store-rebuild race | **FIXED** — `14cefc3` | Both directions are wired: `BulkActions.swift:19` installs `updater.resignInFlight`, `:72-84` folds `vm.isUpdatingExtensions` into `noExternalFlow`, and `ExtensionUpdater.swift:399-406` refuses a rebuild while `resignInFlight()`. The `resignBusy` claim is taken synchronously before the task's first hop (`BulkActions.swift:166-170`), closing the double-click window. |
| **U5** cancelled run leaked its DerivedData workspace | **FIXED** — `efd164c` | `EngineCLI/Runner.swift:107-111` sweeps at run start; `:151-173` removes `vibeduck-engine-*` older than 24 h, injectable for tests. Safe against a live peer: the top-level mtime is set at creation and no run reaches 24 h. |
| **U6** grandchild holding the pipes hangs the drain | **PARTIAL** — `489220a` | Symptom fixed (`Subprocess.swift:128` bounds the drain to 2 s; test at `SubprocessTests.swift:31-41` measures it). Mechanism inert — see **E-2**: `setpgid` after exec cannot succeed. |
| **U7** log ring rotated the attempt marker out | **FIXED** | `ConversionLog.swift:23-27` keeps `attemptStart` outside the ring, `:54-58` sets it in `beginAttempt`, `:73-78` indexes with `dropped` compensation. `ConverterViewModel.swift:243` reads the fixed property. Residual nit: the marker-based `static attemptLines(of:)` (`:83-86`) still encodes the old rule and is now called only by tests (`ConversionQueueFlowTests.swift:423-426`) — worth deleting so it cannot come back. |

---

## NON-ISSUES (checked, with the reason)

1. **U1's `truncated` filter does not over-refuse.** A *complete* complaint stream from an all-symlink archive still returns through `:186` → `toleratedExit2` sees `truncated == false` and every line matching one of the four tolerated prefixes (`:208-214`). Only a stream the capture cap cut is refused, which is the intended direction.
2. **`Inflate`'s scratch buffer cannot over-run or mis-return.** `capacity >= expectedSize` always (`max`), `compression_decode_buffer` never writes past `capacity`, and `Array(output.prefix(expectedSize))` is exact whenever the guard passes. Whether the guard *proves* the stream was complete is E-3; the bounds themselves are sound. `expectedSize` is bounded upstream by `Archive.validate`'s 500 MB sum (`Archive.swift:78-90`) before any decode.
3. **`expectedSize == 0` with a stream that inflates past the 64-byte floor is refused**, not silently accepted: `written == 64 != 0` → `corrupt` (`probe2`, third line). The message ("inflate produced 64 of 0 bytes") reports the scratch floor rather than the true length, which is a wording problem only.
4. **The empty-deflated entry fix is right for real CRX files.** `03 00` decodes to 0 bytes under `COMPRESSION_ZLIB` (measured), `contents` returns `[]`, `CRC32([]) == 0` matches the directory's zero CRC, and `ZipBuilder.addEmptyDeflated` reproduces it faithfully (`payloadOverride`). Test passes.
5. **`XcodeProject.project(in:)` still finds a root-level project.** Level 0 tests `directory` itself (`:121`) before descending; `testProjectIsFoundByExtension` (root-level fixture) stays green.
6. **Symlink cycles cannot hang the descent.** The loop is `for _ in 0..<3` (`:113`), so following a link `fileExists` calls a directory still terminates after three levels. A broken symlink reports `isDirectory == false` and is skipped.
7. **No DerivedData lands inside the searched tree.** `Packaging.swift:237` puts the packager's output in `<workspace>/packaging`, and DerivedData in `<workspace>/build` (`:277-280`), so the widened descent cannot wander into a build directory and return a stale project.
8. **The `.xcodeproj` exclusion in the new filter is required, not defensive.** Without `entry.pathExtension != "xcodeproj"` the search would descend into the project bundle itself and never match the bundle as the answer. Keeping the exclusion is what makes the dotted-app-name case work.
9. **`web_accessible_resources` parsing covers the shapes Chrome ships.** MV2 `string[]` (`:105-107`), MV3 `[{resources: [...]}]` (`:109-111`), and a bare string (`:102-104`); a nested non-string resource is skipped by the `stringValue` guard instead of crashing. Globs (`*`) are skipped before normalisation (`:90`), and `#`/`?` are stripped before the existence test (`:91`), matching `collect`'s rule exactly.
10. **`collect()`'s output is unchanged by `8b40e65`.** The moved `add` closure and the `if let string = path.stringValue` rewrite (`:110`) produce the same set as the old `add(_ value: JSONValue?)`, so `ExtensionModel.referencedPaths` — and everything derived from it — is byte-identical. Only the *gate* changed, which is what E-1 and E-7 are about.
11. **The new severities are inside the contract.** `"warning"` already exists in `Severity` (`Contract.swift:59-61`, `Report.swift:96`), the app decodes the field as a bare `String` (`Sources/Conversion/EngineEvent.swift:22`, `:196`), `blocking` is computed as `severity == .error && !autoFixed` (`Contract.swift:183`) so a warning cannot block a report, and `CompatibilityCheck` filters on `severity == "error"` (`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:70-72`). No contract-version bump needed.
12. **The warning path cannot double-count.** `emitter.emit(.issue(issue))` and `ledger.record(issue)` are paired at `Emit.swift:233-234` exactly like the two existing loops (`:59-62`, `:72-73`), and `checkReferencedPaths` runs once per conversion (E-6), so §10.8's "counts equal events" holds.
13. **`..` in a WAR entry is not a write path.** `add` does not strip `..`, so `"../x"` reaches `staged.appendingPathComponent(path)` (`Emit.swift:224`, `:238`) and `fileExists` resolves it outside the staged tree — a read-only existence probe. No file is read, copied or written on that value, and `Archive.normalise` (`Zip.swift:168-185`) still rejects `..` in archive *names*, so nothing is extracted outside the root. (Cosmetic consequence: such an entry can be silently "present" if an unrelated sibling file matches, which is why it belongs to E-1's family rather than a separate one.)
14. **`Archive.extract` cannot be tricked into writing outside `destination`.** `validate` runs before any write (`Archive.swift:57`) and rejects symlink entries (`:84`); `normalise` rejects absolute names, drive letters and `..` (`Zip.swift:173-183`) at read time, so the `root.appendingPathComponent(entry.path)` at `:63` never escapes.
15. **Duplicate central-directory names are harmless.** Two entries with one path overwrite each other in `extract` (`Archive.swift:72`); the result is a normal tree, and `Emit.copyTree` copies whatever is on disk.
16. **`Emit.copyTree` cannot recurse into its own output.** `root` is the extracted tree and `staged` is `<workspace>/staged` (`Pipeline.swift:115-118`), siblings, so writing while enumerating `root` cannot create new entries under the walker.
17. **The install swap's failure path leaves the old app intact.** `replaceItemAt` only runs after a completed `copyItem` (`Packaging.swift:405-410`), and the `catch` removes the staging folder (`:411-412`), so a full disk mid-copy no longer destroys the working bundle (U2's data-loss shape is gone).

---

## OBJECTIONS

1. **`489220a`'s commit message overstates what it does.** "Signal the whole process group" is not what happens at runtime (E-2, measured `EPERM`). The drain deadline is the part that fixes the observable hang, and the message should say so — otherwise the next reader treats orphans from a timed-out packager as impossible.
2. **`Emit.swift:212-217` contradicts `Verify.swift:9-11`** about who runs the manifest-paths check twice. One of the two is wrong; neither is a comment about a stateful plan, so leaving both is a live contradiction in the shipped source (E-6).
3. No prior *verified decision* is contradicted. U1/U2/U4/U5/U7 are closed with the commits above; U6 is closed on its symptom only, and that is new information rather than a reversal. The clean-room rule (ADR-0005) is respected: nothing here came from Viaduct, and no `__viaduct*`/`~/.viaduct` artefact is touched by these diffs.

---

## Verdict — engine scope

**NO-SHIP on E-1 only; SHIP on everything else in this scope.**

E-1 is the one finding with a user-visible failure shape the project explicitly guards against ("installs and then 404s"), it is reachable from a manifest shape the commit's own test fixture contains, and the fix is a small refactor plus one regression test — the kind of change that is cheaper now than after a store-compat report. E-2 is worth a decision (fix `posix_spawn` or delete the inert branch) but does not block: U6's hang is bounded. E-3 through E-10 are follow-ups; none of them changes what a real Chrome Web Store extension produces today.

If the PM decides the `bg.js`-in-WAR overlap is an acceptable trade for store compatibility, E-1 should be recorded as an accepted decision with the reason, because the current code reads as if required paths are still gated.

---

## Appendix — probes (throwaways under `/tmp/duckrev2/`, not in the repo)

| probe | what it establishes |
|---|---|
| `probe.swift` | `compression_decode_buffer` returns the destination capacity on truncation *and* on exact fit; a `+1` sentinel distinguishes them (`cap 65 → 64`). `03 00` → 0 bytes; garbage → 0 bytes. |
| `probe2.swift` | A verbatim copy of `Inflate.raw`'s guard: declared 100 / stream 5000 → `written 100`, no throw, 100 bytes returned, and the directory CRC an author would need to make it pass. Declared 0 / stream 200 → refused. Declared 0 / garbage → accepted. |
| `probe3.swift` | `setpgid(child, child)` 300 ms after `Process.run()` → `-1`, `errno 13` (`Permission denied`), which is the only timing the watchdog ever has. |
