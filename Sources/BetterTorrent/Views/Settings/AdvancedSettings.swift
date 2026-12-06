import SwiftUI

struct AdvancedSettings: View {
    @Environment(AppModel.self) private var model
    @ViewState private var showAll = false

    var body: some View {
        EngineGate {
            Form {
                Section {
                    Text("Most people never need to change these.").foregroundStyle(.secondary)
                }
                Section("Connections") {
                    NumberRow(title: "Maximum connections", value: model.prefInt("max_connec"))
                    NumberRow(title: "Per torrent", value: model.prefInt("max_connec_per_torrent"))
                    Toggle("Find peers via DHT", isOn: model.prefBool("dht"))
                    Toggle("Exchange peers with other clients (PeX)", isOn: model.prefBool("pex"))
                    Toggle("Find peers on the local network", isOn: model.prefBool("lsd"))
                }
                Section("Queue") {
                    Toggle("Limit how many torrents run at once", isOn: model.prefBool("queueing_enabled"))
                    if model.prefs["queueing_enabled"]?.bool == true {
                        NumberRow(title: "Active downloads", value: model.prefInt("max_active_downloads"))
                        NumberRow(title: "Active uploads", value: model.prefInt("max_active_uploads"))
                        NumberRow(title: "Active torrents", value: model.prefInt("max_active_torrents"))
                    }
                }
                Section("Privacy") {
                    Toggle("Anonymous mode", isOn: model.prefBool("anonymous_mode"))
                    Toggle("Filter IP addresses", isOn: model.prefBool("ip_filter_enabled"))
                    if model.prefs["ip_filter_enabled"]?.bool == true {
                        TextField("Filter file", text: model.prefString("ip_filter_path"))
                    }
                }
                Section("Engine") {
                    LabeledContent("Status") {
                        Text("Running")
                            .foregroundStyle(Color.btAccent)
                    }
                    if !model.engineVersion.isEmpty { LabeledContent("Version", value: model.engineVersion) }
                    LabeledContent("All engine options") {
                        Button("Show…") { showAll = true }
                    }
                    LabeledContent("Engine folder") {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([EngineManager.profileDir]) }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(minHeight: 460)
        .sheet(isPresented: $showAll) { AllPrefsSheet() }
    }
}

/// Every raw engine preference, for power users. Values are written straight to the engine.
struct AllPrefsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @ViewState private var filter = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("All Engine Options").font(.headline)
                Spacer()
                TextField("Filter", text: $filter).textFieldStyle(.roundedBorder).frame(width: 200)
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
            Divider()
            List(keys, id: \.self) { key in
                HStack {
                    Text(key).font(.system(.callout, design: .monospaced))
                    Spacer()
                    editor(for: key)
                }
            }
        }
        .frame(width: 620, height: 520)
    }

    private var keys: [String] {
        model.prefs.keys.filter { key in
            switch model.prefs[key] {
            case .bool, .number, .string: return filter.isEmpty || key.localizedCaseInsensitiveContains(filter)
            default: return false
            }
        }.sorted()
    }

    @ViewBuilder
    private func editor(for key: String) -> some View {
        switch model.prefs[key] {
        case .bool:
            Toggle(key, isOn: model.prefBool(key)).labelsHidden().toggleStyle(.switch).controlSize(.small)
        case .number:
            TextField(key, value: model.prefDouble(key), format: .number.grouping(.never))
                .labelsHidden().multilineTextAlignment(.trailing).frame(width: 120)
        default:
            TextField(key, text: model.prefString(key)).labelsHidden().frame(width: 220)
        }
    }
}
