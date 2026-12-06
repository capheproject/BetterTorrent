import SwiftUI

struct InspectorView: View {
    @Environment(AppModel.self) private var model

    enum Tab: String, CaseIterable, Identifiable {
        case general = "General", files = "Files", peers = "Peers", trackers = "Trackers"
        var id: String { rawValue }
    }

    @ViewState private var tab: Tab = .general
    @ViewState private var props: [String: JSONValue] = [:]
    @ViewState private var files: [TorrentFile] = []
    @ViewState private var peers: [Peer] = []
    @ViewState private var trackers: [Tracker] = []

    var body: some View {
        if let t = model.singleSelection {
            // Header and tabs stay put above a scroll view that holds only the tab's content.
            // The header's height is bounded (name limited to 3 lines) and the scroll view may
            // shrink to nothing, so the Inspector never asks for more height than the window has
            // (that pushed the whole window's content off screen). The tabs must not sit inside
            // the scroll view: there, its content container covered them and swallowed clicks.
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.displayName)
                            .font(.headline)
                            .lineLimit(3)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .help(t.displayName)
                        Text("\(t.status.label) · \(Fmt.percent(t.progress))")
                            .font(.caption)
                            .foregroundStyle(t.status.color)
                    }

                    Picker("Section", selection: $tab) {
                        ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

                ScrollView {
                    Group {
                        switch tab {
                        case .general: general(t)
                        case .files: filesView(t)
                        case .peers: peersView
                        case .trackers: trackersView
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 0, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .task(id: "\(t.id)-\(tab.rawValue)") { await poll(hash: t.id) }
        } else {
            ContentUnavailableView(model.selection.isEmpty ? "No selection" : "\(model.selection.count) torrents selected",
                                   systemImage: "sidebar.trailing",
                                   description: Text(model.selection.isEmpty ? "Select a torrent to see its details." : "Select a single torrent to see its details."))
        }
    }

    private func poll(hash: String) async {
        props = [:]; files = []; peers = []; trackers = []
        while !Task.isCancelled {
            guard let client = model.client else { return }
            switch tab {
            case .general: if let p = try? await client.properties(hash: hash) { props = p }
            case .files: if let f = try? await client.files(hash: hash) { files = f }
            case .peers: if let p = try? await client.peers(hash: hash) { peers = p }
            case .trackers: if let tr = try? await client.trackers(hash: hash) { trackers = tr }
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    // MARK: General

    private func general(_ t: Torrent) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 9) {
            info("Size", Fmt.bytes(t.size))
            info("Downloaded", "\(Fmt.bytes(t.completed)) of \(Fmt.bytes(t.size))")
            info("Uploaded", Fmt.bytes(t.uploaded))
            info("Speed", "↓ \(Fmt.speed(t.dlspeed))  ↑ \(Fmt.speed(t.upspeed))")
            info("Time left", Fmt.eta(t.eta) ?? "—")
            info("Seeds", "\(t.numSeeds) connected (\(t.numComplete) in swarm)")
            info("Peers", "\(t.numLeechs) connected (\(t.numIncomplete) in swarm)")
            info("Ratio", Fmt.ratio(t.ratio))
            info("Category", t.category.isEmpty ? "None" : t.category)
            info("Added", Fmt.date(t.addedOn))
            info("Completed", Fmt.date(t.completionOn))
            info("Save path", Fmt.path(t.savePath))
            if let pieces = props["pieces_num"]?.int, let size = props["piece_size"]?.int, pieces > 0 {
                info("Pieces", "\(pieces) × \(Fmt.bytes(size))")
            }
            if let comment = props["comment"]?.string, !comment.isEmpty { info("Comment", comment) }
            if let by = props["created_by"]?.string, !by.isEmpty { info("Created by", by) }
            GridRow {
                Text("Info hash").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                Text(t.id)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(t.id)
            }
        }
        .font(.callout)
    }

    private func info(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
            Text(value)
                .lineLimit(1...3)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .help(value)
        }
    }

    // MARK: Files

    private static let priorities: [(Int, String)] = [(0, "Skip"), (1, "Normal"), (6, "High"), (7, "Highest")]

    private func filesView(_ t: Torrent) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if files.isEmpty {
                Text(t.status == .metadata ? "Files appear once the torrent's info has been fetched." : "Loading files…")
                    .foregroundStyle(.secondary)
            }
            ForEach(files) { f in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(f.name).lineLimit(2).truncationMode(.middle)
                        Spacer()
                        Text(Fmt.bytes(f.size)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    HStack(spacing: 10) {
                        ProgressBar(value: f.progress, color: f.priority == 0 ? .secondary : .btAccent)
                        Menu(Self.priorities.first { $0.0 == f.priority }?.1 ?? "Normal") {
                            ForEach(Self.priorities, id: \.0) { p in
                                Button(p.1) { model.setFilePriority(hash: t.id, ids: [f.id], priority: p.0) }
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
                .font(.callout)
                .padding(.vertical, 8)
                Divider()
            }
        }
    }

    // MARK: Peers

    private var peersView: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if peers.isEmpty { Text("No peers connected.").foregroundStyle(.secondary) }
            ForEach(peers) { p in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.id).monospacedDigit()
                        Text([p.client, p.country.uppercased()].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("↓ \(Fmt.speed(p.dlSpeed))")
                        Text("↑ \(Fmt.speed(p.upSpeed))").foregroundStyle(.secondary)
                    }
                    .font(.caption)
                    .monospacedDigit()
                }
                .font(.callout)
                .padding(.vertical, 7)
                Divider()
            }
        }
    }

    // MARK: Trackers

    private var trackersView: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if trackers.isEmpty { Text("Loading trackers…").foregroundStyle(.secondary) }
            ForEach(trackers) { tr in
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr.url).textSelection(.enabled).lineLimit(2)
                    Text([tr.statusText, tr.message, tr.seeds >= 0 ? "\(tr.seeds) seeds" : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(tr.status == 4 ? Color.btError : .secondary)
                }
                .font(.callout)
                .padding(.vertical, 7)
                Divider()
            }
        }
    }
}
