// swift-tools-version: 6.0
import PackageDescription

let corePackage = "allinoneime-core"
func core(_ product: String) -> Target.Dependency { .product(name: product, package: corePackage) }

let thirdParty = Context.environment["ALLINONEIME_THIRDPARTY"].flatMap { $0.isEmpty ? nil : $0 }
    ?? Context.packageDirectory + "/ThirdParty"
let rimeLib = thirdParty + "/librime/dist/lib"

let coreRevision = "2c01517af324c5bc97edda2645c64cc081f97553"

let weakFoundationModels = LinkerSetting.unsafeFlags(["-Xlinker", "-weak_framework", "-Xlinker", "FoundationModels"],
                                                     .when(platforms: [.macOS]))

let package = Package(
    name: "AllInOneIME",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "AllInOneIME", targets: ["AllInOneIME"]),
        .executable(name: "allinoneime-cli", targets: ["allinoneime-cli"]),
    ],
    dependencies: [.package(url: "https://github.com/MicroZ-LLC/AllInOneIME-Core.git", revision: coreRevision)],
    targets: [
        .target(name: "AllInOneIMEMac", dependencies: [core("AllInOneIMECore")]),

        .executableTarget(
            name: "AllInOneIME",
            dependencies: [core("AllInOneIMECore"), "AllInOneIMEMac", core("AllInOneIMERime")],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("InputMethodKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Speech"),
                .linkedFramework("EventKit"),
                weakFoundationModels,
                .unsafeFlags(["-L\(rimeLib)", "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"], .when(platforms: [.macOS])),
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", rimeLib], .when(platforms: [.macOS], configuration: .debug)),
            ]
        ),

        .executableTarget(
            name: "allinoneime-cli",
            dependencies: [core("AllInOneIMECLI"), core("AllInOneIMECore"), "AllInOneIMEMac"],
            linkerSettings: [weakFoundationModels]
        ),

        .executableTarget(name: "AllInOneIMESettings", dependencies: [core("AllInOneIMEText")], swiftSettings: [.swiftLanguageMode(.v5)]),

        .executableTarget(
            name: "AllInOneIMEInstaller",
            dependencies: [core("AllInOneIMECore"), "AllInOneIMEMac"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [weakFoundationModels]
        ),

        .testTarget(
            name: "AllInOneIMEMacTests",
            dependencies: ["AllInOneIMEMac", core("AllInOneIMECore"), core("AllInOneIMETestSupport")],
            linkerSettings: [weakFoundationModels]
        ),
        .testTarget(
            name: "AllInOneIMERimeTests",
            dependencies: [core("AllInOneIMERime"), core("AllInOneIMECore"), core("AllInOneIMETestSupport")],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                weakFoundationModels,
                .unsafeFlags(["-L\(rimeLib)", "-Xlinker", "-rpath", "-Xlinker", rimeLib], .when(platforms: [.macOS])),
            ]
        ),
    ]
)
