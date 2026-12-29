enum PackSwitchShelf {
    static let swift = #"""
    import AllInOneIMECore
    import CryptoKit
    import Foundation

    enum Places {
        static let home = URL(fileURLWithPath: Foundation.ProcessInfo.processInfo.environment["HOME"] ?? "/nonexistent", isDirectory: true)
        static let shelf = home.appendingPathComponent("shelf", isDirectory: true)
        static let tables = URL(fileURLWithPath: Foundation.ProcessInfo.processInfo.environment["PACK_SWITCH_TABLES"] ?? "/nonexistent", isDirectory: true)
        static var packs: URL { LanguagePackStore.defaultDirectory }
    }

    enum PackShelf {
        static let typesFile = "types.txt"
        static let index = "packs.json"
        private static let base = URL(string: "https://packs.test/lib/")!

        private static let key: Curve25519.Signing.PrivateKey = {
            let file = Places.shelf.appendingPathComponent("key")
            if let kept = try? Data(contentsOf: file), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: kept) { return key }
            let key = Curve25519.Signing.PrivateKey()
            try? FileManager.default.createDirectory(at: Places.shelf, withIntermediateDirectories: true)
            try? key.rawRepresentation.write(to: file)
            return key
        }()

        static func library() -> LanguagePackLibrary {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [ShelfProtocol.self]
            return LanguagePackLibrary(baseURL: base, publicKey: key.publicKey.rawRepresentation, configuration: configuration,
                                       appVersion: "0.7.9", store: LanguagePackStore())
        }

        static func archive(_ version: String, of pack: LanguagePack = .chinesePinyin) -> String { "\(pack.id)-\(version).tar.xz" }

        static func unpacked(_ version: String, of pack: LanguagePack = .chinesePinyin) -> URL {
            Places.shelf.appendingPathComponent("unpacked-\(pack.id)-\(version)", isDirectory: true)
        }

        static func install(_ version: String, of pack: LanguagePack = .chinesePinyin, table: (Data) throws -> Data = { $0 }) throws {
            try make(version, of: pack, types: true, table: table)
            _ = try LanguagePackStore().adopt(pack, from: unpacked(version, of: pack), version: version)
        }

        static func offer(_ version: String, of pack: LanguagePack = .chinesePinyin, types: Bool = true, minAppVersion: String = "0.7.0",
                          table: (Data) throws -> Data = { $0 }) throws {
            try make(version, of: pack, types: types, table: table)
            let packed = unpacked(version, of: pack)
            let file = Places.shelf.appendingPathComponent(archive(version, of: pack))
            let tar = Process()
            tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
            tar.arguments = ["-C", packed.path, "-cJf", file.path, "."]
            tar.environment = ["COPYFILE_DISABLE": "1"]
            try tar.run()
            tar.waitUntilExit()
            let data = try Data(contentsOf: file)
            let sha256 = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let entry: [String: Any] = ["id": pack.id, "version": version, "minAppVersion": minAppVersion, "url": archive(version, of: pack),
                                        "sha256": sha256, "size": data.count, "installedSize": 4096]
            try sign(offered() + [entry])
        }

        private static func offered() -> [[String: Any]] {
            let kept = (try? Data(contentsOf: Places.shelf.appendingPathComponent(index))).flatMap { try? JSONSerialization.jsonObject(with: $0) }
            return (kept as? [String: Any])?["packs"] as? [[String: Any]] ?? []
        }

        private static func sign(_ entries: [[String: Any]]) throws {
            let data = try JSONSerialization.data(withJSONObject: ["schema": 1, "packs": entries], options: [.sortedKeys])
            try data.write(to: Places.shelf.appendingPathComponent(index))
            let signature = try key.signature(for: data).base64EncodedString()
            try Data(signature.utf8).write(to: Places.shelf.appendingPathComponent(index + ".sig"))
        }

        private static func make(_ version: String, of pack: LanguagePack, types: Bool, table: (Data) throws -> Data) throws {
            var files = ["pack.json": Data("{\"id\":\"\(pack.id)\",\"version\":\"\(version)\"}".utf8)]
            if pack == .chinesePinyin {
                for (name, text) in chinese(version, types: types) { files[name] = Data(text.utf8) }
            } else if pack == .chineseSentences {
                files[SentenceModel.fileName] = Data("a fake sentence model of \(version)".utf8)
            } else {
                for name in pack.requiredFiles where name != "pack.json" {
                    files[name] = try table(Data(contentsOf: Places.tables.appendingPathComponent("\(pack.id)/\(name)")))
                }
            }
            for (name, data) in files {
                let file = unpacked(version, of: pack).appendingPathComponent(name)
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: file)
            }
        }

        private static func chinese(_ version: String, types: Bool) -> [String: String] {
            var files = ["default.yaml": "config_version: \"\(version)\"", "rime_ice.schema.yaml": "schema: { version: \"\(version)\" }",
                         "build/rime_ice.table.bin": "table of \(version)", "cn_dicts/8105.dict.yaml": "words of \(version)",
                         typesFile: types ? "yes" : "no"]
            for own in LanguagePack.chinesePinyin.ownFiles?.files ?? [] { files[own] = "\(own) of \(version)" }
            return files
        }
    }

    final class ShelfProtocol: URLProtocol, @unchecked Sendable {
        private static let lock = NSLock()
        private static var names: [String] = []
        private static var held: Set<String> = []
        private static var isOffline = false
        private static var waiting: [(name: String, request: ShelfProtocol, loop: CFRunLoop)] = []

        static var requests: Int { lock.withLock { names.count } }
        static func asked(_ name: String) -> Int { lock.withLock { names.filter { $0 == name }.count } }
        static func waits(for name: String) -> Bool { lock.withLock { waiting.contains { $0.name == name } } }
        static func hold(_ name: String) { lock.withLock { _ = held.insert(name) } }
        static func goesOffline() { lock.withLock { isOffline = true } }

        static func release(_ name: String) {
            let ready = lock.withLock { () -> [(name: String, request: ShelfProtocol, loop: CFRunLoop)] in
                held.remove(name)
                defer { waiting.removeAll { $0.name == name } }
                return waiting.filter { $0.name == name }
            }
            for one in ready {
                CFRunLoopPerformBlock(one.loop, CFRunLoopMode.defaultMode.rawValue) { one.request.answer(name) }
                CFRunLoopWakeUp(one.loop)
            }
        }

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            let name = request.url?.lastPathComponent ?? ""
            Trace.add("asks the library for \(name)")
            let isHeld = Self.lock.withLock { () -> Bool in
                Self.names.append(name)
                guard Self.held.contains(name), let loop = CFRunLoopGetCurrent() else { return false }
                Self.waiting.append((name, self, loop))
                return true
            }
            if !isHeld { answer(name) }
        }

        override func stopLoading() { Self.lock.withLock { Self.waiting.removeAll { $0.request === self } } }

        private func answer(_ name: String) {
            guard let url = request.url else { return }
            guard !Self.lock.withLock({ Self.isOffline }) else {
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
                return Trace.touch()
            }
            let body = try? Data(contentsOf: Places.shelf.appendingPathComponent(name))
            let response = HTTPURLResponse(url: url, statusCode: body == nil ? 404 : 200, httpVersion: "HTTP/1.1", headerFields: [:])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body ?? Data())
            client?.urlProtocolDidFinishLoading(self)
            Trace.touch()
        }
    }
    """#
}
