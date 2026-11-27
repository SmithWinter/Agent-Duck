import EngineCLI
import EngineCore
import Foundation

// The executable target exists only because a SwiftPM executable cannot be
// imported by a test target. Everything worth testing lives in `EngineCLI`.
//
// The app stops a run by signalling the engine's whole process group, and every
// tool the engine spawns leads its own group — so without forwarding, a cancel
// or quit would kill the engine but leave xcodebuild/codesign running.
Subprocess.installStopForwarding()
let code = Runner().run(arguments: Array(CommandLine.arguments.dropFirst()))
exit(code.rawValue)
