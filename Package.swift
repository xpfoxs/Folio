// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Folio",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Folio", targets: ["Folio"])
    ],
    targets: [
        .target(
            name: "CTintaCore",
            path: "Sources/CTintaCore",
            sources: [
                "tinta_bridge.cpp",
                "vendor/md4c/md4c.c",
                "vendor/src/markdown.cpp",
                "vendor/src/frontmatter.cpp",
                "vendor/src/yaml.cpp",
                "vendor/src/footnotes.cpp",
                "vendor/src/xml.cpp",
                "vendor/src/json.cpp",
                "vendor/src/mermaid.cpp",
                "vendor/src/mermaid_block.cpp",
                "vendor/src/mermaid_c4.cpp",
                "vendor/src/mermaid_charts.cpp",
                "vendor/src/mermaid_charts2.cpp",
                "vendor/src/mermaid_ext.cpp",
                "vendor/src/mermaid_gantt.cpp",
                "vendor/src/mermaid_git.cpp",
                "vendor/src/mermaid_grid.cpp",
                "vendor/src/mermaid_narrative.cpp",
                "vendor/src/mermaid_pie.cpp",
                "vendor/src/mermaid_seq.cpp",
                "vendor/src/mermaid_uml.cpp",
                "vendor/src/math_parser.cpp",
                "vendor/src/math_macros.cpp"
            ],
            publicHeadersPath: "include",
            cSettings: [
                .define("MD4C_USE_UTF8"),
                .headerSearchPath("vendor/md4c"),
                .unsafeFlags(["-w"])
            ],
            cxxSettings: [
                .define("MD4C_USE_UTF8"),
                .define("_strnicmp", to: "strncasecmp"),
                .define("_stricmp", to: "strcasecmp"),
                .headerSearchPath("compat"),
                .headerSearchPath("vendor/include"),
                .headerSearchPath("vendor/src"),
                .headerSearchPath("vendor/md4c"),
                .unsafeFlags(["-w"])
            ]
        ),
        .executableTarget(
            name: "Folio",
            dependencies: ["CTintaCore"],
            path: "Sources/Folio",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreText"),
                .linkedFramework("CoreGraphics"),
                .linkedLibrary("c++")
            ]
        )
    ],
    cxxLanguageStandard: .cxx17
)
