/// In the Simulator, creating a FairPlay session crashes the app. Check this
/// before making a FairPlayKeyLoader.
enum FairPlaySupport {
    #if targetEnvironment(simulator)
    static let isAvailable = false
    #else
    static let isAvailable = true
    #endif
}
