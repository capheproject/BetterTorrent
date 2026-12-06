import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        List(selection: $model.sidebar) {
            Section("Library") {
                ForEach(LibraryFilter.allCases) { f in
                    if f != .errors || model.count(.errors) > 0 {
                        Label(f.title, systemImage: f.symbol)
                            .badge(model.count(f))
                            .tag(SidebarItem.library(f))
                    }
                }
            }
            if !model.categories.isEmpty {
                Section("Categories") {
                    ForEach(model.categories, id: \.self) { c in
                        Label(c, systemImage: "folder")
                            .badge(model.torrents.filter { $0.category == c }.count)
                            .tag(SidebarItem.category(c))
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) { footer }
    }

    private var footer: some View {
        VStack(spacing: 5) {
            row("Download", "arrow.down", Fmt.speed(model.dlSpeed), bold: true)
            row("Upload", "arrow.up", Fmt.speed(model.upSpeed), bold: true)
            row("Free space", "internaldrive", model.freeSpace > 0 ? Fmt.bytes(model.freeSpace) : "—", bold: false)
        }
        .font(.caption)
        .monospacedDigit()
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Divider().padding(.horizontal, 12) }
    }

    private func row(_ title: String, _ symbol: String, _ value: String, bold: Bool) -> some View {
        HStack {
            Label(title, systemImage: symbol).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(bold ? .semibold : .regular)
        }
    }
}
