import Foundation

/// A Safari quirk, as data.
///
/// Spec: `docs/specs/compatibility-model.md` §2 and
/// `docs/specs/transform-contract.md` §5.
///
/// Every transform the engine performs must be traceable to a record here: the
/// `transform` event's `quirk` field and its `budgetBytes` both come from the
/// record, so a transform with no record cannot report honestly and is not
/// registered.
public struct QuirkID: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public var description: String { rawValue }
}

/// How sure the record is.
///
/// Spec: `docs/specs/compatibility-model.md` §4 and §5. `inferred` is not a
/// weaker kind of record — it is a record that must be *marked* in the report,
/// because a guess presented as a measurement is the failure mode the whole
/// model exists to prevent.
public enum Confidence: String, Sendable, Equatable, CaseIterable {
    /// Observed on a real extension.
    case measured
    /// Reasoned from WebKit behaviour, not observed end to end.
    case inferred
}

public struct Quirk: Sendable, Equatable {
    public let id: QuirkID
    /// One line, for the report. Vietnamese, like the rest of the docs.
    public let title: String
    /// The transform that implements the fix.
    public let transform: String
    /// The per-file allowance this quirk declares, reported as `budgetBytes`.
    ///
    /// It is a **floor** under the global 5% rule, not a ceiling: the enforced
    /// budget is `max(budgetBytes, 5% of the file)`. On a large file the fraction
    /// dominates; on a small one the fraction would be a handful of bytes and
    /// would reject every legitimate rewrite.
    public let budgetBytes: Int
    /// Where the behaviour was observed. A quirk with no evidence is a guess.
    public let evidence: String
    /// The extension that exposed it, or a note that none did.
    public let discoveredBy: String
    public let confidence: Confidence
    /// The fixture that proves the record is still true, relative to the repo
    /// root. A test walks the registry and runs every one of these, so adding a
    /// record means adding data, not test code.
    public let testFixture: String
    /// Reason code emitted when the quirk is present but cannot be fixed.
    public let degradation: String?

    public init(
        id: QuirkID,
        title: String,
        transform: String,
        budgetBytes: Int,
        evidence: String,
        discoveredBy: String,
        confidence: Confidence,
        testFixture: String,
        degradation: String? = nil
    ) {
        self.id = id
        self.title = title
        self.transform = transform
        self.budgetBytes = budgetBytes
        self.evidence = evidence
        self.discoveredBy = discoveredBy
        self.confidence = confidence
        self.testFixture = testFixture
        self.degradation = degradation
    }
}

public enum Quirks {
    /// The seven quirks that force a source rewrite, in the order
    /// `transform-contract.md` §5 lists them.
    ///
    /// Everything else the engine fixes lives in the runtime shim, because a
    /// shim patch is reversible and a source rewrite is not. These seven are
    /// here because no runtime surface exists to patch — each record's
    /// `evidence` says which surface is missing.
    public static let all: [Quirk] = [
        Quirk(
            id: QuirkID("RUNTIME_ID_ORIGIN"),
            title: "runtime.id dùng dựng origin hoặc URL matcher",
            transform: "quirk.runtime-id-origin",
            budgetBytes: 512,
            evidence: "MetaMask popup: BACKGROUND_INITIALIZED không bao giờ tới, "
                + "\"Background initialization timeout\" sau 16 s. runtime.id là slot "
                + "đóng băng nên shim không ghi đè được.",
            discoveredBy: "MetaMask",
            confidence: .measured,
            testFixture: "Engine/Tests/Fixtures/transforms/runtime-id-origin/"
        ),
        Quirk(
            id: QuirkID("SCRIPTING_EXECUTION_WORLD"),
            title: "chrome.scripting.ExecutionWorld không tồn tại trên Safari",
            transform: "quirk.scripting-execution-world",
            budgetBytes: 1024,
            evidence: "Bitwarden: \"undefined is not an object (evaluating "
                + "'chrome.scripting.ExecutionWorld.ISOLATED')\". chrome.scripting là "
                + "exotic host slot immutable: assign và defineProperty im lặng no-op.",
            discoveredBy: "Bitwarden",
            confidence: .measured,
            testFixture: "Engine/Tests/Fixtures/transforms/scripting-execution-world/"
        ),
        Quirk(
            id: QuirkID("CHROME_SCHEME_LITERAL"),
            title: "Literal chrome-extension: trong string hoặc CSS",
            transform: "quirk.chrome-scheme-literal",
            budgetBytes: 4096,
            evidence: "Tampermonkey: INTERNAL_PAGE_PROTOCOLS chứa \"chrome-extension:\" "
                + "nên dispatcher từ chối mọi RPC của popup, popup trắng. Cloaked: "
                + "content.css, 18 webfont bị chặn mỗi lần inject.",
            discoveredBy: "Tampermonkey, Cloaked",
            confidence: .measured,
            testFixture: "Engine/Tests/Fixtures/transforms/chrome-scheme-literal/"
        ),
        Quirk(
            id: QuirkID("NATIVE_MESSAGING_CALL"),
            title: "connectNative / sendNativeMessage: stub shim đã đóng gói, call site được chuyển sang stub",
            transform: "quirk.native-messaging-call",
            budgetBytes: 512,
            evidence: "connectNative là custom-value slot: assign, defineProperty và "
                + "delete đều báo thành công và native vẫn đọc giá trị cũ. Global "
                + "chrome phải giữ native, nếu không WebKit bỏ qua frame lúc dispatch. "
                + "ADR-0006 hướng A: stub shim được inject per-file vào đầu directive prologue, "
                + "định nghĩa __vibeduckConnectNative và __vibeduckSendNativeMessage làm no-op.",
            // No extension is named in the evidence: the slot behaviour is read
            // off WebKit, not off a converter run. Marked `inferred` so the report
            // says so rather than presenting it as measured.
            discoveredBy: "chưa rõ nguồn",
            confidence: .inferred,
            testFixture: "Engine/Tests/Fixtures/transforms/native-messaging-call/",
            degradation: "NATIVE_MESSAGING_CALL_NOT_REWRITABLE"
        ),
        Quirk(
            id: QuirkID("ANCESTOR_ORIGINS"),
            title: "location.ancestorOrigins rỗng trên trang extension Safari",
            transform: "quirk.ancestor-origins",
            budgetBytes: 512,
            evidence: "Salesforce Inspector Reloaded: popup.js dòng 1 ném ở top level "
                + "vì ancestorOrigins[0] là undefined, popup trắng. Shim không patch "
                + "được location của frame trước dòng đầu tiên của bundle.",
            discoveredBy: "Salesforce Inspector Reloaded",
            confidence: .measured,
            testFixture: "Engine/Tests/Fixtures/transforms/ancestor-origins/"
        ),
        Quirk(
            id: QuirkID("GECKO_SETTINGS"),
            title: "browser_specific_settings.gecko đọc khi container tồn tại",
            transform: "quirk.gecko-settings",
            budgetBytes: 512,
            evidence: "Bypass Paywalls Clean: background.js:260 ném, không đăng ký "
                + "được DNR rule nào trong 802 rule và không inject content script. "
                + "Converter tự thêm browser_specific_settings.safari nên container "
                + "tồn tại sau convert.",
            discoveredBy: "Bypass Paywalls Clean",
            confidence: .measured,
            testFixture: "Engine/Tests/Fixtures/transforms/gecko-settings/"
        ),
        Quirk(
            id: QuirkID("CONTENT_SCRIPT_LEXICAL"),
            title: "Content script bị đánh giá lại, const/let khai báo trùng",
            transform: "quirk.content-script-lexical",
            budgetBytes: 4096,
            evidence: "TWP: \"Can't create duplicate variable\" ở lần đánh giá thứ hai "
                + "vào subframe about:blank, phần còn lại của group không chạy. Lỗi "
                + "xảy ra ở declaration instantiation, trước mọi dòng code.",
            discoveredBy: "TWP",
            confidence: .measured,
            testFixture: "Engine/Tests/Fixtures/transforms/content-script-lexical/"
        ),
    ]

    public static func quirk(_ id: QuirkID) -> Quirk? {
        all.first { $0.id == id }
    }

    public static func quirk(forTransform transform: String) -> Quirk? {
        all.first { $0.transform == transform }
    }
}
