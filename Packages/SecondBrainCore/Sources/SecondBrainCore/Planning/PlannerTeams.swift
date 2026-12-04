import Foundation

/// When a team usually works. Used to read times without AM/PM on a schedule screenshot and to
/// start a new person's shift at a sensible time.
public enum TeamHours: String, Codable, CaseIterable, Identifiable, Sendable {
    case day, evening, overnight, varies

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .day: return "Days"
        case .evening: return "Afternoons and evenings"
        case .overnight: return "Overnight"
        case .varies: return "It varies"
        }
    }

    /// Where a new person's shift starts.
    public var defaultStart: Int {
        switch self {
        case .day: return 7 * 60
        case .evening: return 14 * 60
        case .overnight: return 22 * 60
        case .varies: return 9 * 60
        }
    }
}

/// A team in the Planner: Stock 1 and CAP 2 for a stocking coach, Seasonal, Electronics, Toys and
/// the rest for a GM coach, and so on. They start from the role you pick and you can add, rename,
/// reorder or remove them.
public struct PlannerTeam: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    /// A second line under the name, like "Stocking Day 1".
    public var note: String
    public var hours: TeamHours
    /// The store area it belongs to, like "Stocking" or "General Merchandise (GM)".
    public var area: String

    public init(id: String, name: String, note: String = "", hours: TeamHours = .day, area: String = "") {
        self.id = id
        self.name = name
        self.note = note
        self.hours = hours
        self.area = area
    }

    public var team: PlanTeam { PlanTeam(rawValue: id) }

    /// The teams that come with an area.
    public static func catalog(for area: String) -> [PlannerTeam] {
        func team(_ id: String, _ name: String, _ note: String = "", _ hours: TeamHours = .day) -> PlannerTeam {
            PlannerTeam(id: id, name: name, note: note, hours: hours, area: area)
        }
        switch area {
        case "Stocking":
            return [team("stock1", "Stock 1", "Stocking Day 1"), team("cap2", "CAP 2", "Also called Stock 2", .evening)]
        case "Overnight":
            return [team("overnight", "Overnight", "Also called Stock 3", .overnight)]
        case "Fresh":
            return [team("produce", "Produce"), team("meat", "Meat & Seafood"), team("deli", "Deli"), team("bakery", "Bakery")]
        case "Food":
            return [team("grocery", "Grocery"), team("dairy-frozen", "Dairy & Frozen"), team("paper-chemical", "Paper & Chemical"),
                    team("pets", "Pets"), team("health-beauty", "Health & Beauty")]
        case StoreAreas.generalMerchandise:
            return [team("seasonal", "Seasonal"), team("electronics", "Electronics"), team("toys", "Toys"), team("home", "Home"),
                    team("hardware", "Hardware"), team("sporting-goods", "Sporting Goods"), team("lawn-garden", "Lawn & Garden"),
                    team("crafts", "Crafts & Stationery")]
        case "Fashion":
            return [team("apparel", "Apparel"), team("shoes", "Shoes"), team("jewelry", "Jewelry")]
        case "Front End":
            return [team("cashiers", "Cashiers", "", .varies), team("self-checkout", "Self-checkout", "", .varies),
                    team("customer-service", "Customer Service", "", .varies)]
        case "Digital (OPD)":
            return [team("pickers", "Pickers", "", .varies), team("dispense", "Dispense", "", .varies)]
        case "Asset Protection":
            return [team("ap", "Asset Protection", "", .varies)]
        case "Auto Care Center (ACC)":
            return [team("auto-care", "Auto Care")]
        default:
            return []
        }
    }

    /// The teams for a role: each of the person's areas in order, or one team per area for a store
    /// manager. Stock 1 and CAP 2 when no role or area is chosen yet.
    public static func defaults(for role: UserRole?) -> [PlannerTeam] {
        let stocking = catalog(for: "Stocking")
        guard let role else { return stocking }
        if role.seesWholeStore {
            return stocking + StoreAreas.all.filter { $0 != "Stocking" }.map { area in
                PlannerTeam(id: "area-" + slug(area), name: StoreAreas.shortName(area),
                            hours: area == "Overnight" ? .overnight : .day, area: area)
            }
        }
        var result: [PlannerTeam] = []
        for area in role.areas {
            for team in catalog(for: area) where !result.contains(where: { $0.id == team.id }) {
                result.append(team)
            }
        }
        return result.isEmpty ? stocking : result
    }

    /// A built-in team by id, from any area.
    public static func builtIn(_ id: String) -> PlannerTeam? {
        for area in StoreAreas.all {
            if let team = catalog(for: area).first(where: { $0.id == id }) { return team }
        }
        if id.hasPrefix("area-"), let area = StoreAreas.all.first(where: { "area-" + slug($0) == id }) {
            return PlannerTeam(id: id, name: StoreAreas.shortName(area), hours: area == "Overnight" ? .overnight : .day, area: area)
        }
        return nil
    }

    /// A new id for a team you add yourself.
    public static func newID() -> String { "t-" + UUID().uuidString.prefix(8).lowercased() }

    /// "Lawn & Garden" → "lawn-garden".
    static func slug(_ text: String) -> String {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: "-")
    }
}
