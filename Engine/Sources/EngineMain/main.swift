import EngineCLI
import Foundation

// The executable target exists only because a SwiftPM executable cannot be
// imported by a test target. Everything worth testing lives in `EngineCLI`.
let code = Runner().run(arguments: Array(CommandLine.arguments.dropFirst()))
exit(code.rawValue)
