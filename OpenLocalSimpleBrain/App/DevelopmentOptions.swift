import Foundation

/// Launch arguments that swap in synthetic models for simulator walkthroughs. They never ship: every
/// other build answers false, whatever arguments it receives.
enum DevelopmentOptions {
    static var usesSyntheticModel: Bool { isSet("-UseSyntheticJournalModel") }
    static var usesSyntheticEmbeddings: Bool { isSet("-UseSyntheticEmbeddings") }

    private static func isSet(_ argument: String) -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        ProcessInfo.processInfo.arguments.contains(argument)
        #else
        false
        #endif
    }
}
