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
        day.rare = 9
        precondition(day.stage(now.addingTimeInterval(28800)) == 9)
        day.choose(other.id,at:now)
        day.finish(now)
        day.finish(now)
        day.choose(first.id,at:now)
        precondition(day.history.count == 1 && day.queue == [first] && day.active == nil)
        day = try JSONDecoder().decode(Day.self,from:JSONEncoder().encode(day))
        day.undo(now)
        precondition(day.active == other && day.history.isEmpty)
        day.finish(now)
        let tomorrow = Calendar.current.date(byAdding:.day,value:1,to:now)!
        day.rollover(tomorrow)
        precondition(!day.done(tomorrow) && day.started == nil && day.queue == [first])
        day.choose(first.id,at:tomorrow)
        precondition(day.stage(tomorrow) == 0)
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
        print("Daily lifecycle passed")
    }
}
