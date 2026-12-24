import Foundation
@main struct DayChecks {
    static func main() throws {
        var day = Day()
        let now = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600)
        let first = Todo(title:"Draft")
        let other = Todo(title:"Review")
        day.queue = [first,other]
        day.choose(first.id, at:now)
        day.rare = nil
        for i in 0...4 {
            precondition(day.stage(now.addingTimeInterval(Double(i)*7200)) == i)
        }
        for (seconds,words) in [(0,"just started"),(60,"growing for 1 minute"),(3599,"growing for 59 minutes"),(3600,"growing for 1 hour"),(18000,"growing for 5 hours")] {
            precondition(day.growth(now.addingTimeInterval(Double(seconds))) == words)
        }
        // A rare day shows its boss from the first choice. Growth still runs underneath and sets the flower.
        day.rare = 9
        precondition(day.stage(now) == 9 && day.stage(now.addingTimeInterval(28800)) == 9)
        precondition(day.size(now) == 0 && day.size(now.addingTimeInterval(7200)) == 1 && day.size(now.addingTimeInterval(90000)) == 4)
        day.choose(other.id,at:now)
        precondition(day.rare == 9 && day.started == now)
        day.finish(now.addingTimeInterval(7200))
        day.finish(now.addingTimeInterval(7200))
        day.choose(first.id,at:now)
        precondition(day.history.count == 1 && day.queue == [first] && day.active == nil)
        precondition(day.history[0].stage == 9 && day.history[0].size == 1 && day.history[0].growth == 1)
        day = try JSONDecoder().decode(Day.self,from:JSONEncoder().encode(day))
        day.undo(now)
        precondition(day.active == other && day.history.isEmpty)
        day.finish(now)
        precondition(day.history[0].growth == 0)
        let tomorrow = Calendar.current.date(byAdding:.day,value:1,to:now)!
        day.rollover(tomorrow)
        precondition(!day.done(tomorrow) && day.started == nil && day.queue == [first])
        day.choose(first.id,at:tomorrow)
        day.rare = nil
        precondition(day.stage(tomorrow) == 0)
        // Blooms saved before sizes existed: a plain stage is its own size, and a boss was always fully grown.
        for (stage,growth) in [(2,2),(4,4),(7,4)] {
            let json = #"{"task":{"id":"03010000-0000-4000-8000-000000000000","title":"Old"},"date":0,"stage":\#(stage)}"#
            let old = try JSONDecoder().decode(Bloom.self,from:Data(json.utf8))
            precondition(old.size == nil && old.growth == growth)
        }
        var fresh = Day()
        fresh.add(["","  "],at:now)
        precondition(fresh.queue.isEmpty && fresh.started == nil)
        var several = fresh
        several.add([" Draft ","","Review"],at:now)
        precondition(several.queue.map(\.title) == ["Draft","Review"] && several.active == nil && several.started == nil)
        fresh.add(["","Draft\n",""],at:now)
        precondition(fresh.active?.title == "Draft" && fresh.started == now)
        fresh.add(["Review"],at:now)
        precondition(fresh.queue.count == 2 && fresh.active?.title == "Draft")
        // A task's look comes from its saved identifier, so it survives a round trip and never depends on the clock.
        let fixed = Todo(id:UUID(uuidString:"03010000-0000-4000-8000-000000000000")!,title:"Fixed")
        precondition(fixed.variant == 0x0103)
        let restored = try JSONDecoder().decode(Todo.self,from:JSONEncoder().encode(fixed))
        precondition(restored.variant == fixed.variant)
        print("Daily lifecycle passed")
    }
}
