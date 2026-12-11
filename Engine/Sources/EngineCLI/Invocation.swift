import EngineCore
import Foundation

/// What the app asked the engine to do, parsed from argv.
///
/// Spec: `docs/specs/engine-contract.md` §2 (argv, no stdin) and §7
/// (`--contract-version`).
public struct Invocation: Sendable, Equatable {
    /// The archive or directory to convert. Absent for `--probe` and `--help`.
    public var inputPath: String?
    public var install: Bool
    public var team: String?
    public var appName: String?
    public var bundleID: String?
    /// The highest contract version the caller knows. `nil` means prose mode.
    public var contractVersion: Int?
    /// How the `.app` is produced. Nil when the caller said nothing, which is
    /// the engine's own default (`xcode`, for now — ADR-0007 keeps the proven
    /// route as the default until the template route has lived on real machines).
    public var packaging: PackagingMode?
    /// The host template to assemble from, when the caller has one somewhere
    /// other than beside the engine. Nil means the staged one beside the binary.
    public var hostTemplate: String?
    public var probe: Bool
    public var help: Bool

    public init(
        inputPath: String? = nil,
        install: Bool = false,
        team: String? = nil,
        appName: String? = nil,
        bundleID: String? = nil,
        contractVersion: Int? = nil,
        packaging: PackagingMode? = nil,
        hostTemplate: String? = nil,
        probe: Bool = false,
        help: Bool = false
    ) {
        self.inputPath = inputPath
        self.install = install
        self.team = team
        self.appName = appName
        self.bundleID = bundleID
        self.contractVersion = contractVersion
        self.packaging = packaging
        self.hostTemplate = hostTemplate
        self.probe = probe
        self.help = help
    }
}

public enum InvocationError: Error, Equatable {
    case unknownFlag(String)
    case missingValue(String)
    case invalidValue(flag: String, value: String)
    case tooManyInputs

    /// One line for stderr. Prose mode is for a human at a terminal, so this is
    /// the only place the engine explains itself in words.
    public var message: String {
        switch self {
        case .unknownFlag(let flag): return "unknown flag: \(flag)"
        case .missingValue(let flag): return "\(flag) needs a value"
        case .invalidValue(let flag, let value): return "\(flag) got a bad value: \(value)"
        case .tooManyInputs: return "only one input path is accepted"
        }
    }
}

extension Invocation {
    /// Parses argv without the program name.
    ///
    /// Unknown flags are an error rather than being ignored: the app and the
    /// engine ship in the same bundle, so an unknown flag means the two are out
    /// of step, and silently dropping it would run a conversion the caller did
    /// not ask for.
    public static func parse(_ arguments: [String]) throws -> Invocation {
        var invocation = Invocation()
        var index = 0

        func value(for flag: String) throws -> String {
            index += 1
            guard index < arguments.count else { throw InvocationError.missingValue(flag) }
            return arguments[index]
        }

        while index < arguments.count {
            let argument = arguments[index]
            switch argument {
            case "--help", "-h":
                invocation.help = true
            case "--probe":
                invocation.probe = true
            case "--install":
                invocation.install = true
            case "--team":
                let raw = try value(for: argument)
                // `adhoc` is the only way to force an ad-hoc signature on a Mac
                // that has identities, and nil is what the packaging stage reads
                // as ad-hoc. Mapping it here keeps that meaning in one place.
                invocation.team = raw.caseInsensitiveCompare("adhoc") == .orderedSame ? nil : raw
            case "--app-name":
                invocation.appName = try value(for: argument)
            case "--bundle-id":
                invocation.bundleID = try value(for: argument)
            case "--packaging":
                let raw = try value(for: argument)
                guard let mode = PackagingMode(rawValue: raw.lowercased()) else {
                    throw InvocationError.invalidValue(flag: argument, value: raw)
                }
                invocation.packaging = mode
            case "--host-template":
                invocation.hostTemplate = try value(for: argument)
            case "--contract-version":
                let raw = try value(for: argument)
                guard let version = Int(raw) else {
                    throw InvocationError.invalidValue(flag: argument, value: raw)
                }
                invocation.contractVersion = version
            default:
                if argument.hasPrefix("-") {
                    throw InvocationError.unknownFlag(argument)
                }
                guard invocation.inputPath == nil else { throw InvocationError.tooManyInputs }
                invocation.inputPath = argument
            }
            index += 1
        }

        return invocation
    }
}
