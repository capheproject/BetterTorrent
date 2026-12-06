import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 280)
        } detail: {
            detail
                .inspector(isPresented: $model.showInspector) {
                    InspectorView()
                        .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
                }
        }
        .navigationTitle(model.title)
        .navigationSubtitle(model.subtitle)
        .searchable(text: $model.search, placement: .toolbar, prompt: "Search")
        .toolbar { toolbar }
        .sheet(item: $model.addDraft) { draft in
            AddTorrentSheet(draft: draft)
        }
        .confirmationDialog(removeTitle, isPresented: removeBinding, titleVisibility: .visible, presenting: model.removeRequest) { req in
            if req.deleteFiles {
                Button("Remove and Delete Files", role: .destructive) { model.remove(req.hashes, deleteFiles: true) }
            } else {
                Button("Remove", role: .destructive) { model.remove(req.hashes, deleteFiles: false) }
                Button("Remove and Delete Files", role: .destructive) { model.remove(req.hashes, deleteFiles: true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { req in
            Text(req.deleteFiles ? "Downloaded files will be moved to the Trash." : "Downloaded files stay where they are unless you choose to delete them.")
        }
        .alert("Something went wrong", isPresented: errorBinding) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.handleOpen(urls)
            return true
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.engineState {
        case .starting:
            ProgressView("Starting engine…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView {
                Label("Engine not running", systemImage: "bolt.horizontal.circle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { model.restartEngine() }
            }
        case .running:
            TorrentListView()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { model.chooseTorrentFiles() } label: {
                Label("Add", systemImage: "plus")
            }
            .help("Add a torrent file or magnet link")
            .contextMenu {
                Button("Add Torrent File…") { model.chooseTorrentFiles() }
                Button("Add Magnet Link…") { model.openAddSheet() }
            }

            Button { model.toggleSelection() } label: {
                Label(model.selectionAllStopped ? "Resume" : "Pause",
                      systemImage: model.selectionAllStopped ? "play.fill" : "pause.fill")
            }
            .help(model.selectionAllStopped ? "Resume" : "Pause")
            .disabled(model.selection.isEmpty)

            Button { model.requestRemove(Array(model.selection)) } label: {
                Label("Remove", systemImage: "trash")
            }
            .help("Remove")
            .disabled(model.selection.isEmpty)
        }
        ToolbarItem(placement: .primaryAction) {
            Button { model.showInspector.toggle() } label: {
                Label("Inspector", systemImage: "sidebar.trailing")
            }
            .help(model.showInspector ? "Hide Inspector" : "Show Inspector")
        }
    }

    private var removeTitle: String {
        guard let r = model.removeRequest else { return "" }
        return r.names.count == 1 ? "Remove “\(r.names[0])”?" : "Remove \(r.names.count) torrents?"
    }

    private var removeBinding: Binding<Bool> {
        Binding(get: { model.removeRequest != nil }, set: { if !$0 { model.removeRequest = nil } })
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
    }
}
