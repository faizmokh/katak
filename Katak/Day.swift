import Foundation

struct Todo: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
}

struct Bloom: Identifiable, Codable {
    var id: UUID { task.id }
    let task: Todo
    let date: Date
    let stage: Int
}

struct Day: Codable {
    var queue: [Todo] = []
    var history: [Bloom] = []
    var selected: UUID?
    var started: Date?
    var rare: Int?
    var active: Todo? { queue.first { $0.id == selected } }

    func done(_ now: Date) -> Bool {
        history.contains { Calendar.current.isDate($0.date, inSameDayAs: now) }
    }

    func stage(_ now: Date) -> Int {
        guard active != nil, let started else { return 0 }
        let elapsed = now.timeIntervalSince(started)
        if elapsed >= 8 * 3600 { return rare ?? 4 }
        return max(0, Int(elapsed / 7200))
    }

    /// How long today's frog has been growing, in words.
    func growth(_ now: Date) -> String {
        let minutes = started.map { max(0,Int(now.timeIntervalSince($0) / 60)) } ?? 0
        if minutes < 1 { return "just started" }
        if minutes < 60 { return "growing for \(minutes) minute\(minutes == 1 ? "" : "s")" }
        let hours = minutes / 60
        return "growing for \(hours) hour\(hours == 1 ? "" : "s")"
    }

    /// Add the first-run list, skipping blanks. A lone task has nothing to compare against, so it becomes today's frog.
    mutating func add(_ titles: [String], at now: Date) {
        let tasks = titles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.map { Todo(title: $0) }
        queue += tasks
        if queue.count == 1, let only = tasks.first { choose(only.id, at: now) }
    }

    mutating func choose(_ id: UUID, at now: Date) {
        guard !done(now), queue.contains(where: { $0.id == id }) else { return }
        selected = id
        if started == nil {
            started = now
            rare = Int.random(in: 0..<20) == 0 ? Int.random(in: 5...9) : nil
        }
    }

    mutating func finish(_ now: Date) {
        guard let task = active, !done(now) else { return }
        history.insert(Bloom(task: task, date: now, stage: stage(now)), at: 0)
        queue.removeAll { $0.id == task.id }
        selected = nil
    }

    mutating func undo(_ now: Date) {
        guard let index = history.firstIndex(where: { Calendar.current.isDate($0.date, inSameDayAs: now) }) else { return }
        let task = history.remove(at: index).task
        queue.insert(task, at: 0)
        selected = task.id
    }

    mutating func rollover(_ now: Date) {
        if let started, !Calendar.current.isDate(started, inSameDayAs: now) {
            selected = nil
            self.started = nil
            rare = nil
        }
    }
}
