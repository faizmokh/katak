import Foundation

struct Todo: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String

    /// A stable number from the saved identifier. The frog's species and pattern derive from it,
    /// so a task keeps its look across switches, relaunches, and undo without storing anything new.
    var variant: Int { Int(id.uuid.0) | Int(id.uuid.1) << 8 }
}

struct Bloom: Identifiable, Codable {
    var id: UUID { task.id }
    let task: Todo
    let date: Date
    let stage: Int
    /// How far the frog had grown when eaten, 0–4. Saves from before this field lack it.
    var size: Int? = nil

    /// A plain stage is its own size. A boss saved without a size only ever appeared fully grown.
    var growth: Int { size ?? min(stage,4) }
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

    /// Growth alone, 0–4: one step for every two hours the clock has run.
    func size(_ now: Date) -> Int {
        guard active != nil, let started else { return 0 }
        return min(4, max(0, Int(now.timeIntervalSince(started) / 7200)))
    }

    /// The frog on screen. On a rare day the boss is there from the first choice, so waiting earns nothing.
    func stage(_ now: Date) -> Int {
        guard active != nil, started != nil else { return 0 }
        return rare ?? size(now)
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
        history.insert(Bloom(task: task, date: now, stage: stage(now), size: size(now)), at: 0)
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
