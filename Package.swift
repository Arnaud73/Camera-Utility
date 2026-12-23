// swift-tools-version:5.10
import Foundation
import PackageDescription

// libgphoto2 comes from Homebrew: /opt/homebrew (Apple Silicon) or /usr/local (Intel).
let brew = ProcessInfo.processInfo.environment["HOMEBREW_PREFIX"]
    ?? (FileManager.default.fileExists(atPath: "/opt/homebrew/opt/libgphoto2") ? "/opt/homebrew" : "/usr/local")
let cFlags: [SwiftSetting] = [
    .unsafeFlags(["-Xcc", "-I\(brew)/opt/libgphoto2/include", "-Xcc", "-I\(brew)/opt/libgphoto2/include/gphoto2"])
]
let linkFlags: [LinkerSetting] = [.unsafeFlags(["-L\(brew)/opt/libgphoto2/lib"])]

let package = Package(
    name: "CameraUtility",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(name: "CGPhoto2"),
        .target(name: "CameraCore"),
        .target(name: "GPhoto", dependencies: ["CGPhoto2", "CameraCore"], swiftSettings: cFlags, linkerSettings: linkFlags),
        .executableTarget(name: "camera-clock", dependencies: ["GPhoto", "CameraCore"], swiftSettings: cFlags),
        .executableTarget(name: "CameraUtility", dependencies: ["CameraCore"]),
        .testTarget(name: "CameraCoreTests", dependencies: ["CameraCore"]),
        .testTarget(name: "GPhotoTests", dependencies: ["GPhoto", "CGPhoto2", "CameraCore"], swiftSettings: cFlags),
        .testTarget(name: "CameraUtilityTests", dependencies: ["CameraUtility", "CameraCore"]),
    ]
)
