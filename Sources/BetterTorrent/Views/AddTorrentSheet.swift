import SwiftUI
import UniformTypeIdentifiers

struct AddTorrentSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @ViewState var draft: AddDraft
    @ViewState private var importing = false
    @ViewState private var dropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add Torrent").font(.title3.weight(.bold))

            dropZone

            VStack(alignment: .leading, spacing: 6) {
                Text("Or paste magnet links (one per line)").font(.callout).foregroundStyle(.secondary)
                TextEditor(text: $draft.magnets)
                    .font(.system(.callout, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 64)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
            }

            Form {
                LabeledContent("Save to") {
                    HStack {
                        Text(Fmt.path(draft.savePath)).lineLimit(1).truncationMode(.head)
                        Button("Choose…") { chooseFolder() }
                    }
                }
                if !model.categories.isEmpty {
                    Picker("Category", selection: $draft.category) {
                        Text("None").tag("")
                        ForEach(model.categories, id: \.self) { Text($0).tag($0) }
                    }
                }
                Toggle("Start downloading immediately", isOn: $draft.startNow)
                    .toggleStyle(.switch)
            }
            .formStyle(.columns)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { close() }
                    .keyboardShortcut(.cancelAction)
                Button("Add") {
                    model.submit(draft)
                    close()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canAdd)
            }
        }
        .padding(22)
        .frame(width: 500)
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: [UTType(filenameExtension: "torrent") ?? .data],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { draft.files += urls }
        }
        .onAppear {
            if draft.magnets.isEmpty, let clip = NSPasteboard.general.string(forType: .string),
               clip.lowercased().hasPrefix("magnet:") {
                draft.magnets = clip
            }
        }
    }

    private var dropZone: some View {
        VStack(spacing: 8) {
            if draft.files.isEmpty {
                Image(systemName: "arrow.down.doc").font(.title2).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text("Drop .torrent files here, or").foregroundStyle(.secondary)
                    Button("choose files…") { importing = true }.buttonStyle(.link)
                }
            } else {
                ForEach(draft.files, id: \.self) { f in
                    HStack {
                        Image(systemName: "doc").foregroundStyle(.secondary)
                        Text(f.lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button { draft.files.removeAll { $0 == f } } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .accessibilityLabel("Remove \(f.lastPathComponent)")
                    }
                }
                Button("Add more…") { importing = true }.buttonStyle(.link)
            }
        }
        .font(.callout)
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(dropTargeted ? Color.btAccent.opacity(0.08) : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .foregroundStyle(dropTargeted ? Color.btAccent : Color.secondary.opacity(0.4)))
        .dropDestination(for: URL.self) { urls, _ in
            let torrents = urls.filter { $0.pathExtension.lowercased() == "torrent" }
            let magnets = urls.filter { $0.scheme == "magnet" }.map(\.absoluteString)
            draft.files += torrents
            if !magnets.isEmpty { draft.magnets += (draft.magnets.isEmpty ? "" : "\n") + magnets.joined(separator: "\n") }
            return !(torrents.isEmpty && magnets.isEmpty)
        } isTargeted: { dropTargeted = $0 }
    }

    private var canAdd: Bool {
        model.engineState == .running &&
            (!draft.files.isEmpty || !draft.magnets.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private func close() {
        model.addDraft = nil
        dismiss()
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: draft.savePath)
        if panel.runModal() == .OK, let url = panel.url { draft.savePath = url.path }
    }
}
