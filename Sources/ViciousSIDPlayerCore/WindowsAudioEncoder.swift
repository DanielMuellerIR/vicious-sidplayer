#if os(Windows)
    import Foundation

    /// Der Renderer und die Benennung bleiben plattformneutral. Nur die beiden
    /// Codecs werden durch die fest mitgelieferten, netzwerkfreien Werkzeuge ergänzt.
    enum WindowsAudioEncoder {
        private static let directory = Bundle.main.executableURL!.deletingLastPathComponent()
        private static func tool(_ name: String) -> URL {
            directory.appendingPathComponent(name + ".exe")
        }
        static let isAvailable = ["ffmpeg", "ffprobe"].allSatisfy {
            FileManager.default.fileExists(atPath: tool($0).path)
        }

        private static func run(_ name: String, _ arguments: [String], output: FileHandle? = nil) throws {
            try Task.checkCancellation()
            let process = Process()
            process.executableURL = tool(name)
            process.arguments = ["-v", "error"] + arguments
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output ?? FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            while process.isRunning {
                if Task.isCancelled {
                    process.terminate()
                    process.waitUntilExit()
                    throw CancellationError()
                }
                Thread.sleep(forTimeInterval: 0.025)
            }
            guard process.terminationStatus == 0 else {
                throw AudioExportError.codecFailure(process.terminationStatus)
            }
        }

        static func encode(
            pcm: URL, to destination: URL, format: AudioExportFormat,
            quality: AACExportQuality, channels: Int, frames: Int
        ) throws {
            guard format != .wav, isAvailable else { throw AudioExportError.encoderUnavailable(format.displayName) }
            let codec = format == .flac ? ["-c:a", "flac"] : ["-c:a", "aac", "-b:a", String(quality.rawValue)]
            try run("ffmpeg", ["-nostdin", "-n", "-i", pcm.path, "-map", "0:a:0"] + codec + [destination.path])
            if format == .flac {
                try FLACMetadataWriter.validate(destination, channels: channels, frames: frames)
            }
        }

        static func tagAAC(
            _ metadata: AudioExportMetadata, source: URL, to destination: URL,
            channels: Int, frames: Int
        ) throws {
            try run(
                "ffmpeg",
                [
                    "-nostdin", "-n", "-i", source.path, "-map", "0:a:0", "-c:a", "copy",
                    "-metadata", "title=\(metadata.title)", "-metadata", "artist=\(metadata.artist)",
                    "-metadata", "album=\(metadata.album)", "-metadata", "comment=\(metadata.comment)",
                    "-metadata", "track=\(metadata.track)/\(metadata.trackCount)", destination.path,
                ])
            // Die Ausgabe enthält nur feste numerische Felder und keinen Titel.
            let info = source.deletingLastPathComponent().appendingPathComponent("stream.json")
            try Data().write(to: info, options: .withoutOverwriting)
            let handle = try FileHandle(forWritingTo: info)
            defer { try? handle.close() }
            try run(
                "ffprobe",
                [
                    "-select_streams", "a:0", "-show_entries",
                    "stream=codec_name,channels,sample_rate,duration", "-of", "json", destination.path,
                ],
                output: handle)
            try handle.close()
            struct Result: Decodable {
                struct Stream: Decodable {
                    let codec_name: String
                    let channels: Int
                    let sample_rate: String
                    let duration: String
                }
                let streams: [Stream]
            }
            let result = try JSONDecoder().decode(Result.self, from: Data(contentsOf: info))
            guard let stream = result.streams.first, stream.codec_name == "aac", stream.channels == channels,
                stream.sample_rate == "44100", let seconds = Double(stream.duration),
                abs(seconds * 44100 - Double(frames)) <= 1024
            else { throw AudioExportError.invalidEncodedFile }
        }
    }
#endif
