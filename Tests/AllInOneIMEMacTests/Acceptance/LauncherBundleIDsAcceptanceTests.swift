import Testing

struct LauncherBundleIDsAcceptanceTests {
    @Test(arguments: ["com.raycast.macos", "com.runningwithcrayons.Alfred"])
    func raycastAndAlfredAreLaunchers(id: String) {
        #expect(LauncherHotkeys.isLauncher(id))
    }

    @Test(arguments: [nil, "", "com.raycast", "com.raycast.macos.helper", "com.runningwithcrayons.Alfred-Preferences",
                      "com.apple.Spotlight", "com.apple.finder", "com.allinoneime.inputmethod.AllInOneIME"] as [String?])
    func nothingElseIs(id: String?) {
        #expect(!LauncherHotkeys.isLauncher(id))
    }
}
