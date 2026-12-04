import Foundation

/// Adding imported people to the Associates list: who's new, and whose empty role or area can be
/// filled. The role is their job title; the area comes from the title ("Produce TA" → Fresh) or,
/// failing that, from the team or area they were imported for. Names match without regard to case, dots or a middle initial, so
/// "Avery J Stone" on a screenshot is the Avery Stone already in Associates.
public enum AssociateMatch {
    public struct Existing: Sendable {
        public let id: UUID
        public let name: String
        public let role: String
        public let department: String

        public init(id: UUID, name: String, role: String, department: String = "") {
            self.id = id
            self.name = name
            self.role = role
            self.department = department
        }
    }

    public struct NewAssociate: Equatable, Sendable {
        public let name: String
        public let role: String
        public let department: String

        public init(name: String, role: String, department: String = "") {
            self.name = name
            self.role = role
            self.department = department
        }
    }

    public struct Result: Equatable, Sendable {
        /// People not in Associates yet, to add with their job as the role.
        public var add: [NewAssociate] = []
        /// People already there with no role, and the job to fill in.
        public var fillRole: [UUID: String] = [:]
        /// People already there with no area, and the area to fill in.
        public var fillDepartment: [UUID: String] = [:]
        /// People already there (counted once each).
        public var alreadyThere = 0
    }

    public static func plan(_ entries: [RosterEntry], existing: [Existing], area: String? = nil) -> Result {
        plan(people: entries.map { (name: $0.name, job: $0.jobText) }, existing: existing, area: area)
    }

    /// `area` is used for anyone whose title doesn't say which area they're in.
    public static func plan(people entries: [(name: String, job: String?)], existing: [Existing], area: String? = nil) -> Result {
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
            let job = entry.job?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let department = StoreAreas.area(forTitle: job) ?? area?.trimmingCharacters(in: .whitespaces) ?? ""
            if let match = known[k] {
                result.alreadyThere += 1
                if match.role.trimmingCharacters(in: .whitespaces).isEmpty, !job.isEmpty { result.fillRole[match.id] = job }
                if match.department.trimmingCharacters(in: .whitespaces).isEmpty, !department.isEmpty {
                    result.fillDepartment[match.id] = department
                }
            } else {
                result.add.append(NewAssociate(name: name, role: job, department: department))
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
