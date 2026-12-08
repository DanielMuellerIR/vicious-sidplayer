import Foundation

public enum SIDFixtureBuilder {
    /// Erzeugt einen PSID-Kopf mit festbreiten Textfeldern und frei wählbarem 6502-Programm.
    /// Spezifische Format- und Fehlertests können die zurückgegebenen Bytes verändern.
    public static func psid(
        version: UInt16 = 2,
        loadAddress: UInt16 = 0x1000,
        initAddress: UInt16? = nil,
        playAddress: UInt16 = 0x1001,
        songs: UInt16 = 1,
        startSong: UInt16 = 1,
        flags: UInt16 = 0,
        title: String = "",
        author: String = "",
        info: String = "",
        program: [UInt8] = [0x60, 0x60]
    ) -> Data {
        let headerSize = version == 1 ? 0x76 : 0x7c
        var data = Data(repeating: 0, count: headerSize)
        data.replaceSubrange(0..<4, with: "PSID".utf8)

        func writeWord(_ value: UInt16, at offset: Int) {
            data[offset] = UInt8(value >> 8)
            data[offset + 1] = UInt8(truncatingIfNeeded: value)
        }
        writeWord(version, at: 4)
        writeWord(UInt16(headerSize), at: 6)
        writeWord(loadAddress, at: 8)
        writeWord(initAddress ?? loadAddress, at: 10)
        writeWord(playAddress, at: 12)
        writeWord(songs, at: 14)
        writeWord(startSong, at: 16)
        if version != 1 { writeWord(flags, at: 0x76) }
        for (offset, string) in [(0x16, title), (0x36, author), (0x56, info)] {
            let bytes = (string.data(using: .windowsCP1252) ?? string.data(using: .isoLatin1) ?? Data(string.utf8))
                .prefix(31)
            data.replaceSubrange(offset..<(offset + bytes.count), with: bytes)
        }
        data.append(contentsOf: program)
        return data
    }
}
