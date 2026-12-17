// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "imgshfl",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "imgshfl", targets: ["imgshfl"])],
    targets: [
        .target(
            name: "CImageExport",
            path: "Vendor",
            sources: ["ImageWriter.c", "libwebp/src", "libwebp/sharpyuv"],
            publicHeadersPath: "include",
            cSettings: [.headerSearchPath("libwebp"), .define("WEBP_USE_THREAD")],
            linkerSettings: [.linkedLibrary("z")]
        ),
        .target(name: "imgshflCore", dependencies: ["CImageExport"]),
        .executableTarget(name: "imgshfl", dependencies: ["imgshflCore"]),
        .testTarget(name: "imgshflCoreTests", dependencies: ["imgshflCore"])
    ]
)
