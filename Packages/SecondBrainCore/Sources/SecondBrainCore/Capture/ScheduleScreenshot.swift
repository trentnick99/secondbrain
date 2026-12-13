import Foundation

/// One person's shift read from a schedule screenshot, waiting for the coach to check it.
/// Someone read from a roster or schedule screenshot, for Associates.
public struct ImportedPerson: Equatable, Sendable {
    public var name: String
    public var job: String?

    public init(name: String, job: String? = nil) {
        self.name = name
        self.job = job
    }
}

public struct ImportedShift: Equatable, Sendable {
    public var name: String
    public var start: Int
    public var end: Int
    public var lunchStart: Int?
    public var lunchEnd: Int?
    /// The job title shown with them, like "Stocking 1 TA", if one was read.
    public var job: String?
    /// Something to check before adding, such as a guessed AM/PM or a missing name.
    public var note: String?

    public init(name: String, start: Int, end: Int, lunchStart: Int? = nil, lunchEnd: Int? = nil, job: String? = nil, note: String? = nil) {
        self.name = name
        self.start = start
        self.end = end
        self.lunchStart = lunchStart
        self.lunchEnd = lunchEnd
        self.job = job
        self.note = note
    }

    public var entry: RosterEntry {
        RosterEntry(name: name, start: start, end: end, lunchStart: lunchStart, lunchEnd: lunchEnd, job: job ?? "")
    }
}

/// Reads names and shift times from the text of a daily schedule screenshot, where each person's
/// name comes first and their shift time after it: on the line below, beside it, or in a column
/// between the name and a job title ("Avery J Stone" / "7:00am - 3:00pm" / "Stocking 1 TA").
/// Status dots, avatar initials, job titles and buttons are skipped, and a meal line under the shift
/// becomes their lunch. Nothing is guessed silently: a guessed AM/PM or a missing name is marked.
public enum ScheduleScreenshot {
    /// `jobs` are the jobs you've made key tasks for; a line matching one is read as that job.
    /// `hours` says when the team works, for times without AM/PM; it comes from the team when not given.
    public static func parse(lines: [String], team: PlanTeam? = nil, jobs: [String] = [], hours: TeamHours? = nil) -> [ImportedShift] {
        let hours = hours ?? team.flatMap { PlannerTeam.builtIn($0.rawValue)?.hours }
        var shifts: [ImportedShift] = []
        var candidates: [String] = []   // name-like lines since the last shift
        var pendingJob: String?          // a job title read after a name, before its time
        var seen = Set<String>()
        var skippedLast = false          // the last shift was a repeat and wasn't added

        for raw in lines {
            let line = stripMarks(raw)
            guard !line.isEmpty else { continue }
            let lower = line.lowercased()

            if let job = jobTitle(line, jobs: jobs) {
                // A job title goes with the name just above it: the coming shift when a name was read
                // since the last time, otherwise the shift just read.
                if !candidates.isEmpty {
                    if pendingJob == nil { pendingJob = job }
                } else if !skippedLast, let last = shifts.indices.last, shifts[last].job == nil {
                    shifts[last].job = job
                }
                continue
            }

            if let range = timeRange(in: line, hours: hours) {
                if mealWords.contains(where: { lower.contains($0) }) {
                    // A meal line belongs to the shift just above it.
                    if let last = shifts.indices.last, shifts[last].lunchStart == nil {
                        var start = range.start, end = range.end
                        if start < shifts[last].start - 240 { start += 1440; end += 1440 }
                        shifts[last].lunchStart = start
                        shifts[last].lunchEnd = end
                    }
                    continue
                }
                let marks = CharacterSet(charactersIn: " :-–—|·>›")
                let before = String(line[..<range.matchStart]).trimmingCharacters(in: marks)
                let after = String(line[range.matchEnd...]).trimmingCharacters(in: marks)
                // The time can be read on one line with the job title beside it ("Stocking 1 TA 7:00am - 4:00pm").
                let jobBeside = jobTitle(before, jobs: jobs) ?? (after.isEmpty ? nil : jobTitle(after, jobs: jobs))
                let name = nameLine(before).map(cleanName) ?? pick(candidates).map(cleanName)
                candidates = []
                var shift = ImportedShift(name: name ?? "", start: range.start, end: range.end, job: jobBeside ?? pendingJob)
                pendingJob = nil
                skippedLast = false
                var notes: [String] = []
                if name == nil { notes.append("Name not found — type it in") }
                if range.guessed { notes.append("AM/PM guessed — check the times") }
                if let key = name?.lowercased(), !key.isEmpty {
                    if seen.contains(key) { skippedLast = true; continue }   // the same person listed twice
                    seen.insert(key)
                }
                shift.note = notes.isEmpty ? nil : notes.joined(separator: ". ")
                shifts.append(shift)
            } else if let name = nameLine(line), !isInitials(name) {
                // A job title read before this name belonged to someone above with no shift time
                // (absent or not scheduled).
                pendingJob = nil
                candidates.append(name)
            }
        }
        return shifts
    }

    // MARK: The day on the screenshot

    /// The day a schedule screenshot is for, from its date heading: "Wednesday, Dec 2", "Wed, Dec 2",
    /// "December 2, 2026" or "Wednesday 12/2". Short dates in a row of day buttons ("Fri 12/4",
    /// "Sat 12/5") aren't used. Nil when there's no date, more than one, or the weekday doesn't
    /// match: you pick the day then. Without a year, it has to be within about four months of `now`.
    public static func scheduleDate(in lines: [String], now: Date, calendar: Calendar) -> Date? {
        let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        let weekdayPattern = "(sun|mon|tue|tues|wed|thu|thur|thurs|fri|sat)(?:day|sday|nesday|rsday|urday)?"
        let monthPattern = "(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*"

        struct Found: Hashable { let month: Int, day: Int, year: Int?, weekday: Int? }
        var strong = Set<Found>(), plain = Set<Found>()

        func weekdayIndex(_ text: String) -> Int? {
            let prefix = String(text.lowercased().prefix(3))
            return weekdays.firstIndex { $0.hasPrefix(prefix) }.map { $0 + 1 }
        }
        func monthIndex(_ text: String) -> Int? {
            let prefix = String(text.lowercased().prefix(3))
            return months.firstIndex(of: prefix).map { $0 + 1 }
        }
        func groups(_ line: String, _ pattern: String) -> [String?]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { return nil }
            return (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: line).map { String(line[$0]) } }
        }

        for raw in lines {
            let line = stripMarks(raw).trimmingCharacters(in: .whitespaces)
            guard line.count <= 40 else { continue }
            // Weekday, month name and day: "Wednesday, Dec 2", "Wed, December 2, 2026".
            if let g = groups(line, "^" + weekdayPattern + "\\.?,?\\s+" + monthPattern + "\\.?\\s+(\\d{1,2})(?:,?\\s+(\\d{4}))?$"),
               let wd = g[0].flatMap(weekdayIndex), let m = g[1].flatMap(monthIndex), let d = g[2].flatMap({ Int($0) }) {
                strong.insert(Found(month: m, day: d, year: g[3].flatMap { Int($0) }, weekday: wd))
                continue
            }
            // A full weekday name and a numeric date: "Wednesday 12/2". (Short ones are day buttons.)
            if let g = groups(line, "^(sunday|monday|tuesday|wednesday|thursday|friday|saturday),?\\s+(\\d{1,2})/(\\d{1,2})(?:/(\\d{2,4}))?$"),
               let wd = g[0].flatMap(weekdayIndex), let m = g[1].flatMap({ Int($0) }), let d = g[2].flatMap({ Int($0) }) {
                let year = g[3].flatMap { Int($0) }.map { $0 < 100 ? 2000 + $0 : $0 }
                strong.insert(Found(month: m, day: d, year: year, weekday: wd))
                continue
            }
            // Month name and day alone: "December 2" or "Dec 2, 2026".
            if let g = groups(line, "^" + monthPattern + "\\.?\\s+(\\d{1,2})(?:,?\\s+(\\d{4}))?$"),
               let m = g[0].flatMap(monthIndex), let d = g[1].flatMap({ Int($0) }) {
                plain.insert(Found(month: m, day: d, year: g[2].flatMap { Int($0) }, weekday: nil))
            }
        }

        let tier = strong.isEmpty ? plain : strong
        guard tier.count == 1, let found = tier.first, (1...12).contains(found.month), (1...31).contains(found.day) else { return nil }
        let thisYear = calendar.component(.year, from: now)
        let years = found.year.map { [$0] } ?? [thisYear, thisYear - 1, thisYear + 1]
        let candidates = years.compactMap { year -> Date? in
            guard let date = calendar.date(from: DateComponents(year: year, month: found.month, day: found.day)),
                  calendar.component(.day, from: date) == found.day else { return nil }
            if let weekday = found.weekday, calendar.component(.weekday, from: date) != weekday { return nil }
            if found.year == nil, abs(date.timeIntervalSince(now)) > 120 * 86_400 { return nil }
            return date
        }
        return candidates.min { abs($0.timeIntervalSince(now)) < abs($1.timeIntervalSince(now)) }
    }

    /// Several screenshots, in the order picked, filed by day. One with a date heading goes to that
    /// day; one without (say, scrolled down the same list) goes with the screenshot before it, or to
    /// `fallback` (the day being planned) if it's first. Someone on two screenshots of a day is kept once.
    public static func days(from screenshots: [(date: Date?, shifts: [ImportedShift])], fallback: Date,
                            calendar: Calendar) -> [ScreenshotDay] {
        var result: [ScreenshotDay] = []
        var previous: Date?
        for shot in screenshots {
            let found = shot.date.map { calendar.startOfDay(for: $0) }
            let target = found ?? previous ?? calendar.startOfDay(for: fallback)
            previous = target
            if let index = result.firstIndex(where: { calendar.isDate($0.day, inSameDayAs: target) }) {
                result[index].add(shot.shifts)
                if found != nil { result[index].dateRead = true }
            } else {
                var day = ScreenshotDay(day: target, dateRead: found != nil)
                day.add(shot.shifts)
                result.append(day)
            }
        }
        return result.sorted { $0.day < $1.day }
    }

    // MARK: People without shifts

    /// Everyone listed on a roster or schedule screenshot, with their job title, whether or not they
    /// have a shift time: for adding people from any area to Associates. Same reading as `parse`:
    /// status dots, initials, buttons and headers are skipped, and a job title goes with the name above it.
    public static func people(lines: [String], jobs: [String] = []) -> [ImportedPerson] {
        var people: [ImportedPerson] = []
        var seen = Set<String>()
        var current: Int?   // the person a job title goes with; nil after a repeat

        func add(_ raw: String) {
            let name = cleanName(raw)
            let key = name.lowercased().filter { $0.isLetter || $0 == " " }
            guard !key.isEmpty else { return }
            if seen.insert(key).inserted {
                people.append(ImportedPerson(name: name))
                current = people.count - 1
            } else {
                current = nil
            }
        }
        func attach(_ job: String) {
            guard let index = current, people[index].job == nil else { return }
            people[index].job = job
        }

        for raw in lines {
            let line = stripMarks(raw)
            guard !line.isEmpty else { continue }
            if let job = jobTitle(line, jobs: jobs) {
                attach(job)
                continue
            }
            if let range = timeRange(in: line, hours: nil) {
                let marks = CharacterSet(charactersIn: " :-–—|·>›")
                let before = String(line[..<range.matchStart]).trimmingCharacters(in: marks)
                let after = String(line[range.matchEnd...]).trimmingCharacters(in: marks)
                if let job = jobTitle(before, jobs: jobs) {
                    attach(job)
                } else if let name = nameLine(before), !isInitials(name) {
                    add(name)
                }
                if !after.isEmpty, let job = jobTitle(after, jobs: jobs) { attach(job) }
                continue
            }
            if let name = nameLine(line), !isInitials(name) { add(name) }
        }
        return people
    }

    // MARK: Job titles

    /// A job title on its own line: one of your jobs, or a title ending in TA or TL like
    /// "STOCKING 1 TA". A code in brackets after it is dropped.
    static func jobTitle(_ line: String, jobs: [String]) -> String? {
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if let open = text.firstIndex(of: "("), text.hasSuffix(")") {
            text = text[..<open].trimmingCharacters(in: .whitespaces)
        }
        guard !text.isEmpty, text.count <= 40 else { return nil }
        let key = JobKeyTasks.normalized(text)
        if let saved = jobs.first(where: { JobKeyTasks.normalized($0) == key }) {
            return saved.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let title = (StoreAreas.associateTitles + ["Team Lead", "Coach", "Store Manager"])
            .first(where: { $0.lowercased() == key }) {
            return title
        }
        guard text.range(of: #"^[A-Za-z][A-Za-z0-9&/ -]{1,34}\s(TA|TL|Coach|Lead|Associate|Supervisor|Manager)$"#,
                         options: [.regularExpression, .caseInsensitive]) != nil,
              text.split(separator: " ").count <= 5 else { return nil }
        return tidyJob(text)
    }

    /// "STOCKING 1 TA" → "Stocking 1 TA". Mixed case is left alone.
    static func tidyJob(_ text: String) -> String {
        let letters = text.filter(\.isLetter)
        guard letters == letters.uppercased() || letters == letters.lowercased() else { return text }
        let words = text.split(separator: " ").map(String.init)
        return words.enumerated().map { index, word in
            if index == words.count - 1, ["ta", "tl"].contains(word.lowercased()) { return word.uppercased() }
            if word.count <= 3, word.lowercased() == "gm" || word.lowercased() == "hba" || word.lowercased() == "cap" { return word.uppercased() }
            return word.prefix(1).uppercased() + word.dropFirst().lowercased()
        }.joined(separator: " ")
    }

    // MARK: Times

    struct FoundRange {
        let start: Int
        let end: Int
        let guessed: Bool
        let matchStart: String.Index
        let matchEnd: String.Index
    }

    private static let token = #"(\d{1,2})(?:[:.](\d{2}))?\s*([ap])?\.?\s*(?:m\b\.?)?"#
    private static let rangePattern = token + #"\s*(?:-|–|—|to|until)\s*"# + token

    static func timeRange(in line: String, hours: TeamHours?) -> FoundRange? {
        guard let regex = try? NSRegularExpression(pattern: rangePattern, options: [.caseInsensitive]) else { return nil }
        let ns = line as NSString
        for match in regex.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
            func group(_ i: Int) -> String? {
                let r = match.range(at: i)
                return r.location == NSNotFound ? nil : ns.substring(with: r)
            }
            guard let h1 = group(1).flatMap(Int.init), let h2 = group(4).flatMap(Int.init) else { continue }
            let m1 = group(2).flatMap(Int.init) ?? 0, m2 = group(5).flatMap(Int.init) ?? 0
            guard h1 <= 24, h2 <= 24, m1 < 60, m2 < 60 else { continue }
            let mer1 = group(3)?.lowercased(), mer2 = group(6)?.lowercased()
            // "8.0 hrs" and dates like "12-2" aren't shifts: a range needs a minute part, AM/PM, or 24-hour clock.
            let hasMinutes = group(2) != nil || group(5) != nil
            guard hasMinutes || mer1 != nil || mer2 != nil || h1 > 12 || h2 > 12 else { continue }

            var guessed = false
            var start: Int, end: Int
            if h1 > 12 || h2 > 12 || (h1 == 0 && mer1 == nil) {
                start = h1 * 60 + m1
                end = h2 * 60 + m2
            } else {
                let resolved = resolve(h1, mer1, h2, mer2, hours: hours)
                start = resolved.startHour24 * 60 + m1
                end = resolved.endHour24 * 60 + m2
                guessed = resolved.guessed
            }
            if end <= start { end += 1440 }
            guard let found = Range(match.range, in: line) else { continue }
            return FoundRange(start: start, end: end, guessed: guessed, matchStart: found.lowerBound, matchEnd: found.upperBound)
        }
        return nil
    }

    private static func hour24(_ hour: Int, _ meridiem: String) -> Int {
        let h = hour % 12
        return meridiem == "p" ? h + 12 : h
    }

    private static func resolve(_ h1: Int, _ m1: String?, _ h2: Int, _ m2: String?, hours: TeamHours?)
        -> (startHour24: Int, endHour24: Int, guessed: Bool) {
        switch (m1, m2) {
        case let (a?, b?):
            return (hour24(h1, a), hour24(h2, b), false)
        case let (nil, b?):
            // "2-11pm" is 2 PM; "10-7am" is 10 PM, overnight.
            let end = hour24(h2, b)
            let same = hour24(h1, b)
            return (same < end ? same : hour24(h1, b == "a" ? "p" : "a"), end, false)
        case let (a?, nil):
            let start = hour24(h1, a)
            let same = hour24(h2, a)
            return (start, same > start ? same : hour24(h2, a == "a" ? "p" : "a"), false)
        case (nil, nil):
            // No AM/PM anywhere: lean on when the team works. Stock 1 (Stocking Day 1) works days;
            // CAP 2 works afternoons; overnight teams start in the evening and end in the morning.
            let endAM = h2 % 12, endPM = h2 % 12 + 12
            switch hours {
            case .overnight?:
                // 5–11 start in the evening, 12 is midnight, 1–4 are after midnight.
                let start = (5...11).contains(h1) ? h1 + 12 : (h1 == 12 ? 24 : h1 + 24)
                let end = [endAM, endPM, endAM + 24, endPM + 24, endAM + 48].first { $0 > start } ?? endAM + 24
                return (start, end, true)
            case .evening?:
                // Afternoons: 10 and 11 are morning starts, 12 is noon, 1–9 are afternoon.
                let start = (10...11).contains(h1) ? h1 : (h1 == 12 ? 12 : h1 + 12)
                return (start, endPM > start ? endPM : endAM, true)
            case .day?:
                // Stocking Day 1: 4–11 start in the morning, 12 is noon, 1–3 are afternoon.
                let start = (4...11).contains(h1) ? h1 : (h1 == 12 ? 12 : h1 + 12)
                return (start, endAM > start ? endAM : (endPM > start ? endPM : endAM), true)
            case .varies?, nil:
                // Daytime: 7–11 morning, 12 noon, 1–6 afternoon.
                let start = (7...11).contains(h1) ? h1 : (h1 == 12 ? 12 : h1 + 12)
                return (start, endAM > start ? endAM : (endPM > start ? endPM : endAM), true)
            }
        }
    }

    // MARK: Names

    private static let mealWords = ["meal", "lunch", "break"]

    private static let notNames: Set<String> = [
        "schedule", "schedules", "stocking", "stock", "cap", "team", "shift", "shifts", "hours", "hrs", "hr", "total",
        "today", "tomorrow", "yesterday", "off", "meal", "lunch", "break", "job", "dept", "department", "store",
        "coach", "week", "day", "daily", "am", "pm", "open", "available", "unavailable", "pto", "vacation", "sick",
        "leave", "call", "on", "scheduled", "time", "start", "end", "in", "out", "punch", "my", "view", "all",
        "mon", "tue", "tues", "wed", "thu", "thur", "thurs", "fri", "sat", "sun",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
        "january", "february", "march", "april", "june", "july", "august", "september", "october", "november", "december",
        "unassigned", "edit", "filter", "search", "back", "done", "cancel", "close", "more",
        // Job titles, areas and headers that sit next to names on a schedule.
        "stocker", "stockers", "associate", "associates", "unloader", "unloaders", "lead", "leads", "supervisor",
        "cashier", "manager", "asm", "crew", "night", "overnight", "evening", "morning", "afternoon", "freight",
        "receiving", "backroom", "grocery", "consumables", "dairy", "frozen", "hba", "gm", "deli", "bakery",
        "produce", "meat", "general", "merchandise", "remodel", "online", "pickup", "delivery", "digital", "fresh",
        "apparel", "electronics", "toys", "pets", "chemicals", "paper", "seasonal", "garden", "pharmacy", "auto",
        "front", "service", "desk", "training", "trainer", "new", "hire", "position", "role", "area", "zone",
        // Buttons and labels on roster and schedule screens.
        "roster", "message", "messages", "clocked", "tardy", "absent", "weekly", "search", "name", "ta", "tl",
        "details", "view", "profile", "call", "chat"
    ]

    /// The name among the lines above a shift: the nearest with a first and last name, otherwise the
    /// nearest single name. Someone listed above without a shift time (absent, not scheduled) is
    /// further up, so they aren't given the next person's time. Job titles and headers are left out.
    static func pick(_ candidates: [String]) -> String? {
        func wordCount(_ s: String) -> Int { s.split(whereSeparator: { " ,".contains($0) }).count }
        return candidates.last { wordCount($0) >= 2 } ?? candidates.last { $0.filter(\.isLetter).count >= 3 }
    }

    /// "CEM" in an avatar circle isn't a name.
    static func isInitials(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespaces)
        return !t.contains(" ") && t.count <= 4 && t == t.uppercased()
    }

    /// Takes off what sits around a name on screen: a status dot (often read as "•", "o" or "e"),
    /// and a ">" chevron at the end of a row.
    static func stripMarks(_ raw: String) -> String {
        var text = latinLookalikes(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        while let first = text.unicodeScalars.first, "•◦▪‣●○■□*·∙⦁-–—".unicodeScalars.contains(first) {
            text = String(text.unicodeScalars.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        if let range = text.range(of: #"^[oOeEc0]\s+(?=[A-Z][a-z])"#, options: .regularExpression) {
            text.removeSubrange(range)
        }
        while let last = text.last, ">›〉»".contains(last) {
            text = String(text.dropLast()).trimmingCharacters(in: .whitespaces)
        }
        return text
    }

    /// The text reader sometimes picks a Cyrillic or Greek letter that looks like a Latin one: "pm" read
    /// as "pт" (Cyrillic te), so a shift time wasn't seen and that person's name went to the next time.
    /// Schedules here are in English, so look-alikes become the Latin letter.
    static func latinLookalikes(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { (0x0370...0x03FF).contains($0.value) || (0x0400...0x04FF).contains($0.value) })
        else { return text }
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if let latin = lookalikes[scalar] { out.append(contentsOf: latin.unicodeScalars) } else { out.append(scalar) }
        }
        return String(out)
    }

    private static let lookalikes: [Unicode.Scalar: String] = [
        // Cyrillic
        "а": "a", "в": "B", "е": "e", "к": "k", "м": "m", "н": "H", "о": "o", "р": "p", "с": "c", "т": "m",
        "у": "y", "х": "x", "ѕ": "s", "і": "i", "ј": "j", "ԁ": "d", "ԛ": "q", "ԝ": "w",
        "А": "A", "В": "B", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O", "Р": "P", "С": "C", "Т": "T",
        "У": "Y", "Х": "X", "Ѕ": "S", "І": "I", "Ј": "J",
        // Greek
        "α": "a", "ο": "o", "ρ": "p", "μ": "m", "ν": "v", "τ": "t", "ι": "i", "κ": "k",
        "Α": "A", "Β": "B", "Ε": "E", "Η": "H", "Ι": "I", "Κ": "K", "Μ": "M", "Ν": "N", "Ο": "O", "Ρ": "P",
        "Τ": "T", "Χ": "X", "Υ": "Y", "Ζ": "Z",
    ]

    /// The line as a name, if it is one, with letters the text reader mistook for look-alike digits put
    /// back: "Dana 8 Whitfield" (B read as 8) → "Dana B Whitfield", "J0nes" → "Jones". Lines with times,
    /// dates or numbers of two or more digits ("Mon 12/14", "Stocking 2 TA") are left alone.
    static func nameLine(_ text: String) -> String? {
        if looksLikeName(text) { return text }
        guard let repaired = repairingDigits(text), looksLikeName(repaired) else { return nil }
        return repaired
    }

    static func repairingDigits(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.rangeOfCharacter(from: .decimalDigits) != nil,
              trimmed.range(of: #"[:/@#%&+=]|\d\d"#, options: .regularExpression) == nil else { return nil }
        // A digit on its own is an initial; inside a word it's a letter of that word.
        let initials: [Character: String] = ["8": "B", "0": "O", "1": "I", "5": "S", "6": "G", "2": "Z"]
        let inWord: [Character: Character] = ["0": "o", "1": "l", "5": "s", "8": "B", "6": "G"]
        var words: [String] = []
        for word in trimmed.split(separator: " ", omittingEmptySubsequences: true) {
            let core = word.trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
            if core.count == 1, let digit = core.first, digit.isNumber {
                guard let letter = initials[digit] else { return nil }
                words.append(word.replacingOccurrences(of: String(digit), with: letter))
                continue
            }
            // Only a digit among letters ("J0nes"), never a word that's mostly digits.
            let digits = core.filter(\.isNumber).count
            if digits > 0 {
                guard core.filter(\.isLetter).count >= 2, digits == 1 else { return nil }
                var fixed = ""
                for character in word {
                    if character.isNumber {
                        guard let letter = inWord[character] else { return nil }
                        fixed.append(letter)
                    } else {
                        fixed.append(character)
                    }
                }
                words.append(fixed)
            } else {
                words.append(String(word))
            }
        }
        // A name has at least two words with letters ("Dana 8 Whitfield"), not one ("Aisle 5").
        guard words.filter({ $0.filter(\.isLetter).count >= 2 }).count >= 2 else { return nil }
        return words.joined(separator: " ")
    }

    static func looksLikeName(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, trimmed.count <= 40 else { return false }
        let allowed = CharacterSet.letters.union(CharacterSet(charactersIn: " .,'-"))
        guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        let words = trimmed.lowercased().split(whereSeparator: { " ,.".contains($0) }).map(String.init)
        guard (1...5).contains(words.count), words.contains(where: { $0.count >= 2 }) else { return false }
        return !words.contains(where: { notNames.contains($0) })
    }

    /// "LOPEZ, MARIA J" → "Maria J Lopez"; "maria lopez" → "Maria Lopez"; mixed case is left alone.
    static func cleanName(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let comma = text.firstIndex(of: ",") {
            let last = text[..<comma].trimmingCharacters(in: .whitespaces)
            let first = text[text.index(after: comma)...].trimmingCharacters(in: .whitespaces)
            if !first.isEmpty, !last.isEmpty { text = first + " " + last }
        }
        let letters = text.filter(\.isLetter)
        if letters == letters.uppercased() || letters == letters.lowercased() {
            text = text.split(separator: " ").map { word in
                word.prefix(1).uppercased() + word.dropFirst().lowercased()
            }.joined(separator: " ")
        }
        return text
    }
}

/// One day's screenshots, read and waiting to be checked.
public struct ScreenshotDay: Identifiable, Sendable {
    public let id = UUID()
    public var day: Date
    /// True when a screenshot for this day had a date heading.
    public var dateRead: Bool
    public private(set) var shifts: [ImportedShift] = []

    public init(day: Date, dateRead: Bool) {
        self.day = day
        self.dateRead = dateRead
    }

    /// Adds another screenshot's shifts, leaving out anyone already read for this day.
    public mutating func add(_ more: [ImportedShift]) {
        for shift in more {
            let key = shift.name.lowercased()
            if !key.isEmpty, shifts.contains(where: { $0.name.lowercased() == key }) { continue }
            shifts.append(shift)
        }
    }
}
