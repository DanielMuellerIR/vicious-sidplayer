import ViciousSIDDesktop

// Der Windows-Linker würde den Einstiegspunkt der Engine sonst auch im
// XCTest-Runner wählen. Tests importieren ausschließlich das Bibliotheksziel.
await DesktopMain.run()
