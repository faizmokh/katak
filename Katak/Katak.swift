import SwiftUI

@main
struct KatakApp: App {
    @State private var store = Store()
    var body: some Scene {
        Window("Katak", id: "pond") {
            Content(store:store)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing:.newItem) {
                Button("New Task") { store.newTask += 1 }
                    .keyboardShortcut("n")
                Button("Pond History") { store.showHistory = true }
                    .keyboardShortcut("h",modifiers:[.command,.shift])
            }
        }
    }
}

@MainActor @Observable final class Store {
    var data = Day()
    var now = Date()
    var edit: Todo?
    /// Bumped to ask the window for its new-task row, from the toolbar or the menu.
    var newTask = 0
    var showHistory = false
    var error: String?
    var preview: Int?
    var playing: Int?
    var began = Date()
    var playback: Task<Void,Never>?
    var expanded = false
    var idleTick = 0
    var reduced = false
    private var lastDock = ""
    private let file = URL.applicationSupportDirectory.appending(path:"Katak/pond.json")
    private var safeToWrite = true
    private var timer: Timer?
    init() {
        if FileManager.default.fileExists(atPath:file.path) {
            do { data = try JSONDecoder().decode(Day.self,from:Data(contentsOf:file)) }
            catch {
                safeToWrite = false
                self.error = "Couldn’t open the pond. Your original file has been preserved. " + error.localizedDescription
            }
        }
        data.rollover(now)
        timer = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }
    var done: Bool { data.done(now) }
    var stage: Int { preview ?? playing ?? data.stage(now) }
    var hour: Int { Calendar.current.component(.hour,from:now) }
    func refresh() {
        now = Date()
        data.rollover(now)
        idleTick += 1
        let tick = reduced ? 0 : (idleTick % 2)*11
        let key = "\(stage)-\(hour)-\(done)-\(tick)"
        if playing == nil && lastDock != key {
            lastDock = key
            Art.dock(stage:stage,hour:hour,done:done && preview == nil,tick:tick)
        }
    }
    @discardableResult func commit(_ change: (inout Day)->Void) -> Bool {
        guard safeToWrite else { error = "The pond is read-only because its saved file couldn’t be opened."; return false }
        var next = data
        next.rollover(Date())
        change(&next)
        do {
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try JSONEncoder().encode(next).write(to:file,options:.atomic)
            data = next
            refresh()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
    func stop() {
        if playing != nil { lastDock = "" }
        playback?.cancel()
        playing = nil
        preview = nil
        refresh()
    }
    func play(_ sample: Int? = nil) {
        stop()
        let type = sample ?? data.stage(now)
        if sample == nil {
            guard data.active != nil, !done, commit({ $0.finish(Date()) }) else { return }
        }
        expanded = false
        preview = sample
        playing = type
        began = Date()
        refresh()
        playback = Task { [weak self] in
            let start = Date()
            let duration = self?.reduced == true ? 1 : Art.duration(type)
            while !Task.isCancelled && Date().timeIntervalSince(start) < duration {
                guard let self else { return }
                if !self.reduced {
                    Art.dock(stage:type,hour:self.hour,done:false,tick:0,elapsed:Date().timeIntervalSince(start))
                }
                try? await Task.sleep(for:.milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            self?.lastDock = ""
            self?.playing = nil
            self?.preview = nil
            self?.refresh()
        }
    }
}

struct Pond: View {
    // One art pixel is exactly three points, so every pixel in the window is the same size.
    static let pixel = 3
    static let width = CGFloat(208*pixel)
    static let sceneHeight = CGFloat(96*pixel)
    var store: Store
    var height: CGFloat
    var fade: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval:store.playing == nil ? 0.12 : 0.05, paused:store.reduced)) { clock in
            let running = store.playing != nil
            let elapsed = max(0,clock.date.timeIntervalSince(store.began))
            let tick = store.reduced ? 0 : Int(clock.date.timeIntervalSinceReferenceDate*8)
            let scene = Art.scene(stage:store.stage,hour:store.hour,tick:tick,
                                  elapsed:running && !store.reduced ? elapsed : nil,
                                  done:store.done && !running)
            let img = Art.window(scene,rows:Int((height/CGFloat(Self.pixel)).rounded(.up)),fade:fade,tick:tick)
            ZStack(alignment:.topLeading) {
                Image(decorative:img,scale:1).interpolation(.none).resizable()
                    .frame(width:Self.width,height:CGFloat(img.height*Self.pixel))
                let recent = store.data.history.filter { bloom in
                    let age = Calendar.current.dateComponents([.day],from:Calendar.current.startOfDay(for:bloom.date),to:Calendar.current.startOfDay(for:store.now)).day ?? -1
                    return age >= 1 && age <= 6
                }
                ForEach(Array(recent.enumerated()), id:\.element.id) { i,item in
                    let spots = [(12,74),(180,72),(39,84),(154,84),(28,67),(160,67)]
                    let point = spots[i%6]
                    Flower(index:item.stage)
                        .help(item.task.title)
                        .offset(x:CGFloat(point.0*Self.pixel),y:CGFloat(point.1*Self.pixel))
                }
            }
        }.frame(width:Self.width,height:height,alignment:.top).clipped()
    }
}

struct Flower: View {
    let index:Int
    var body: some View {
        Canvas { c,_ in
            let petals:[(Int,Int)] = [(0xff86ae,0xffc8db),(0xffa552,0xffd6b1),(0xfff3dc,0xfffaef),(0xb58be8,0xddcaf5),(0xffd84f,0xffedaf)]
            let color = petals[index%5]
            // Fifteen by nine art pixels, matching the pond's grid.
            func block(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ hex:Int) {
                let fill = Color(red:Double(hex>>16&255)/255,green:Double(hex>>8&255)/255,blue:Double(hex&255)/255)
                let p = Pond.pixel
                c.fill(Path(CGRect(x:x*p,y:y*p,width:w*p,height:h*p)),with:.color(fill))
            }
            block(1,7,13,2,0x245c4a)
            block(0,6,15,2,0x7dbd4d)
            block(3,6,5,1,0xa9dc6a)
            block(3,2,9,4,color.0)
            block(5,0,5,6,color.1)
            block(6,4,3,2,0xffd34d)
        }.frame(width:CGFloat(15*Pond.pixel),height:CGFloat(9*Pond.pixel)).accessibilityHidden(true)
    }
}
