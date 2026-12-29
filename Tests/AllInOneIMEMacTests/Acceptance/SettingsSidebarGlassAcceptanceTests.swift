import Testing

@Suite(.serialized)
struct SettingsSidebarGlassAcceptanceTests {
    @Test(arguments: ["light", "dark"])
    func whatIsBehindTheWindowShowsThroughTheSidebar(_ look: String) throws {
        let report = try SettingsSidebarAcceptanceTests.report()
        let told = try #require(report["glass.\(look)"], "\(look): nothing told"), shares = told.split(separator: " ").compactMap { Double($0) }
        if report["glass.solid"] == "true" {
            try #require(shares.count == 2 || told.hasPrefix("no view"), "\(look): \(told)")
            #expect(shares.first ?? 0 < 0.02, "\(look): with Reduce transparency or Increase contrast on, the sidebar isn't solid: \(told)")
            return
        }
        try #require(shares.count == 2, "\(look): \(told)")
        #expect(shares[0] >= 0.4, "\(look): the sidebar lets \(shares[0]) of what is behind the window through, the page \(shares[1])")
    }
}
