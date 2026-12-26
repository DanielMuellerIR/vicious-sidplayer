import SwiftUI
import ViciousSIDPlayerCore
import ViciousSIDPlayerUI

struct AudioExportView: View {
    let presentation: AudioExportPresentation
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = AudioExportController()
    @State private var choiceID = 0
    @State private var mixMode = AudioExportMixChoice.full
    @State private var channel = 0
    @State private var filterEnabled = true
    @State private var durationText = ""
    @State private var aacQuality = AACExportQuality.standard
    @State private var directory: URL?
    @State private var localError: String?
    @State private var sharedFiles: ExportedFiles?
    @FocusState private var isEditingDuration: Bool

    private var choice: AudioExportChoice? { presentation.choices.first { $0.id == choiceID } }
    private var missingChannel: Bool {
        mixMode == .channel && controller.selectedItems.contains { !$0.activeChips.contains(channel / 3) }
    }
    private var options: AudioExportOptions {
        var value = presentation.options
        value.filterEnabled = filterEnabled
        value.format = controller.format
        value.aacQuality = aacQuality
        value.mix = mixMode.configuration(for: presentation.analysisMix, channel: channel)
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                if controller.state != .finished {
                    configuration.disabled(controller.isWorking)
                }
                if controller.isWorking {
                    Section {
                        ProgressView(value: controller.progress?.fraction ?? 0)
                        Text(AudioExportPresentationText.phase(for: controller))
                        if let progress = controller.progress {
                            Text(verbatim: "\(progress.completedFiles)/\(progress.totalFiles) · \(progress.fileName)")
                                .font(.caption)
                        }
                        Button {
                            controller.cancel()
                        } label: {
                            Text("Abbrechen").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                        }.disabled(controller.state == .cancelling)
                    }
                } else if let result = controller.result {
                    resultView(result)
                } else if controller.state == .ready {
                    preview
                    Section {
                        Text("Ausgewählt: \(controller.selectedIDs.count)")
                        Text(AudioExportPresentationText.size(for: controller, quality: aacQuality))
                            .foregroundStyle(.secondary)
                        Button {
                            if let directory { controller.export(directory: directory, options: options) }
                        } label: {
                            Text("Exportieren").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!controller.canExport || missingChannel || directory == nil)
                    }
                }
                if let error = controller.error ?? localError {
                    Section { Text(error).foregroundStyle(.red).textSelection(.enabled) }
                }
                if let error = controller.formatError { Section { Text(error).foregroundStyle(.red) } }
            }
            .navigationTitle("Audio exportieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Schließen").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }.disabled(controller.isWorking)
                }
            }
        }
        .interactiveDismissDisabled(controller.isWorking)
        .sheet(item: $sharedFiles) { ShareSheet(urls: $0.urls) }
        .task(id: choiceID) {
            isEditingDuration = false
            durationText = ""
            if let choice {
                controller.prepare(sources: choice.sources, durations: presentation.durations, directory: directory)
            }
        }
        .onAppear {
            filterEnabled = presentation.options.filterEnabled
            guard directory == nil else { return }
            do {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
                    "Audio-Export", isDirectory: true
                )
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                directory = folder
            } catch { localError = error.localizedDescription }
        }
        .onDisappear { controller.cancel() }
    }

    @ViewBuilder private var configuration: some View {
        Section("Dateiformat") {
            Picker("Format", selection: Binding(get: { controller.format }, set: { controller.setFormat($0) })) {
                ForEach(AudioExportFormat.allCases) { Text(verbatim: $0.displayName).tag($0) }
            }
            if controller.format == .m4a {
                Picker("Bitrate", selection: $aacQuality) {
                    ForEach(AACExportQuality.allCases) { Text(verbatim: $0.displayName).tag($0) }
                }
            }
            Text(controller.format.description).font(.caption).foregroundStyle(.secondary)
            if controller.format != .wav {
                Text("Metadaten: SID-Titel, Autor, SID-Info und Subtune.").font(.caption).foregroundStyle(.secondary)
            }
        }
        Section("Auswahl und Mix") {
            Picker("Auswahl", selection: $choiceID) {
                ForEach(presentation.choices) { Text($0.title).tag($0.id) }
            }
            Picker("Mix", selection: $mixMode) {
                ForEach(AudioExportMixChoice.allCases) { choice in choice.label.tag(choice) }
            }
            if mixMode == .channel {
                Picker("Kanal", selection: $channel) {
                    ForEach(0..<9, id: \.self) { channel in
                        Text(verbatim: "SID \(channel / 3 + 1) · V\(channel % 3 + 1)").tag(channel)
                    }
                }
            }
            Button {
                filterEnabled.toggle()
            } label: {
                Label(
                    filterEnabled ? AppLocalization.string("Filter an") : AppLocalization.string("Filter aus"),
                    systemImage: "waveform.path"
                )
                .frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.bordered).tint(filterEnabled ? .accentColor : .orange)
            Text("Getrennte Kanaldateien lassen sich wegen Rundung und Clipping nicht bitgenau addieren.")
                .font(.caption).foregroundStyle(.secondary)
            if missingChannel { Text("Der gewählte Kanal fehlt in mindestens einer Datei.").foregroundStyle(.red) }
            Text(
                verbatim:
                    "SID: \(presentation.options.modelOverride.map(String.init) ?? "Auto") · \(presentation.options.clockMode.rawValue.uppercased()) · Fade \(presentation.options.fadeOutSeconds) s"
            )
            .font(.caption.monospaced()).foregroundStyle(.secondary)
        }
        Section("Dauer") {
            TextField("Automatische Dauer oder Sekunden / m:ss", text: $durationText)
                .keyboardType(.numbersAndPunctuation).textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($isEditingDuration).submitLabel(.done).onSubmit { applyDuration() }
                .frame(minHeight: 44)
            Button {
                applyDuration()
            } label: {
                Text("Dauer übernehmen").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(
                    Rectangle())
            }
            Text(
                "Leer lassen für eigene Endzeit → HVSC → SID-Datei → Cache → 6-Minuten-Fallback. Eine manuelle Dauer gilt für alle Einträge."
            )
            .font(.caption).foregroundStyle(.secondary)
            Button {
                controller.setSlice(controller.isUsingSlice ? nil : choice?.slice)
            } label: {
                Label(
                    "A/B-Ausschnitt exportieren",
                    systemImage: controller.isUsingSlice ? "checkmark.square.fill" : "square"
                )
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(choice?.slice == nil || controller.state != .ready)
            .accessibilityValue(controller.isUsingSlice ? Text("An") : Text("Aus"))
        }
    }

    private func applyDuration() {
        controller.setDuration(durationText)
        isEditingDuration = false
    }

    private var preview: some View {
        Section("Exportvorschau") {
            HStack {
                Button {
                    controller.selectAll(true)
                } label: {
                    Text("Alle").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                Spacer()
                Button {
                    controller.selectAll(false)
                } label: {
                    Text("Keine").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
            }.buttonStyle(.borderless)
            ScrollView {
                AudioExportPreviewRows(controller: controller, fileNameLines: 2, rowSpacing: 8)
            }.frame(height: 240)
        }
    }

    @ViewBuilder private func resultView(_ result: AudioExportResult) -> some View {
        Section {
            Text(AudioExportPresentationText.result(for: result))
            Text("Fertige Dateien: \(result.files.count)")
            if !result.files.isEmpty {
                Button {
                    sharedFiles = ExportedFiles(urls: result.files)
                } label: {
                    Label("Dateien teilen …", systemImage: "square.and.arrow.up").frame(
                        maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.borderedProminent)
            }
            ScrollView {
                LazyVStack(alignment: .leading) {
                    ForEach(result.files, id: \.self) { Text($0.lastPathComponent).textSelection(.enabled) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 240)
        }
    }

}
