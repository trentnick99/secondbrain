import Foundation

/// Finds an open task that looks like the one being captured, so Quick Capture can say
/// "You already have “Zone the front” due today" before a second copy is added.
///
/// Rules only, on the phone: titles are compared as sets of meaningful words. It never blocks
/// saving and never merges anything; it only points at the existing task.
public enum SimilarTasks {
    /// Words that don't tell two tasks apart ("make sure the…", "please…").
    static let fillerWords: Set<String> = [
        "a", "an", "the", "to", "and", "or", "of", "for", "on", "in", "at", "by", "with", "about", "from", "up",
        "my", "our", "your", "his", "her", "their", "this", "that", "it", "is", "are", "be", "get", "got",
        "please", "make", "sure", "need", "needs", "go", "do", "some", "more", "all", "again", "also",
        "today", "tonight", "tomorrow", "asap", "now", "still", "just"
    ]

    /// The meaningful words of a title: lowercased, punctuation dropped, simple plurals folded
    /// ("aisles" → "aisle"), filler words removed.
    public static func keywords(_ text: String) -> Set<String> {
        let separators = CharacterSet.alphanumerics.inverted
        var words: Set<String> = []
        for raw in text.lowercased().components(separatedBy: separators) where !raw.isEmpty {
            guard !fillerWords.contains(raw) else { continue }
            if raw.count == 1, raw.first?.isNumber != true { continue }
            words.insert(fold(raw))
        }
        return words
    }

    /// "aisles" → "aisle", "boxes" → "box", "dates" → "date". Short words and "ss" endings stay.
    static func fold(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss") else { return word }
        if word.hasSuffix("xes") || word.hasSuffix("ches") || word.hasSuffix("shes") { return String(word.dropLast(2)) }
        return String(word.dropLast())
    }

    /// How alike two titles are, from 0 (nothing shared) to 1 (the same words).
    public static func similarity(_ a: String, _ b: String) -> Double {
        score(keywords(a), keywords(b))
    }

    static func score(_ a: Set<String>, _ b: Set<String>) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let shared = a.intersection(b).count
        return Double(shared) / Double(a.union(b).count)
    }

    /// Whether two titles are close enough to mention: the same words, or at least two shared words
    /// making up most of both ("Zone the front" and "Zone the front end"). "Zone aisle 5" and
    /// "Zone aisle 6" are different tasks.
    public static func isSimilar(_ a: String, _ b: String) -> Bool {
        let x = keywords(a), y = keywords(b)
        guard !x.isEmpty, !y.isEmpty else { return false }
        if x == y { return true }
        return x.intersection(y).count >= 2 && score(x, y) >= 0.6
    }

    /// The open task most like `title`, if any is similar enough. Finished and archived tasks are
    /// ignored. When several match (a repeating task's copies), the most alike wins, then the one
    /// due soonest.
    public static func bestMatch(for title: String, among tasks: [TaskSnapshot]) -> TaskSnapshot? {
        let words = keywords(title)
        guard !words.isEmpty else { return nil }
        var best: (task: TaskSnapshot, score: Double)?
        for task in tasks where task.isOpen {
            let other = keywords(task.title)
            guard !other.isEmpty else { continue }
            let alike = words == other || (words.intersection(other).count >= 2 && score(words, other) >= 0.6)
            guard alike else { continue }
            let s = score(words, other)
            if let current = best {
                if s > current.score || (s == current.score && dueOrder(task, before: current.task)) {
                    best = (task, s)
                }
            } else {
                best = (task, s)
            }
        }
        return best?.task
    }

    private static func dueOrder(_ a: TaskSnapshot, before b: TaskSnapshot) -> Bool {
        switch (a.dueDate, b.dueDate) {
        case let (x?, y?): return x < y
        case (_?, nil): return true
        default: return false
        }
    }
}
