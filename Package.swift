// swift-tools-version:5.10
import PackageDescription

let libDir = Context.packageDirectory + "/deps/lib"

let package = Package(
  name: "VedioSoul",
  platforms: [.macOS(.v14)],
  targets: [
    .systemLibrary(
      name: "CMPV",
      path: "Sources/CMPV"
    ),
    .target(
      name: "CThumb",
      path: "Sources/CThumb",
      publicHeadersPath: "include",
      cSettings: [
        .headerSearchPath("ffmpeg_include")
      ]
    ),
    .executableTarget(
      name: "VedioSoul",
      dependencies: ["CMPV", "CThumb"],
      path: "Sources/VedioSoul",
      linkerSettings: [
        .unsafeFlags([
          "-L", libDir,
          "-lavformat", "-lavcodec", "-lavutil", "-lswscale",
          "-Xlinker", "-dead_strip",
          "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
          "-Xlinker", "-rpath", "-Xlinker", libDir
        ]),
        .linkedFramework("OpenGL"),
        .linkedFramework("QuartzCore"),
        .linkedFramework("AppKit"),
        .linkedFramework("IOKit"),
        .linkedFramework("MediaPlayer"),
        .linkedFramework("AVFoundation"),
        .linkedFramework("WebKit")
      ]
    )
  ]
)
