import SwiftUI

/// Engine preferences, edited from Settings and saved to the engine in small debounced batches.
extension AppModel {
    /// Without a separate folder for unfinished downloads, unfinished files get qBittorrent's
    /// ".!qB" extension so they can't be mistaken for complete ones. With a separate folder the
    /// location already says it, so the extension is turned off.
    func markIncompleteFilesIfNeeded() {
        guard let separate = prefs["temp_path_enabled"]?.bool, hasPref("incomplete_files_ext") else { return }
        if prefs["incomplete_files_ext"]?.bool != !separate {
            setPref("incomplete_files_ext", .bool(!separate))
        }
    }

    var separateIncompleteFolder: Binding<Bool> {
        Binding(get: { self.prefs["temp_path_enabled"]?.bool ?? false },
                set: { on in
                    self.setPref("temp_path_enabled", .bool(on))
                    self.markIncompleteFilesIfNeeded()
                })
    }

    func loadPrefs() async {
        guard let client else { return }
        if let p = try? await client.preferences() { prefs = p }
    }

    func setPref(_ key: String, _ value: JSONValue) {
        prefs[key] = value
        pendingPrefs[key] = value
        prefsSaveTask?.cancel()
        prefsSaveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, !Task.isCancelled, let client = self.client else { return }
            let batch = self.pendingPrefs
            self.pendingPrefs = [:]
            do { try await client.setPreferences(batch) } catch { self.errorMessage = error.localizedDescription }
        }
    }

    func hasPref(_ key: String) -> Bool { prefs[key] != nil }

    func prefBool(_ key: String) -> Binding<Bool> {
        Binding(get: { self.prefs[key]?.bool ?? false }, set: { self.setPref(key, .bool($0)) })
    }

    /// Integer preference shown in a different unit (e.g. bytes/s shown as KiB/s with scale 1024).
    func prefInt(_ key: String, scale: Int64 = 1) -> Binding<Int> {
        Binding(get: { Int((self.prefs[key]?.int ?? 0) / scale) },
                set: { self.setPref(key, .number(Double(Int64($0) * scale))) })
    }

    func prefDouble(_ key: String) -> Binding<Double> {
        Binding(get: { self.prefs[key]?.double ?? 0 }, set: { self.setPref(key, .number($0)) })
    }

    func prefString(_ key: String) -> Binding<String> {
        Binding(get: { self.prefs[key]?.string ?? "" }, set: { self.setPref(key, .string($0)) })
    }
}
