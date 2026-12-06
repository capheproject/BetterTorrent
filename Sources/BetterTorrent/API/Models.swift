import Foundation

enum TorrentStatus: String, Sendable {
    case downloading, metadata, seeding, finished, paused, queued, checking, moving, error

    var label: String {
        switch self {
        case .downloading: "Downloading"
        case .metadata: "Fetching info"
        case .seeding: "Seeding"
        case .finished: "Finished"
        case .paused: "Paused"
        case .queued: "Queued"
        case .checking: "Checking"
        case .moving: "Moving"
        case .error: "Error"
        }
    }

    var symbol: String {
        switch self {
        case .downloading: "arrow.down"
        case .metadata: "antenna.radiowaves.left.and.right"
        case .seeding: "arrow.up"
        case .finished: "checkmark"
        case .paused: "pause.fill"
        case .queued: "clock"
        case .checking: "arrow.triangle.2.circlepath"
        case .moving: "folder"
        case .error: "exclamationmark.triangle.fill"
        }
    }
}

struct Torrent: Identifiable, Hashable, Sendable {
    let id: String  // info hash
    var name = ""
    var state = ""
    var category = ""
    var tags = ""
    var savePath = ""
    var contentPath = ""
    var magnetURI = ""
    var progress = 0.0
    var ratio = 0.0
    var size: Int64 = 0
    var completed: Int64 = 0
    var uploaded: Int64 = 0
    var dlspeed: Int64 = 0
    var upspeed: Int64 = 0
    var eta: Int64 = 0
    var numSeeds = 0
    var numLeechs = 0
    var numComplete = 0
    var numIncomplete = 0
    var addedOn = Date.distantPast
    var completionOn: Date?

    init(id: String, raw r: [String: JSONValue]) {
        self.id = id
        name = r["name"]?.string ?? id
        state = r["state"]?.string ?? ""
        category = r["category"]?.string ?? ""
        tags = r["tags"]?.string ?? ""
        savePath = r["save_path"]?.string ?? ""
        contentPath = r["content_path"]?.string ?? ""
        magnetURI = r["magnet_uri"]?.string ?? ""
        progress = r["progress"]?.double ?? 0
        ratio = r["ratio"]?.double ?? 0
        size = r["size"]?.int ?? 0
        completed = r["completed"]?.int ?? 0
        uploaded = r["uploaded"]?.int ?? 0
        dlspeed = r["dlspeed"]?.int ?? 0
        upspeed = r["upspeed"]?.int ?? 0
        eta = r["eta"]?.int ?? 0
        numSeeds = Int(r["num_seeds"]?.int ?? 0)
        numLeechs = Int(r["num_leechs"]?.int ?? 0)
        numComplete = Int(r["num_complete"]?.int ?? 0)
        numIncomplete = Int(r["num_incomplete"]?.int ?? 0)
        if let a = r["added_on"]?.double, a > 0 { addedOn = Date(timeIntervalSince1970: a) }
        if let c = r["completion_on"]?.double, c > 0 { completionOn = Date(timeIntervalSince1970: c) }
    }

    /// A magnet link without a name shows its hash until the metadata arrives; show something readable instead.
    var displayName: String {
        name.isEmpty || name.lowercased() == id.lowercased() ? "Magnet link \(id.prefix(8))…" : name
    }

    /// qBittorrent 5 uses stopped*, 4.x used paused*.
    var isStopped: Bool { state.hasPrefix("stopped") || state.hasPrefix("paused") }
    var isComplete: Bool { progress >= 1 }

    var status: TorrentStatus {
        switch state {
        case "error", "missingFiles", "unknown": .error
        case "stoppedUP", "pausedUP": .finished
        case "stoppedDL", "pausedDL": .paused
        case "uploading", "stalledUP", "forcedUP": .seeding
        case "queuedUP", "queuedDL": .queued
        case "checkingUP", "checkingDL", "checkingResumeData", "allocating": .checking
        case "moving": .moving
        case "metaDL", "forcedMetaDL": .metadata
        default: .downloading
        }
    }
}

struct MainData: Decodable, Sendable {
    let rid: Int
    let full_update: Bool?
    let torrents: [String: [String: JSONValue]]?
    let torrents_removed: [String]?
    let categories: [String: JSONValue]?
    let categories_removed: [String]?
    let server_state: [String: JSONValue]?
}

struct TorrentFile: Identifiable, Sendable {
    let id: Int  // file index
    let name: String
    let size: Int64
    let progress: Double
    let priority: Int
}

struct Peer: Identifiable, Sendable {
    let id: String  // ip:port
    let client: String
    let progress: Double
    let dlSpeed: Int64
    let upSpeed: Int64
    let country: String
}

struct Tracker: Identifiable, Sendable {
    var id: String { url }
    let url: String
    let status: Int
    let message: String
    let seeds: Int
    let peers: Int

    var statusText: String {
        switch status {
        case 0: "Disabled"
        case 1: "Not contacted yet"
        case 2: "Working"
        case 3: "Updating…"
        case 4: "Not working"
        default: "Unknown"
        }
    }
}
