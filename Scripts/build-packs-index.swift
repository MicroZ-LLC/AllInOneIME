#!/usr/bin/env swift

import CryptoKit
import Foundation

let publicKeyBase64 = "MYnQfpeOxhKUAowyQUmJU0RgCZe5/tA8oFc2YszlGQ8="
let keychainService = "allinoneime-languages-signing"
let keychainAccount = "weijianz-opc"

var arguments = Array(CommandLine.arguments.dropFirst())
var testKeyFile: String?
if arguments.first == "--test-key", arguments.count > 1 {
    testKeyFile = arguments[1]
    arguments.removeFirst(2)
}
let coding = arguments.first == "--coding"
if coding { arguments.removeFirst() }
let indexName = coding ? "coding-packs.json" : "packs.json"
guard arguments.count >= 2 else {
    print("usage: build-packs-index.swift [--test-key KEYFILE] [--coding] OUT_DIR ENTRY.json...")
    exit(2)
}
let out = URL(fileURLWithPath: arguments[0], isDirectory: true)

var packs: [[String: Any]] = []
for path in arguments.dropFirst() {
    let key = coding ? "language" : "id"
    guard let data = FileManager.default.contents(atPath: path),
          let entry = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          entry[key] is String, entry["version"] is String, !coding || entry["title"] is String,
          let sha = entry["sha256"] as? String, sha.count == 64, (entry["size"] as? Int ?? 0) > 0,
          let url = entry["url"] as? String, url.hasPrefix("https://") || !url.contains(":") else {
        print("✗ \(path): not a pack entry (\(key), version, sha256, size, url\(coding ? ", title" : ""))")
        exit(1)
    }
    packs.append(entry)
}
let idKey = coding ? "language" : "id"
packs.sort { ($0[idKey] as! String, $1["version"] as! String) < ($1[idKey] as! String, $0["version"] as! String) }

let privateKey: Curve25519.Signing.PrivateKey
if let testKeyFile {
    if let text = try? String(contentsOfFile: testKeyFile, encoding: .utf8),
       let raw = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
       let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
        privateKey = key
    } else {
        privateKey = Curve25519.Signing.PrivateKey()
        try! Data((privateKey.rawRepresentation.base64EncodedString() + "\n").utf8).write(to: URL(fileURLWithPath: testKeyFile))
    }
    print("test public key: \(privateKey.publicKey.rawRepresentation.base64EncodedString())")
} else {
    let security = Process()
    security.executableURL = URL(fileURLWithPath: "/usr/bin/security")
    security.arguments = ["find-generic-password", "-s", keychainService, "-a", keychainAccount, "-w"]
    let pipe = Pipe()
    security.standardOutput = pipe
    try! security.run()
    let secret = pipe.fileHandleForReading.readDataToEndOfFile()
    security.waitUntilExit()
    guard security.terminationStatus == 0,
          let raw = Data(base64Encoded: String(decoding: secret, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else {
        print("✗ no signing key in the keychain (service \(keychainService), account \(keychainAccount))")
        exit(1)
    }
    guard key.publicKey.rawRepresentation.base64EncodedString() == publicKeyBase64 else {
        print("✗ the keychain's signing key doesn't match the app's public key")
        exit(1)
    }
    privateKey = key
}

let index: [String: Any] = ["schema": 1, "generated": ISO8601DateFormatter().string(from: Date()), "packs": packs]
var data = try! JSONSerialization.data(withJSONObject: index, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
data.append(0x0A)
let signature = try! privateKey.signature(for: data)
precondition(privateKey.publicKey.isValidSignature(signature, for: data))
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
try! data.write(to: out.appendingPathComponent(indexName))
try! Data((signature.base64EncodedString() + "\n").utf8).write(to: out.appendingPathComponent(indexName + ".sig"))
print("✓ \(out.path)/\(indexName): \(packs.count) pack version(s), signed into \(indexName).sig")
