import Foundation

/// Creates the "Apple Development" signing certificate by building a throwaway
/// Xcode project with automatic signing.
///
/// An Apple ID signed in to Xcode is not enough to sign with: the certificate
/// only exists once Xcode has minted it into the login keychain, and building
/// any project with automatic signing is what makes Xcode mint it. The probe
/// below is the smallest such project — one `main.swift` — written to a temp
/// folder and deleted after the run, so nothing lands in the user's Xcode.
///
/// This is best effort. If the keychain still has no identity afterwards (Apple
/// wanted consent in the GUI, the account can't manage a team), the caller gets
/// the build output tail and falls back to the manual Xcode steps. `created`
/// is decided by the keychain, never by the exit code: xcodebuild happily signs
/// the probe ad-hoc when it can't resolve a team, and exit 0 says nothing about
/// a certificate existing.
enum CertificateCreator {
    /// The outcome of one attempt.
    struct Result: Equatable, Sendable {
        /// True when the keychain holds a signing identity after the run.
        let created: Bool
        /// xcodebuild's exit code, nil when it could not be launched at all.
        let exitCode: Int32?
        /// The last lines of the build output, for the error the user reads.
        let outputTail: String
    }

    static let xcodebuild = "/usr/bin/xcodebuild"
    /// A first build can download platforms and ask Apple for the certificate,
    /// so the budget is minutes, not seconds.
    static let buildTimeout: TimeInterval = 600
    /// Lines of build output kept for the failure message.
    static let tailLines = 15

    static let projectName = "CertProbe"
    static let bundleIdentifier = "com.smithwinter.agentduck.certprobe"

    // MARK: - Pure parts (tested without running xcodebuild)

    /// The xcodebuild invocation that makes Xcode mint the certificate.
    /// Automatic signing picks the signed-in account's team on its own.
    static func buildArguments(project: URL) -> [String] {
        ["-project", project.path,
         "-scheme", projectName,
         "-configuration", "Release",
         "CODE_SIGN_STYLE=Automatic",
         "-allowProvisioningUpdates",
         "build"]
    }

    /// The files of the probe project, relative path to contents.
    static func projectFiles() -> [String: String] {
        ["\(projectName).xcodeproj/project.pbxproj": pbxproj,
         "\(projectName)/main.swift": mainSwift]
    }

    /// Writes the probe project into `directory` and returns the .xcodeproj.
    @discardableResult
    static func writeProject(into directory: URL, fileManager: FileManager = .default) throws -> URL {
        for (path, contents) in projectFiles() {
            let file = directory.appendingPathComponent(path)
            try fileManager.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try contents.write(to: file, atomically: true, encoding: .utf8)
        }
        return directory.appendingPathComponent("\(projectName).xcodeproj")
    }

    /// The last `lines` non-empty lines of combined output, for the error UI.
    static func tail(of output: String, lines: Int = tailLines) -> String {
        let kept = output
            .split(separator: "\n")
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return kept.suffix(lines).joined(separator: "\n")
    }

    // MARK: - The run

    /// Runs the probe build. `runner` and `teams` are injectable so a test never
    /// launches xcodebuild or touches the real keychain.
    static func createCertificate(
        runner: (URL, [String], TimeInterval) -> ProcessResult? = { exe, args, timeout in
            try? ProcessSupervisor.shared.runSync(exe, args: args, timeout: timeout)
        },
        teams: () -> [SigningAccount.Team] = { SigningAccount.certificateTeams() },
        fileManager: FileManager = .default
    ) -> Result {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-cert-probe-\(UUID().uuidString)", isDirectory: true)
        let project: URL
        do {
            project = try writeProject(into: directory, fileManager: fileManager)
        } catch {
            return Result(created: false, exitCode: nil,
                          outputTail: "could not write the probe project: \(error)")
        }
        defer { try? fileManager.removeItem(at: directory) }

        guard let run = runner(URL(fileURLWithPath: xcodebuild),
                               buildArguments(project: project),
                               buildTimeout) else {
            // nil covers both a launch failure and the timeout, which runSync
            // reports as a thrown error the default runner turns into nil.
            return Result(created: false, exitCode: nil,
                          outputTail: "xcodebuild could not be launched, or was stopped by its \(Int(buildTimeout)) s timeout")
        }
        return Result(created: run.exitCode == 0 && !teams().isEmpty,
                      exitCode: run.exitCode,
                      outputTail: tail(of: run.outputText))
    }

    // MARK: - The probe project

    private static let mainSwift = """
        import Foundation

        // This project exists only to reach the signing step, where Xcode creates
        // the Apple Development certificate. It is never run.
        print("cert probe")
        """

    /// A minimal app target: one source file, generated Info.plist, automatic
    /// signing. Validated against `xcodebuild -list` and a real build.
    private static let pbxproj = #"""
// !$*UTF8*$!
{
	archiveVersion = 1;
	classes = {
	};
	objectVersion = 56;
	objects = {

/* Begin PBXBuildFile section */
		BB000000000000000000000F /* main.swift in Sources */ = {isa = PBXBuildFile; fileRef = BB000000000000000000000E /* main.swift */; };
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
		BB000000000000000000000001 /* CertProbe.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = CertProbe.app; sourceTree = BUILT_PRODUCTS_DIR; };
		BB000000000000000000000E /* main.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = main.swift; sourceTree = "<group>"; };
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		BB0000000000000000000002 /* Frameworks */ = {
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		BB0000000000000000000003 = {
			isa = PBXGroup;
			children = (
				BB0000000000000000000010 /* CertProbe */,
				BB0000000000000000000004 /* Products */,
			);
			sourceTree = "<group>";
		};
		BB0000000000000000000004 /* Products */ = {
			isa = PBXGroup;
			children = (
				BB000000000000000000000001 /* CertProbe.app */,
			);
			name = Products;
			sourceTree = "<group>";
		};
		BB0000000000000000000010 /* CertProbe */ = {
			isa = PBXGroup;
			children = (
				BB000000000000000000000E /* main.swift */,
			);
			path = CertProbe;
			sourceTree = "<group>";
		};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		BB0000000000000000000005 /* CertProbe */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = BB0000000000000000000006 /* Build configuration list for PBXNativeTarget "CertProbe" */;
			buildPhases = (
				BB0000000000000000000007 /* Sources */,
				BB0000000000000000000002 /* Frameworks */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = CertProbe;
			productName = CertProbe;
			productReference = BB000000000000000000000001 /* CertProbe.app */;
			productType = "com.apple.product-type.application";
		};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		BB0000000000000000000008 /* Project object */ = {
			isa = PBXProject;
			attributes = {
				BuildIndependentTargetsInParallel = 1;
			};
			buildConfigurationList = BB0000000000000000000009 /* Build configuration list for PBXProject "CertProbe" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = BB0000000000000000000003;
			productRefGroup = BB0000000000000000000004 /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				BB0000000000000000000005 /* CertProbe */,
			);
		};
/* End PBXProject section */

/* Begin PBXSourcesBuildPhase section */
		BB0000000000000000000007 /* Sources */ = {
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
				BB000000000000000000000F /* main.swift in Sources */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
		BB000000000000000000000A /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_OPTIMIZATION_LEVEL = 0;
				MACOSX_DEPLOYMENT_TARGET = 13.0;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = macosx;
			};
			name = Debug;
		};
		BB000000000000000000000B /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				COPY_PHASE_STRIP = YES;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				MACOSX_DEPLOYMENT_TARGET = 13.0;
				SDKROOT = macosx;
				VALIDATE_PRODUCT = YES;
			};
			name = Release;
		};
		BB000000000000000000000C /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.smithwinter.agentduck.certprobe;
				PRODUCT_NAME = CertProbe;
				SWIFT_EMIT_LOC_STRINGS = NO;
				SWIFT_VERSION = 5.0;
			};
			name = Debug;
		};
		BB000000000000000000000D /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.smithwinter.agentduck.certprobe;
				PRODUCT_NAME = CertProbe;
				SWIFT_EMIT_LOC_STRINGS = NO;
				SWIFT_VERSION = 5.0;
			};
			name = Release;
		};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		BB0000000000000000000006 /* Build configuration list for PBXNativeTarget "CertProbe" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				BB000000000000000000000C /* Debug */,
				BB000000000000000000000D /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		BB0000000000000000000009 /* Build configuration list for PBXProject "CertProbe" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				BB000000000000000000000A /* Debug */,
				BB000000000000000000000B /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
/* End XCConfigurationList section */
	};
	rootObject = BB0000000000000000000008 /* Project object */;
}
"""#
}
