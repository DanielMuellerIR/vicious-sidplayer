// swift-tools-version: 6.0
import PackageDescription

// Plattform-Weiche für die Desktop-Ports.
//
// SwiftUI-App und Quick-Look-Extension brauchen AppKit/QuickLookUI — die gibt es
// auf Linux und Windows nicht. Wuerden sie im Paket stehen bleiben, scheiterten dort `swift
// build` UND `swift test`, weil SwiftPM immer das ganze Paket uebersetzt (auch
// wenn man nur die Tests will). Deshalb kommen sie unten per `#if os(macOS)`
// nur auf Apple-Rechnern ueberhaupt ins Paket.
//
// Das `#if` wird beim Auswerten dieser Datei ausgefuehrt, gilt also fuer den
// Rechner, der gerade baut. Ergebnis: auf den unterstützten Plattformen genuegen die
// normalen Kommandos ohne Sonderflags:
//
//   swift build
//   swift test
//
// Die `platforms:`-Angabe setzt nur das macOS-Minimum und hat auf Linux keine
// Wirkung.

var products: [Product] = [
    // Plattformuebergreifendes CLI (macOS, Linux und Windows). Der Produktname ist zugleich
    // der Name des fertigen Binaries.
    .executable(name: "vicious-sid", targets: ["ViciousSIDPlayerCLI"]),
    .library(name: "ViciousSIDPlayerCore", targets: ["ViciousSIDPlayerCore"]),
    .library(name: "ViciousSIDTestSupport", targets: ["ViciousSIDTestSupport"]),
    .executable(name: "vicious-sid-desktop-engine", targets: ["ViciousSIDDesktopRunner"]),
]

var dependencies: [Package.Dependency] = []

#if os(Windows)
    let windowsAudio: [Target.Dependency] = ["CWASAPI"]
    // Der von SwiftPM erzeugte Bundle-Zugriff enthält das lokale Buildverzeichnis
    // selbst dann, wenn der MSVC-Linker ihn nicht braucht. Für das Windows-Paket
    // kopiert stage.ps1 die Sprachdateien direkt neben die Programme.
    let packageResources = Context.environment["VICIOUS_SID_DISTRIBUTION"] != "1"
#else
    let windowsAudio: [Target.Dependency] = []
    let packageResources = true
#endif

var targets: [Target] = [
    .target(name: "CRealtimeAudio"),
    .target(name: "ViciousSIDTestSupport", path: "Tests/SIDTestSupport"),
    // ALSA-Systembibliothek (nur Linux; siehe Sources/CALSA/module.modulemap).
    // Braucht auf dem Build-Rechner das Paket libasound2-dev.
    .systemLibrary(
        name: "CALSA",
        path: "Sources/CALSA",
        pkgConfig: "alsa",
        providers: [
            .apt(["libasound2-dev"])
        ]
    ),
    // D-Bus-Systembibliothek (nur Linux; siehe Sources/CDBus/module.modulemap).
    // Fuer MPRIS2: Medientasten und Sound-Applet des Desktops. Braucht auf dem
    // Build-Rechner das Paket libdbus-1-dev.
    .systemLibrary(
        name: "CDBus",
        path: "Sources/CDBus",
        pkgConfig: "dbus-1",
        providers: [
            .apt(["libdbus-1-dev"])
        ]
    ),
    .target(
        name: "ViciousSIDPlayerCore",
        dependencies: windowsAudio + [
            // Nur der Linux-Build zieht ALSA herein — auf macOS laeuft die
            // Ausgabe ueber AVAudioEngine und CALSA wird nie angefasst.
            .target(name: "CALSA", condition: .when(platforms: [.linux])),
            .target(name: "CRealtimeAudio", condition: .when(platforms: [.macOS, .iOS])),
        ],
        path: "Sources/ViciousSIDPlayerCore",
        exclude: packageResources ? [] : ["Resources"],
        resources: packageResources ? [.process("Resources")] : []
    ),
    // Der CLI-Player und die Desktop-App nutzen dieselben Audio-Backends.
    .executableTarget(
        name: "ViciousSIDPlayerCLI",
        dependencies: [
            "ViciousSIDPlayerCore",
            // MPRIS2 gibt es nur auf Linux — auf macOS wird CDBus nie angefasst.
            .target(name: "CDBus", condition: .when(platforms: [.linux])),
        ],
        path: "Sources/ViciousSIDPlayerCLI"
    ),
    .executableTarget(name: "ViciousSIDDesktopRunner", dependencies: ["ViciousSIDDesktop"]),
    .target(
        name: "ViciousSIDDesktop",
        dependencies: ["ViciousSIDPlayerCore"],
        path: "Sources/ViciousSIDDesktop"
    ),
    // Headless-Crash-Checker (siehe Tools/sidcheck/main.swift) — findet harte
    // Traps in der Emulation, ohne die GUI zu starten.
    .executableTarget(
        name: "sidcheck",
        dependencies: ["ViciousSIDPlayerCore"],
        path: "Tools/sidcheck"
    ),
    .testTarget(
        name: "ViciousSIDDesktopTests",
        dependencies: ["ViciousSIDDesktop", "ViciousSIDPlayerCore", "ViciousSIDTestSupport"],
        path: "Tests/ViciousSIDDesktopTests"),
    .testTarget(
        name: "ViciousSIDPlayerTests",
        dependencies: ["ViciousSIDPlayerCore", "ViciousSIDTestSupport"],
        path: "Tests/ViciousSIDPlayerTests"
    ),
]

// Nur auf Apple-Rechnern: die SwiftUI-App und die Quick-Look-Extension.
// Auf Linux existieren diese Targets gar nicht erst — siehe Erklaerung oben.
#if os(macOS)
    // Update-Code bekommt neue Versionen nur nach bewusster Prüfung.
    dependencies.append(.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.0"))
    products.append(.executable(name: "ViciousSIDPlayerApp", targets: ["ViciousSIDPlayerApp"]))
    products.append(.library(name: "ViciousSIDPlayerUI", targets: ["ViciousSIDPlayerUI"]))
    targets.append(.target(name: "ViciousSIDPlayerUI", dependencies: ["ViciousSIDPlayerCore"]))
    targets.append(
        .testTarget(
            name: "ViciousSIDPlayerAppTests",
            dependencies: ["ViciousSIDPlayerApp", "ViciousSIDPlayerCore", "ViciousSIDTestSupport"]))

    targets.append(
        .executableTarget(
            name: "ViciousSIDPlayerApp",
            dependencies: [
                "ViciousSIDPlayerCore",
                "ViciousSIDPlayerUI",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            path: "Sources/ViciousSIDPlayerApp",
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@loader_path/../Frameworks"])
            ]
        )
    )

    // Quick-Look-Preview-Extension: spielt .sid-Dateien direkt im Finder-
    // Quick-Look (Leertaste) ab. App-Extensions starten nicht ueber main(),
    // sondern ueber NSExtensionMain aus Foundation — deshalb das Linker-Flag
    // "-e _NSExtensionMain". build_app.sh verpackt das Binary als
    // "Contents/PlugIns/ViciousSIDQuickLook.appex" ins App-Bundle.
    targets.append(
        .executableTarget(
            name: "ViciousSIDQuickLook",
            dependencies: ["ViciousSIDPlayerCore"],
            path: "Sources/ViciousSIDQuickLook",
            linkerSettings: [
                .linkedFramework("QuickLookUI"),
                .unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"]),
            ]
        )
    )
    targets.append(
        .testTarget(name: "ViciousSIDQuickLookTests", dependencies: ["ViciousSIDQuickLook", "ViciousSIDTestSupport"]))
#endif

#if os(Windows)
    targets.append(
        .target(
            name: "CWASAPI", publicHeadersPath: "include",
            linkerSettings: [.linkedLibrary("ole32"), .linkedLibrary("avrt")]))
#endif

let package = Package(
    name: "ViciousSIDPlayer",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v13),
        // iOS-Minimum der iPhone-App (siehe ios/). Nur der Core wird fuer iOS
        // gebaut; die Mac-Targets oben stehen zwar im Manifest (das `#if
        // os(macOS)` gilt fuer den BAU-Rechner, nicht fuer die Zielplattform),
        // werden von einem iOS-Build aber nie angefasst, weil Xcode nur die
        // tatsaechlich verlinkten Produkte uebersetzt.
        .iOS(.v17),
    ],
    products: products,
    dependencies: dependencies,
    targets: targets
)
