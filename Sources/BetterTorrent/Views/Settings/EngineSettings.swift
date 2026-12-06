import SwiftUI

// MARK: Downloads

struct DownloadSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        EngineGate {
            Form {
                LabeledContent("Save new downloads to") {
                    FolderField(path: model.prefString("save_path"))
                }
                Toggle(isOn: model.separateIncompleteFolder) {
                    Text("Keep unfinished downloads in a separate folder")
                    Text(model.prefs["temp_path_enabled"]?.bool == true
                         ? "Files move to your downloads folder when they finish."
                         : "Unfinished files end in “.!qB” until they finish, so you can tell them apart.")
                }
                if model.prefs["temp_path_enabled"]?.bool == true {
                    LabeledContent("Unfinished downloads") { FolderField(path: model.prefString("temp_path")) }
                }
                Toggle("Start downloads as soon as they are added", isOn: startNow)

                Section {
                    Toggle("Stop seeding when ratio reaches", isOn: model.prefBool("max_ratio_enabled"))
                    if model.prefs["max_ratio_enabled"]?.bool == true {
                        TextField("Ratio", value: model.prefDouble("max_ratio"), format: .number.precision(.fractionLength(0...2)))
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    /// qBittorrent 5 uses add_stopped_enabled; 4.x used start_paused_enabled.
    private var startNow: Binding<Bool> {
        let key = model.hasPref("add_stopped_enabled") ? "add_stopped_enabled" : "start_paused_enabled"
        let b = model.prefBool(key)
        return Binding(get: { !b.wrappedValue }, set: { b.wrappedValue = !$0 })
    }
}

// MARK: Speed

struct SpeedSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        EngineGate {
            Form {
                Section {
                    LimitField(title: "Download limit", value: model.prefInt("dl_limit", scale: 1024))
                    LimitField(title: "Upload limit", value: model.prefInt("up_limit", scale: 1024))
                } footer: {
                    Text("0 means unlimited.").foregroundStyle(.secondary)
                }
                Section("Slower limits") {
                    LimitField(title: "Download limit", value: model.prefInt("alt_dl_limit", scale: 1024))
                    LimitField(title: "Upload limit", value: model.prefInt("alt_up_limit", scale: 1024))
                    Toggle("Use slower limits on a schedule", isOn: model.prefBool("scheduler_enabled"))
                }
            }
            .formStyle(.grouped)
        }
    }
}

// MARK: Network

struct NetworkSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        EngineGate {
            Form {
                LabeledContent("Listening port") {
                    TextField("Port", value: model.prefInt("listen_port"), format: .number.grouping(.never))
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
                Toggle("Set up port forwarding on my router automatically", isOn: model.prefBool("upnp"))
                Picker("Encryption", selection: model.prefInt("encryption")) {
                    Text("Prefer encrypted").tag(0)
                    Text("Require encryption").tag(1)
                    Text("Off").tag(2)
                }
            }
            .formStyle(.grouped)
        }
    }
}
