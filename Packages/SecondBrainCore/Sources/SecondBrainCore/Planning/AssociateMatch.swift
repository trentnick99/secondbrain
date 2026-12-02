import Foundation

/// Adding people from a Planner import to the Associates list: who's new, and whose empty role can
/// be filled with their job. Names match without regard to case, dots or a middle initial, so
/// "Avery J Stone" on a screenshot is the Avery Stone already in Associates.
public enum AssociateMatch {
    public struct Existing: Sendable {
        public let id: UUID
        public let name: String
        public let role: String

        public init(id: UUID, name: String, role: String) {
            self.id = id
            self.name = name
            self.role = role
        }
    }

    public struct NewAssociate: Equatable, Sendable {
        public let name: String
        public let role: String
    }

    public struct Result: Equatable, Sendable {
        /// People not in Associates yet, to add with their job as the role.
        public var add: [NewAssociate] = []
        /// People already there with no role, and the job to fill in.
        public var fillRole: [UUID: String] = [:]
        /// People already there (counted once each).
        public var alreadyThere = 0
    }

    public static func plan(_ entries: [RosterEntry], existing: [Existing]) -> Result {
        var result = Result()
        var known: [String: Existing] = [:]
        for person in existing {
            let k = key(person.name)
            if !k.isEmpty, known[k] == nil { known[k] = person }
        }
        var handled = Set<String>()
        for entry in entries {
            let name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let k = key(name)
            guard !k.isEmpty, handled.insert(k).inserted else { continue }
            let job = entry.jobText ?? ""
            if let match = known[k] {
                result.alreadyThere += 1
                if match.role.trimmingCharacters(in: .whitespaces).isEmpty, !job.isEmpty { result.fillRole[match.id] = job }
            } else {
                result.add.append(NewAssociate(name: name, role: job))
            }
        }
        return result
    }

    /// "Avery J. Stone" → "avery stone". A lone initial is kept when it's all there is besides one name.
    public static func key(_ name: String) -> String {
        let words = name.lowercased().split(whereSeparator: { $0 == " " || $0 == "." || $0 == "," }).map(String.init)
        let full = words.filter { $0.count > 1 }
        return (full.count >= 2 ? full : words).joined(separator: " ")
    }
}
