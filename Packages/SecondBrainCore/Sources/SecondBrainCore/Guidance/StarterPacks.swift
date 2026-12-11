import Foundation

/// One job's key tasks in a starter pack, like "Stocking 2 TA": Throw truck, Breakdown, Pull.
public struct StarterJob: Hashable, Identifiable, Sendable {
    public let job: String
    /// The Planner team this job usually works on (a `PlannerTeam` id), when the app has one.
    public let team: String?
    public let tasks: [String]
    /// Key tasks someone should be on every day this job works (starred in Key tasks by job).
    public let everyDay: [String]

    public init(job: String, team: String? = nil, tasks: [String], everyDay: [String] = []) {
        self.job = job
        self.team = team
        self.tasks = tasks
        self.everyDay = everyDay
    }

    public var id: String { JobKeyTasks.normalized(job) }

    public func isEveryDay(_ task: String) -> Bool {
        everyDay.contains { StarterPacks.normalizedTask($0) == StarterPacks.normalizedTask(task) }
    }

    /// The same job with only some of its tasks, as picked on the preview.
    public func keeping(_ chosen: [String]) -> StarterJob {
        let keys = Set(chosen.map(StarterPacks.normalizedTask))
        return StarterJob(job: job, team: team, tasks: tasks.filter { keys.contains(StarterPacks.normalizedTask($0)) },
                          everyDay: everyDay)
    }

    /// "Stock 1", from the Planner team this job works on.
    public var teamName: String? {
        team.flatMap { PlannerTeam.builtIn($0)?.name }
    }
}

/// A ready-made start for one area: key tasks for its common jobs, plus the area's routines from
/// Suggested routines. Generic retail practice to start from, not any company's standards.
public struct StarterPack: Hashable, Identifiable, Sendable {
    /// The store area, as in `StoreAreas.all`.
    public let area: String
    public let title: String
    public let summary: String
    public let jobs: [StarterJob]

    public init(area: String, title: String, summary: String, jobs: [StarterJob]) {
        self.area = area
        self.title = title
        self.summary = summary
        self.jobs = jobs
    }

    public var id: String { area }

    /// Routines for someone in this role in this area, the same ones Suggested routines offers, so
    /// the two never disagree and a routine added in one shows as added in the other. A store
    /// manager browsing a pack gets just the area's routines.
    public func routines(for role: StoreRole) -> [RoutineSuggestion] {
        let forRole = role == .storeManager ? StoreRole.associate : role
        return RolePlaybook.suggestions(for: UserRole(role: forRole, areas: [area]))
    }

    public var taskCount: Int { jobs.reduce(0) { $0 + $1.tasks.count } }
}

/// What adding a starter pack's key tasks did.
public struct StarterMerge: Equatable, Sendable {
    public var lists: [JobKeyTasks]
    public var addedTasks: Int
    public var addedJobs: Int

    public init(lists: [JobKeyTasks], addedTasks: Int, addedJobs: Int) {
        self.lists = lists
        self.addedTasks = addedTasks
        self.addedJobs = addedJobs
    }
}

/// Starter packs by area, offered after you pick a role (in the welcome steps and in Settings ›
/// Your role). Nothing is added until you confirm, and nothing you already have is added twice.
public enum StarterPacks {
    public static let disclaimer = "A generic starting point, not your store's standards. Untick anything that doesn't fit; you can change or remove it later."

    public static let all: [StarterPack] = [stocking, overnight, food, fresh, generalMerchandise, fashion, frontEnd, digital]

    /// The pack for an area or one of its departments ("Dairy" is Food, "Seasonal" is GM).
    public static func pack(for area: String) -> StarterPack? {
        let name = StoreAreas.area(for: area) ?? area
        return all.first { $0.area == name }
    }

    /// The packs for your areas, primary area first. Store managers see every pack.
    public static func packs(for role: UserRole?) -> [StarterPack] {
        guard let role else { return [] }
        if role.seesWholeStore { return all }
        var result: [StarterPack] = []
        for area in role.areas {
            if let pack = pack(for: area), !result.contains(where: { $0.area == pack.area }) {
                result.append(pack)
            }
        }
        return result
    }

    /// "Throw  Truck", "throw truck" and "Throw truck " are the same key task. A slash becomes a dash,
    /// the way Key tasks by job stores it (assignments are joined with " / ").
    public static func normalizedTask(_ task: String) -> String {
        task.replacingOccurrences(of: "/", with: "-")
            .lowercased()
            .split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" })
            .joined(separator: " ")
    }

    /// The pack's tasks for a job that your key tasks don't have yet.
    public static func missingTasks(_ job: StarterJob, in lists: [JobKeyTasks]) -> [String] {
        guard let existing = JobKeyTasks.list(for: job.job, in: lists) else { return job.tasks }
        let have = Set(existing.tasks.map(normalizedTask))
        return job.tasks.filter { !have.contains(normalizedTask($0)) }
    }

    /// Adds key tasks to your lists. A job you don't have is added with the tasks; a job you have
    /// (any capitals or spacing) keeps its name and order and gets only the tasks it's missing.
    /// Every-day stars come only with tasks the pack adds, so your own choices aren't changed.
    /// Running it twice adds nothing the second time.
    public static func merging(_ jobs: [StarterJob], into lists: [JobKeyTasks]) -> StarterMerge {
        var result = lists
        var addedTasks = 0
        var addedJobs = 0
        for job in jobs {
            let index = result.firstIndex { JobKeyTasks.normalized($0.job) == JobKeyTasks.normalized(job.job) }
            var list = index.map { result[$0] } ?? JobKeyTasks(job: job.job)
            var have = Set(list.tasks.map(normalizedTask))
            var added = 0
            for task in job.tasks {
                let clean = task.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
                let key = normalizedTask(clean)
                guard !key.isEmpty, have.insert(key).inserted else { continue }
                list.tasks.append(clean)
                if job.isEveryDay(clean) && !list.isEveryDay(clean) { list.everyDay.append(clean) }
                added += 1
            }
            guard added > 0 else { continue }
            addedTasks += added
            if let index {
                result[index] = list
            } else {
                result.append(list)
                addedJobs += 1
            }
        }
        return StarterMerge(lists: result, addedTasks: addedTasks, addedJobs: addedJobs)
    }

    /// Routines you don't have yet: not added from Suggested routines (by id) and not already a
    /// recurring task with the same title (any capitals or spacing).
    public static func missingRoutines(_ routines: [RoutineSuggestion], existingTitles: [String],
                                       addedIDs: Set<String>) -> [RoutineSuggestion] {
        let titles = Set(existingTitles.map(normalizedTask))
        var seen = Set<String>()
        return routines.filter { routine in
            !addedIDs.contains(routine.id) && !titles.contains(normalizedTask(routine.title))
                && seen.insert(routine.id).inserted
        }
    }

    // MARK: The packs

    static let stocking = StarterPack(
        area: "Stocking", title: "Stocking",
        summary: "Day stocking, the afternoon team and unloading: picks, topstock, the truck and the backroom.",
        jobs: [
            StarterJob(job: "Stocking 1 TA", team: "stock1",
                       tasks: ["Work picks", "Topstock", "Bin freight", "Features", "Zone", "Backroom cleanup"],
                       everyDay: ["Work picks", "Zone"]),
            StarterJob(job: "Stocking 2 TA", team: "cap2",
                       tasks: ["Throw truck", "Breakdown", "Pull", "Zone", "Bins", "Bale cardboard"],
                       everyDay: ["Throw truck", "Zone"]),
            StarterJob(job: "Unloader TA",
                       tasks: ["Unload truck", "Sort freight", "Stage pallets", "Bale cardboard", "Dock cleanup"],
                       everyDay: ["Unload truck"]),
            StarterJob(job: "Stocking TL",
                       tasks: ["Plan the truck", "Hand out zones", "Pallets off the floor", "Audit bins", "Train new hires"],
                       everyDay: ["Plan the truck"])
        ])

    static let overnight = StarterPack(
        area: "Overnight", title: "Overnight",
        summary: "The overnight crew: unload, throw freight and leave the floor ready for open.",
        jobs: [
            StarterJob(job: "Overnight Stocking TA", team: "overnight",
                       tasks: ["Throw freight", "Breakdown", "Fill holes", "Zone", "Pallets off by open"],
                       everyDay: ["Throw freight", "Pallets off by open"]),
            StarterJob(job: "Overnight Unloader TA", team: "overnight",
                       tasks: ["Unload truck", "Sort by department", "Bale cardboard", "Dock cleanup"],
                       everyDay: ["Unload truck"]),
            StarterJob(job: "Overnight TL", team: "overnight",
                       tasks: ["Freight plan", "Equipment checks", "Floor ready by open", "Notes for day team"],
                       everyDay: ["Equipment checks", "Notes for day team"])
        ])

    static let food = StarterPack(
        area: "Food", title: "Food & Consumables",
        summary: "Grocery, dairy and frozen, paper and chemical, and health and beauty.",
        jobs: [
            StarterJob(job: "Grocery TA", team: "grocery",
                       tasks: ["Work freight", "Fill holes", "Rotate", "Features", "Zone"],
                       everyDay: ["Fill holes"]),
            StarterJob(job: "Dairy & Frozen TA", team: "dairy-frozen",
                       tasks: ["Cooler freight", "Rotate dates", "Date pull", "Temp check", "Fill holes"],
                       everyDay: ["Date pull", "Temp check"]),
            StarterJob(job: "Paper & Chemical TA", team: "paper-chemical",
                       tasks: ["Work freight", "Topstock", "Fill holes", "Spill check", "Zone"]),
            StarterJob(job: "HBA TA", team: "health-beauty",
                       tasks: ["Work freight", "Fill holes", "Secure items", "Features", "Zone"]),
            StarterJob(job: "Food TL",
                       tasks: ["Outs walk", "Date code audit", "Feature sets", "Vendor check-ins"],
                       everyDay: ["Outs walk"])
        ])

    static let fresh = StarterPack(
        area: "Fresh", title: "Fresh",
        summary: "Produce, meat and seafood, deli and bakery: rotation, dates and temperature logs.",
        jobs: [
            StarterJob(job: "Produce TA", team: "produce",
                       tasks: ["Cull and rotate", "Fill tables", "Wet rack", "Date checks", "Clean cases"],
                       everyDay: ["Cull and rotate", "Date checks"]),
            StarterJob(job: "Meat & Seafood TA", team: "meat",
                       tasks: ["Fill cases", "Rotate", "Date pull", "Temp log", "Clean cases"],
                       everyDay: ["Date pull", "Temp log"]),
            StarterJob(job: "Deli TA", team: "deli",
                       tasks: ["Production list", "Hot case", "Temp log", "Slicer cleaning", "Date pull"],
                       everyDay: ["Temp log"]),
            StarterJob(job: "Bakery TA", team: "bakery",
                       tasks: ["Bake list", "Fill tables", "Packaging", "Date pull", "Clean equipment"],
                       everyDay: ["Bake list"]),
            StarterJob(job: "Fresh TL",
                       tasks: ["Temp log check", "Markdowns", "Production plan", "Order review"],
                       everyDay: ["Temp log check"])
        ])

    static let generalMerchandise = StarterPack(
        area: StoreAreas.generalMerchandise, title: "General Merchandise",
        summary: "Seasonal, electronics and the rest of GM: freight, sets, mods and secured items.",
        jobs: [
            StarterJob(job: "GM TA",
                       tasks: ["Work freight", "Fill holes", "Zone", "Mods", "Go-backs"],
                       everyDay: ["Zone"]),
            StarterJob(job: "Seasonal TA", team: "seasonal",
                       tasks: ["Work freight", "Seasonal set", "Features", "Clearance", "Zone"],
                       everyDay: ["Zone"]),
            StarterJob(job: "Electronics TA", team: "electronics",
                       tasks: ["Work freight", "Locked case check", "Price changes", "Zone", "Go-backs"],
                       everyDay: ["Locked case check"]),
            StarterJob(job: "GM TL",
                       tasks: ["Mods and price changes", "Outs walk", "Feature sets", "Secured counts"],
                       everyDay: ["Outs walk"])
        ])

    static let fashion = StarterPack(
        area: "Fashion", title: "Fashion",
        summary: "Apparel and shoes: fitting rooms, recovery, sizing and clearance.",
        jobs: [
            StarterJob(job: "Apparel TA", team: "apparel",
                       tasks: ["Fitting room returns", "Zone", "Size and fold", "Work freight", "Clearance"],
                       everyDay: ["Fitting room returns"]),
            StarterJob(job: "Shoes TA", team: "shoes",
                       tasks: ["Size out", "Pair up returns", "Work freight", "Zone"],
                       everyDay: ["Zone"]),
            StarterJob(job: "Fashion TL",
                       tasks: ["Fitting room check", "Markdowns", "Mods and sets", "Recovery plan"],
                       everyDay: ["Fitting room check"])
        ])

    static let frontEnd = StarterPack(
        area: "Front End", title: "Front End",
        summary: "Registers, self-checkout and the service desk: coverage, clean lanes and go-backs.",
        jobs: [
            StarterJob(job: "Cashier", team: "cashiers",
                       tasks: ["Register", "Clean lane", "Bags and supplies", "Go-backs"],
                       everyDay: ["Register"]),
            StarterJob(job: "Self-Checkout Host", team: "self-checkout",
                       tasks: ["Help customers", "Clean stations", "Bags and supplies", "Go-backs"],
                       everyDay: ["Help customers"]),
            StarterJob(job: "Customer Service TA", team: "customer-service",
                       tasks: ["Returns", "Go-backs", "Answer phones", "Restock the desk"],
                       everyDay: ["Returns"]),
            StarterJob(job: "Front End TL",
                       tasks: ["Lane coverage", "Breaks and lunches", "Go-backs cleared", "Supplies check"],
                       everyDay: ["Lane coverage", "Breaks and lunches"])
        ])

    static let digital = StarterPack(
        area: "Digital (OPD)", title: "Digital & Pickup",
        summary: "Picking and dispensing online orders: pick walks, staging and pickup.",
        jobs: [
            StarterJob(job: "Personal Shopper TA", team: "pickers",
                       tasks: ["Pick walks", "Stage orders", "Clean totes", "Return carts"],
                       everyDay: ["Pick walks", "Stage orders"]),
            StarterJob(job: "Dispense TA", team: "dispense",
                       tasks: ["Dispense orders", "Customer check-ins", "Staging audit", "Put back unclaimed"],
                       everyDay: ["Dispense orders"]),
            StarterJob(job: "Digital TL",
                       tasks: ["Pick progress check", "Staging audit", "Equipment check", "Wait time check"],
                       everyDay: ["Pick progress check"])
        ])
}
