import SwiftUI

struct TorrentListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let items = model.visibleTorrents

        List(selection: $model.selection) {
            ForEach(items) { t in
                TorrentRow(torrent: t)
                    .tag(t.id)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: String.self) { ids in
            menu(for: ids)
        } primaryAction: { ids in
            model.showInFinder(model.torrents.filter { ids.contains($0.id) })
        }
        .onKeyPress(.space) {
            model.toggleSelection()
            return .handled
        }
        .overlay {
            if items.isEmpty { emptyState }
        }
    }

    @ViewBuilder
    private func menu(for ids: Set<String>) -> some View {
        let ts = model.torrents.filter { ids.contains($0.id) }
        if !ts.isEmpty {
            if ts.allSatisfy(\.isStopped) {
                Button("Resume") { model.resume(Array(ids)) }
            } else {
                Button("Pause") { model.pause(Array(ids)) }
            }
            Divider()
            Button("Show in Finder") { model.showInFinder(ts) }
            Button("Copy Magnet Link") { model.copyMagnets(ts) }
            Menu("Set Category") {
                Button("None") { model.setCategory(Array(ids), "") }
                ForEach(model.categories, id: \.self) { c in
                    Button(c) { model.setCategory(Array(ids), c) }
                }
            }
            Divider()
            Button("Show Inspector") {
                model.selection = ids
                model.showInspector = true
            }
            Divider()
            Button("Remove…", role: .destructive) { model.requestRemove(Array(ids)) }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !model.search.isEmpty {
            ContentUnavailableView.search(text: model.search)
        } else if model.torrents.isEmpty {
            ContentUnavailableView {
                Label("No torrents yet", systemImage: "arrow.down.circle")
            } description: {
                Text("Drop a .torrent file or magnet link anywhere in this window.")
            } actions: {
                Button("Add Torrent…") { model.chooseTorrentFiles() }
                Button("Paste Magnet Link…") { model.openAddSheet() }
            }
        } else {
            ContentUnavailableView("Nothing here", systemImage: "tray",
                                   description: Text("No torrents match this filter."))
        }
    }
}

struct TorrentRow: View {
    @Environment(AppModel.self) private var model
    let torrent: Torrent

    var body: some View {
        let s = torrent.status
        HStack(spacing: 14) {
            Image(systemName: s.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(s.color)
                .frame(width: 34, height: 34)
                .background(s.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                // Name and status label when there's room; in a narrow list just the name (the
                // coloured icon still shows the state), so names never get squeezed away.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        name
                        Spacer(minLength: 8)
                        Text(s.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(s.color)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    name.help(s.label)
                }
                ProgressBar(value: torrent.progress, color: s.color)
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }

            Button { model.toggle(torrent) } label: {
                Image(systemName: torrent.isStopped ? "play.fill" : "pause.fill")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(.quaternary, in: Circle())
            }
            .buttonStyle(.plain)
            .help(torrent.isStopped ? "Resume" : "Pause")
            .accessibilityLabel(torrent.isStopped ? "Resume \(torrent.displayName)" : "Pause \(torrent.displayName)")
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
    }

    private var name: some View {
        Text(torrent.displayName)
            .fontWeight(.semibold)
            .lineLimit(1)
            .truncationMode(.middle)
    }

    private var details: String {
        let t = torrent
        switch t.status {
        case .downloading, .metadata:
            var parts = ["\(Fmt.bytes(t.completed)) of \(Fmt.bytes(t.size))", "↓ \(Fmt.speed(t.dlspeed))"]
            if let eta = Fmt.eta(t.eta) { parts.append(eta) }
            return parts.joined(separator: "  ·  ")
        case .seeding:
            return ["\(Fmt.bytes(t.size))", "↑ \(Fmt.speed(t.upspeed))", "Ratio \(Fmt.ratio(t.ratio))"].joined(separator: "  ·  ")
        case .finished:
            return "\(Fmt.bytes(t.size))  ·  Ratio \(Fmt.ratio(t.ratio))"
        case .paused:
            return "\(Fmt.bytes(t.completed)) of \(Fmt.bytes(t.size))  ·  \(Fmt.percent(t.progress))"
        case .error:
            return "Something is wrong with this torrent's files — open the Inspector for details"
        case .queued, .checking, .moving:
            return "\(Fmt.bytes(t.completed)) of \(Fmt.bytes(t.size))  ·  \(t.status.label)…"
        }
    }
}

struct ProgressBar: View {
    let value: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(color).frame(width: max(0, min(1, value)) * geo.size.width)
            }
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue(Fmt.percent(value))
    }
}
