import Foundation

enum LibraryFilter: String, CaseIterable, Identifiable, Hashable {
    case all, downloading, seeding, finished, paused, errors
    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .downloading: "Downloading"
        case .seeding: "Seeding"
        case .finished: "Finished"
        case .paused: "Paused"
        case .errors: "Errors"
        }
    }

    var symbol: String {
        switch self {
        case .all: "tray.full"
        case .downloading: "arrow.down.circle"
        case .seeding: "arrow.up.circle"
        case .finished: "checkmark.circle"
        case .paused: "pause.circle"
        case .errors: "exclamationmark.triangle"
        }
    }

    func matches(_ t: Torrent) -> Bool {
        let s = t.status
        switch self {
        case .all: return true
        case .downloading: return s == .downloading || s == .metadata || ([.queued, .checking, .moving].contains(s) && !t.isComplete)
        case .seeding: return s == .seeding || ([.queued, .checking, .moving].contains(s) && t.isComplete)
        case .finished: return s == .finished
        case .paused: return s == .paused
        case .errors: return s == .error
        }
    }
}

enum SidebarItem: Hashable {
    case library(LibraryFilter)
    case category(String)
}

struct AddDraft: Identifiable {
    let id = UUID()
    var files: [URL] = []
    var magnets: String = ""
    var savePath: String = ""
    var category: String = ""
    var startNow = true
}

struct RemoveRequest: Identifiable {
    let id = UUID()
    let hashes: [String]
    let names: [String]
    var deleteFiles: Bool
}
