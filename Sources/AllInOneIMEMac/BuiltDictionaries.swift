import Foundation

public enum BuiltDictionaries {
    public static func setAside(in userFolder: URL) throws -> URL? {
        let built = userFolder.appendingPathComponent("build", isDirectory: true)
        guard FileManager.default.fileExists(atPath: built.path) else { return nil }
        let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: built, create: true)
        try FileManager.default.moveItem(at: built, to: folder.appendingPathComponent("build", isDirectory: true))
        return folder
    }
}
