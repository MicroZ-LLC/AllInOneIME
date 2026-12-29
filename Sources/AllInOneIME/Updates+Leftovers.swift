import AllInOneIMEMac
import Foundation

enum UpdateLeftovers {
    static func clearLeftovers(in work: URL, started: Date, inUseFor recent: TimeInterval = 3600) {
        let key = URLResourceKey.contentModificationDateKey
        for delay in [0, recent * 1.1] {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay) {
                for folder in (try? FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: [key])) ?? [] where folder.lastPathComponent.hasPrefix("update-") {
                    guard !BundleSwap.exists(folder.appendingPathComponent("previous")),
                          let modified = (try? folder.resourceValues(forKeys: [key]))?.contentModificationDate, modified < started,
                          started.addingTimeInterval(delay).timeIntervalSince(modified) > recent else { continue }
                    try? FileManager.default.removeItem(at: folder)
                }
            }
        }
    }
}
