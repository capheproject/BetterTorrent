import Foundation

/// `BetterTorrent --smoke-test` exercises the engine and API end to end without the UI.
/// Set BETTERTORRENT_PROFILE to a throwaway folder so the real library is untouched.
@MainActor
enum SmokeTest {
    // Big Buck Bunny (Blender Foundation, CC-BY). Added stopped, so nothing is downloaded.
    static let magnet = "magnet:?xt=urn:btih:dd8255ecdc7ca55fb0bbf81323d87062db1f6d1c&dn=Big+Buck+Bunny"
    static let hash = "dd8255ecdc7ca55fb0bbf81323d87062db1f6d1c"

    static func run() async -> Int32 {
        let engine = EngineManager()
        var failures = 0
        func check(_ ok: Bool, _ what: String) {
            print(ok ? "PASS  \(what)" : "FAIL  \(what)")
            if !ok { failures += 1 }
        }
        do {
            let conn = try await engine.start()
            check(true, "engine started on \(conn.baseURL.absoluteString)")
            let c = QBClient(baseURL: conn.baseURL, username: conn.username, password: conn.password)
            try await c.login()
            check(true, "login with generated password")
            let wrong = QBClient(baseURL: conn.baseURL, username: conn.username, password: "wrong")
            check((try? await wrong.login()) == nil, "wrong password rejected")
            check(!(try await c.version()).isEmpty, "app/version")

            let prefs = try await c.preferences()
            check(prefs["web_ui_address"]?.string == "127.0.0.1", "Web API bound to 127.0.0.1 only")
            check(prefs["save_path"]?.string != nil, "preferences readable (save_path)")
            check(prefs["incomplete_files_ext"]?.bool != nil && prefs["temp_path_enabled"]?.bool != nil,
                  "incomplete-file preferences present")
            try await c.setPreferences(["incomplete_files_ext": .bool(true)])
            check(try await c.preferences()["incomplete_files_ext"]?.bool == true, "incomplete files get .!qB")

            var d = try await c.mainData(rid: 0)
            check(d.full_update == true, "sync/maindata full update")
            if d.torrents?[hash] != nil { try await c.delete([hash], deleteFiles: false) }

            try await c.add(magnets: [magnet], files: [], savePath: nil, category: nil, stopped: true)
            var t: Torrent?
            for _ in 0..<20 {
                d = try await c.mainData(rid: 0)
                if let raw = d.torrents?[hash] { t = Torrent(id: hash, raw: raw); break }
                try await Task.sleep(for: .milliseconds(250))
            }
            check(t != nil, "magnet added (stopped)")
            check(t?.isStopped == true, "torrent is stopped (state: \(t?.state ?? "-"))")

            let rid = d.rid
            func waitState(_ wantStopped: Bool) async throws -> Torrent? {
                var cur: Torrent?
                for _ in 0..<24 {
                    cur = try await c.mainData(rid: 0).torrents?[hash].map { Torrent(id: hash, raw: $0) }
                    if cur?.isStopped == wantStopped { break }
                    try await Task.sleep(for: .milliseconds(250))
                }
                return cur
            }
            try await c.start([hash])
            let inc = try await c.mainData(rid: rid)
            check(inc.full_update != true, "incremental sync after rid \(rid)")
            let started = try await waitState(false)
            check(started?.isStopped == false, "start → \(started?.state ?? "-")")

            try await c.stop([hash])
            let stopped = try await waitState(true)
            check(stopped?.isStopped == true, "stop → \(stopped?.state ?? "-")")

            _ = try await c.trackers(hash: hash)
            check(true, "torrents/trackers")
            _ = try await c.properties(hash: hash)
            check(true, "torrents/properties")

            try await c.setPreferences(["dl_limit": .number(512 * 1024)])
            check(try await c.preferences()["dl_limit"]?.int == 512 * 1024, "setPreferences round-trip")
            try await c.setPreferences(["dl_limit": .number(0)])

            try await c.delete([hash], deleteFiles: false)
            try await Task.sleep(for: .milliseconds(500))
            check(try await c.mainData(rid: 0).torrents?[hash] == nil, "torrent removed")

            try? await c.shutdown()
            await engine.stop()
            check(engine.process == nil, "engine shut down")
        } catch {
            print("FAIL  \(error.localizedDescription)")
            failures += 1
            await engine.stop()
        }
        print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check(s) failed.")
        return failures == 0 ? 0 : 1
    }
}
