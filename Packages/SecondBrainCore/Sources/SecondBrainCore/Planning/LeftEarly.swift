import Foundation

// MARK: Left early

/// Someone who left before the end of their shift: kept as a time only ("who's still here"), never a
/// reason. They stop counting as on the floor after that time, their unfinished pieces can be covered
/// like a call-off's, and anything nobody took over stays theirs at the close-out, so it isn't lost.
extension TeamDayPlan {
    /// Working (not called off) and not gone early by this time. With no time, the day is over:
    /// everyone who left early has gone.
    public func stillHere(at minute: Int? = nil) -> [RosterEntry] {
        working.filter { !$0.hasLeft(by: minute) }
    }

    /// Working people who left early, by this time (with no time, everyone who left early).
    public func goneEarly(by minute: Int? = nil) -> [RosterEntry] {
        working.filter { $0.hasLeft(by: minute) }
    }

    /// A moment as minutes from the start of this plan's day, like shift times: past midnight keeps
    /// counting (1:00 AM the next morning is 1,500), and a later day is far past every shift.
    public func minute(at date: Date, calendar: Calendar) -> Int? {
        guard let start = Self.date(fromKey: day, calendar: calendar) else { return nil }
        return calendar.dateComponents([.minute], from: start, to: date).minute
    }

    /// Where the "Left at" picker starts: now, to the nearest 5 minutes, kept inside their shift.
    public func suggestedLeaveTime(for personID: UUID, now minute: Int?) -> Int? {
        person(personID)?.suggestedLeaveTime(now: minute)
    }

    /// Marks someone as gone early at a time (plan minutes), or back on the floor with nil. Someone
    /// called off can't also leave early, and a time at or after the end of their shift isn't early.
    /// Returns whether anything changed.
    @discardableResult
    public mutating func setLeftEarly(_ personID: UUID, at minute: Int?) -> Bool {
        guard let index = people.firstIndex(where: { $0.id == personID }) else { return false }
        guard let minute else {
            guard people[index].leftAt != nil else { return false }
            people[index].leftAt = nil
            people[index].handedOver = []   // back on the floor: what was handed over stays with whoever has it
            return true
        }
        guard !people[index].calledOff, minute < people[index].end else { return false }
        let time = max(people[index].start, minute)
        guard people[index].leftAt != time else { return false }
        people[index].leftAt = time
        return true
    }

    /// Marks a call-off, or takes it back. A call-off wins over leaving early, so that time is cleared.
    public mutating func setCalledOff(_ personID: UUID, _ on: Bool) {
        guard let index = people.firstIndex(where: { $0.id == personID }) else { return }
        people[index].calledOff = on
        if on {
            people[index].leftAt = nil
            people[index].handedOver = []
        }
    }

    /// Who could pick up someone's work: everyone working but them, leaving out anyone gone by then
    /// (for a call-off, anyone who left early; for someone who left early, anyone who left before them).
    public func coverCandidates(for personID: UUID) -> [RosterEntry] {
        guard let out = person(personID) else { return [] }
        return working.filter { other in
            guard other.id != personID else { return false }
            guard let gone = other.leftEarlyAt else { return true }
            guard let left = out.leftEarlyAt else { return false }
            return gone > left
        }
    }

    /// For someone who left early: the unfinished pieces of theirs that were handed to someone still here
    /// after they left (Give on Cover the rest of their work). A piece with the same name that someone
    /// else already had ("Pull", "Zone") is that person's own work, so it doesn't take theirs.
    public func handedOff(_ person: RosterEntry) -> [String] {
        guard person.leftEarlyAt != nil, !person.handedOver.isEmpty else { return [] }
        let others = coverCandidates(for: person.id)
        guard !others.isEmpty else { return [] }
        return person.unfinishedParts.filter { piece in
            person.handedOver.contains { $0.lowercased() == piece.lowercased() }
                && others.contains { RosterEntry.contains(piece, in: $0.assignment) }
        }
    }

    /// Gives a piece of someone's work to another person; if they left early, remembers it was handed over
    /// so it leaves their check-in and close-out.
    public mutating func handOver(_ piece: String, from personID: UUID, to otherID: UUID) {
        _ = give(piece: piece, to: [otherID])
        guard let index = people.firstIndex(where: { $0.id == personID }), people[index].leftEarlyAt != nil,
              !people[index].handedOver.contains(where: { $0.lowercased() == piece.lowercased() }) else { return }
        people[index].handedOver.append(piece)
    }

    /// The pieces that are still this person's to check in on and close out: their whole assignment,
    /// less anything someone took over after they left early.
    public func trackedPieces(for person: RosterEntry) -> [String] {
        let passed = handedOff(person)
        let parts = RosterEntry.parts(of: person.assignment)
        guard !passed.isEmpty else { return parts }
        return parts.filter { part in !passed.contains { $0.lowercased() == part.lowercased() } }
    }

    /// People working with pieces still theirs: who a check-in and close-out ask about.
    public var peopleToTrack: [RosterEntry] {
        assigned.filter { !trackedPieces(for: $0).isEmpty }
    }
}

extension RosterEntry {
    /// Where a "Left at" picker starts: now (plan minutes), to the nearest 5 minutes, kept inside
    /// their shift. With no time, just before the end of their shift.
    public func suggestedLeaveTime(now minute: Int?) -> Int {
        let latest = max(start, end - 5)
        guard let minute else { return latest }
        let rounded = Int((Double(minute) / 5).rounded()) * 5
        return min(max(rounded, start), latest)
    }
}
