import Foundation
import SecondBrainCore

/// The recognition log as JSON in the app's settings, so backups include it and Delete all data
/// removes it. Positive shout-outs only: who, a short why, and the day.
enum RecognitionStorage {
    static func decode(_ json: String) -> [ShoutOut] { JSONStorage.decode([ShoutOut].self, from: json) ?? [] }
    static func encode(_ log: [ShoutOut]) -> String { JSONStorage.encode(log) }
}

enum RecognitionStore {
    static func all(defaults: UserDefaults = AppGroup.defaults) -> [ShoutOut] {
        RecognitionStorage.decode(defaults.string(forKey: SettingsKey.recognitionLog) ?? "")
    }

    static func save(_ log: [ShoutOut], defaults: UserDefaults = AppGroup.defaults) {
        if log.isEmpty {
            defaults.removeObject(forKey: SettingsKey.recognitionLog)
        } else {
            defaults.set(RecognitionStorage.encode(log), forKey: SettingsKey.recognitionLog)
        }
    }

    /// Adds shout-outs that have a name; one already logged for the same person, why and day is
    /// skipped. Returns how many were added.
    @discardableResult
    static func add(_ new: [ShoutOut], defaults: UserDefaults = AppGroup.defaults, calendar: Calendar = .current) -> Int {
        let before = all(defaults: defaults)
        let after = Recognition.adding(new, to: before, calendar: calendar)
        if after.count != before.count { save(after, defaults: defaults) }
        return after.count - before.count
    }

    /// Removes one shout-out, only when the person deletes it.
    static func remove(id: UUID, defaults: UserDefaults = AppGroup.defaults) {
        save(all(defaults: defaults).filter { $0.id != id }, defaults: defaults)
    }

    /// Puts back a shout-out that was just deleted (Undo).
    static func restore(_ item: ShoutOut, defaults: UserDefaults = AppGroup.defaults) {
        let log = all(defaults: defaults)
        guard !log.contains(where: { $0.id == item.id }) else { return }
        save(log + [item], defaults: defaults)
    }
}
