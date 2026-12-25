import SwiftUI
import Sparkle

/// Closing the pond leaves the frog in the Dock. Clicking the Dock icon brings the window back.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct KatakApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow
    @State private var store = Store()
    #if !DEBUG
    private let updates = SPUStandardUpdaterController(
        startingUpdater:!(Bundle.main.object(forInfoDictionaryKey:"SUPublicEDKey") as? String ?? "").isEmpty,
        updaterDelegate:nil, userDriverDelegate:nil)
    #endif
    var body: some Scene {
        Window("Katak", id: "pond") {
            Content(store:store)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing:.newItem) {
                Button("New Task") { openWindow(id:"pond");store.newTask = true }
                    .keyboardShortcut("n")
                Button("Pond History") { openWindow(id:"pond");store.showHistory = true }
                    .keyboardShortcut("h",modifiers:[.command,.shift])
            }
            #if !DEBUG
            CommandGroup(after:.appInfo) {
                CheckForUpdates(updater:updates.updater)
            }
            #endif
            CommandGroup(replacing:.help) {
                Button("How Katak Works") { openWindow(id:"pond");store.showIntro = true }
            }
        }
    }
}

/// The standard menu item. Sparkle disables it while a check is already running.
struct CheckForUpdates: View {
    let updater: SPUUpdater
    @State private var ready = false
    var body: some View {
        Button("Check for Updates…") { updater.checkForUpdates() }
            .disabled(!ready)
            .onReceive(updater.publisher(for:\.canCheckForUpdates)) { ready = $0 }
    }
}

@MainActor @Observable final class Store {
    var data = Day()
    var now = Date()
    var edit: Todo?
    /// Asks the window for its new-task row, from the toolbar or the menu. It stays set until a window answers.
    var newTask = false
    var showHistory = false
    var showIntro = false
    var error: String?
    var preview: Int?
    var playing: Int?
    var began = Date()
    var playback: Task<Void,Never>?
    var expanded = false
    var idlePreview: Art.Idle?
    var idleBegan = Date()
    var reduced = false
    // Short reactions in the pond. Each is only a start time: none of them touches saved data.
    var flinchBegan: Date?
    var popBegan: Date?
    var wiltBegan: Date?
    var ripples: [(x: Int, y: Int, began: Date)] = []
    private var lastDock = ""
    /// A Dock act playing on its own clock, for a growth pop or a preview. The window keeps its own idle motion.
    private var dockAct: (act: Art.DockAct, began: Date)?
    private var grown: Int?
    private let file = URL.applicationSupportDirectory.appending(path:"Katak/pond.json")
    private var safeToWrite = true
    private var timer: Timer?
    private var dockTimer: Timer?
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
        dockTimer = Timer.scheduledTimer(withTimeInterval:1/Double(Art.Idle.rate),repeats:true) { [weak self] _ in
            Task { @MainActor in self?.refreshDock(at:Date()) }
        }
    }
    var done: Bool { data.done(now) }
    var stage: Int { preview ?? playing ?? data.stage(now) }
    var hour: Int { Calendar.current.component(.hour,from:now) }
    func refresh() {
        now = Date()
        data.rollover(now)
        refreshDock(at:now)
    }
    func idleAnimation(at date: Date) -> (motion: Art.Idle, frame: Int) {
        guard !reduced else { return (.breathe, 0) }
        let frame = Int(max(0,date.timeIntervalSince(idleBegan))*Double(Art.Idle.rate))
        if let idlePreview { return (idlePreview, frame) }
        if playing == nil && !done && stage < 5 { return Art.Idle.ambient(at:frame) }
        return (.breathe, frame)
    }
    /// The look of the frog on screen. An ending keeps the look it started with, since finishing clears the selection.
    var look: Art.Look { playing != nil ? playLook : data.active.map { Art.Look(seed:$0.variant) } ?? Art.Look() }
    private var playLook = Art.Look()
    var idleStage: Int { idlePreview == nil ? stage : done ? 0 : min(stage,4) }

    /// Frames since a reaction began, or nil once it has run its length.
    func frames(since began: Date?, at date: Date, length: Int) -> Int? {
        guard !reduced, let began else { return nil }
        let frame = Int(max(0,date.timeIntervalSince(began))*Double(Art.Idle.rate))
        return frame < length ? frame : nil
    }
    /// A plain frog is on the pad and free to react. Bosses and endings keep their own motion.
    private var reactive: Bool { !reduced && playing == nil && preview == nil && !done && stage < 5 && wiltBegan == nil }
    private var resting: Bool { reactive && idlePreview == nil && idleAnimation(at:Date()).motion == .breathe }
    /// The frog notices the pointer over the button.
    func flinch() {
        guard resting else { return }
        flinchBegan = Date()
    }
    /// One hop on the lily pad, for a newly chosen frog or a poke.
    func hop() {
        guard reactive else { return }
        idleBegan = Date()
        idlePreview = .hop
        refreshDock(at:idleBegan)
    }
    /// The flower closes before the frog comes back.
    func wilt() {
        guard !reduced, playing == nil else { return }
        wiltBegan = Date()
    }
    /// A click in the pond, in scene pixels from the bottom left. The frog and its pad hop, and open water ripples.
    func poke(x: Int, y: Int) {
        guard !reduced, playing == nil, preview == nil, done || stage < 5 else { return }
        let onPad = (52...156).contains(x) && y <= 19
        let width = Art.idleWidths[min(stage,4)]
        let onFrog = !done && abs(x-104) <= width/2+2 && (15...21+width).contains(y)
        if onFrog || (onPad && !done) {
            if resting { hop() }
            return
        }
        guard (2..<30).contains(y), !onPad else { return }
        let now = Date()
        ripples.removeAll { now.timeIntervalSince($0.began) > 1 }
        ripples.append((x,y,now))
    }

    private func refreshDock(at date: Date) {
        guard playing == nil else { return }
        if wiltBegan != nil, frames(since:wiltBegan,at:date,length:Art.wiltFrames) == nil {
            wiltBegan = nil
            hop()
            return
        }
        if let idlePreview, reduced || idleAnimation(at:date).frame >= idlePreview.frames {
            self.idlePreview = nil
            idleBegan = date
        }
        let frog = idleStage
        let completed = done && idlePreview == nil
        let (motion, frame) = idleAnimation(at:date)
        let tick = reduced ? 0 : frog >= 5 && !completed
            ? (Int(date.timeIntervalSinceReferenceDate/2)%2)*11
            : (Int(date.timeIntervalSinceReferenceDate*8)/6 % 2)*6
        var key = "\(frog)-\(hour)-\(completed)-\(tick)-\(look)"
        let growing = frog < 5 && !completed && !reduced
        // Only growth seen while the app runs earns a pop. Previews and new frogs never do.
        if growing && idlePreview == nil && preview == nil {
            if let grown, frog == grown+1 {
                dockAct = (.pop,date)
                popBegan = date
            }
            grown = frog
        } else if idlePreview == nil {
            grown = nil
        }
        if let playingAct = dockAct {
            let actFrame = Int(max(0,date.timeIntervalSince(playingAct.began))*Double(Art.Idle.rate))
            if growing && actFrame < Art.Idle.swim.frames {
                key += "-\(playingAct.act)-\(actFrame)"
                guard lastDock != key else { return }
                lastDock = key
                Art.dock(stage:frog,hour:hour,done:false,tick:tick,idle:.swim,idleFrame:actFrame,look:look,act:playingAct.act)
                return
            }
            dockAct = nil
        }
        var act = Art.DockAct.press
        if motion == .swim && idlePreview == nil {
            let cycle = Int(max(0,date.timeIntervalSince(idleBegan))*Double(Art.Idle.rate))/(Art.Idle.restFrames+Art.Idle.swim.frames)
            act = .ambient(cycle:cycle,hour:hour)
        }
        if frog < 5 && !completed {
            if motion == .breathe {
                let pose = motion.pose(at:frame,width:0)
                key += "-\(pose.stretch)-\(pose.blink)"
            } else {
                key += "-\(motion)-\(frame)"
            }
        }
        guard lastDock != key else { return }
        lastDock = key
        Art.dock(stage:frog,hour:hour,done:completed,tick:tick,idle:motion,idleFrame:frame,look:look,act:act)
    }
    #if DEBUG
    func previewDock(_ act: Art.DockAct) {
        guard !reduced else { return }
        stop()
        dockAct = (act,Date())
        if act == .pop { popBegan = Date() }
        refreshDock(at:Date())
    }
    func previewIdle(_ motion: Art.Idle) {
        guard !reduced else { return }
        stop()
        idleBegan = Date()
        idlePreview = motion
        refreshDock(at:idleBegan)
    }
    #endif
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
        idlePreview = nil
        dockAct = nil
        flinchBegan = nil
        popBegan = nil
        wiltBegan = nil
        ripples = []
        idleBegan = Date()
        refresh()
    }
    func play(_ sample: Int? = nil) {
        stop()
        let type = sample ?? data.stage(now)
        let look = look
        if sample == nil {
            guard data.active != nil, !done, commit({ $0.finish(Date()) }) else { return }
        }
        expanded = false
        preview = sample
        playLook = look
        playing = type
        began = Date()
        refresh()
        playback = Task { [weak self] in
            let start = Date()
            let duration = self?.reduced == true ? 1 : Art.duration(type)
            while !Task.isCancelled && Date().timeIntervalSince(start) < duration {
                guard let self else { return }
                if !self.reduced {
                    Art.dock(stage:type,hour:self.hour,done:false,tick:0,elapsed:Date().timeIntervalSince(start),look:look)
                }
                try? await Task.sleep(for:.milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            self?.lastDock = ""
            self?.playing = nil
            self?.preview = nil
            self?.idleBegan = Date()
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
    @State private var hovered: UUID?
    @FocusState private var focused: UUID?
    var body: some View {
        ZStack(alignment:.topLeading) {
            scene
            flowers
        }
        .frame(width:Self.width,height:height,alignment:.top).clipped()
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in
            store.poke(x:Int(tap.location.x)/Self.pixel,y:96-Int(tap.location.y)/Self.pixel)
        })
    }
    private var scene: some View {
        TimelineView(.animation(minimumInterval:store.playing == nil ? 1/Double(Art.Idle.rate) : 0.05, paused:store.reduced)) { clock in
            let running = store.playing != nil
            let elapsed = max(0,clock.date.timeIntervalSince(store.began))
            let tick = store.reduced ? 0 : Int(clock.date.timeIntervalSinceReferenceDate*8)
            let idle = store.idleAnimation(at:clock.date)
            // After Undo the flower closes first, so the finished pond stays up for those frames.
            let wilt = running ? nil : store.frames(since:store.wiltBegan,at:clock.date,length:Art.wiltFrames)
            let ripples = store.ripples.compactMap { ripple in
                store.frames(since:ripple.began,at:clock.date,length:Art.rippleFrames).map { (x:ripple.x,y:ripple.y,frame:$0) }
            }
            let scene = Art.scene(stage:running ? store.stage : store.idleStage,hour:store.hour,tick:tick,
                                  elapsed:running && !store.reduced ? elapsed : nil,
                                  done:(store.done && !running && store.idlePreview == nil) || wilt != nil,
                                  idle:idle.motion,idleFrame:idle.frame,look:store.look,
                                  flinch:store.frames(since:store.flinchBegan,at:clock.date,length:Art.flinchFrames),
                                  sparkle:store.frames(since:store.popBegan,at:clock.date,length:Art.sparkleFrames),
                                  ripples:running ? [] : ripples,wilt:wilt ?? 0)
            let img = Art.window(scene,rows:Int((height/CGFloat(Self.pixel)).rounded(.up)),fade:fade,tick:tick)
            Image(decorative:img,scale:1).interpolation(.none).resizable()
                .frame(width:Self.width,height:CGFloat(img.height*Self.pixel))
        }
    }
    /// The last six days' flowers. They sit apart from the clock above, so keyboard focus is never rebuilt mid-frame.
    private var flowers: some View {
        let recent = store.data.history.filter { bloom in
            let age = Calendar.current.dateComponents([.day],from:Calendar.current.startOfDay(for:bloom.date),to:Calendar.current.startOfDay(for:store.now)).day ?? -1
            return age >= 1 && age <= 6
        }
        return ForEach(Array(recent.enumerated()), id:\.element.id) { i,item in
            let spots = [(12,74),(180,72),(39,84),(154,84),(28,67),(160,67)]
            let point = spots[i%6]
            let lifted = hovered == item.id || focused == item.id
            // Under the pointer or keyboard focus, a flower lifts one art pixel and names its task at once.
            Button { store.showHistory = true } label: {
                Flower(index:item.stage,size:item.growth).contentShape(Rectangle())
            }
            .buttonStyle(.plain).focused($focused,equals:item.id)
            .accessibilityLabel("\(item.task.title), \(item.day)").accessibilityHint("Opens Pond History")
            .offset(y:lifted ? -CGFloat(Self.pixel) : 0)
            .animation(store.reduced ? nil : Motion.spring,value:lifted)
            .overlay(alignment:point.0 > 104 ? .bottomTrailing : .bottomLeading) {
                if lifted {
                    Text(item.task.title+" · "+item.day).font(Scale.detail).foregroundStyle(Palette.surface).lineLimit(1)
                        .padding(.horizontal,Space.m).padding(.vertical,Space.xs)
                        .background(Palette.ink,in:.capsule)
                        .frame(maxWidth:260).fixedSize()
                        .offset(y:-36).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onHover { inside in
                if inside { hovered = item.id } else if hovered == item.id { hovered = nil }
            }
            .offset(x:CGFloat(point.0*Self.pixel),y:CGFloat(point.1*Self.pixel))
            .zIndex(lifted ? 1 : 0)
        }
    }
}

/// A bloom for one eaten frog. The smaller the frog was when eaten, the fuller the flower.
struct Flower: View {
    let index:Int
    var size = 1
    /// Points per art pixel. Three matches the pond's grid.
    var pixel = Pond.pixel
    var body: some View {
        Canvas { c,_ in
            let petals:[(Int,Int)] = [(0xff86ae,0xffc8db),(0xffa552,0xffd6b1),(0xfff3dc,0xfffaef),(0xb58be8,0xddcaf5),(0xffd84f,0xffedaf)]
            let color = petals[index%5]
            // Fifteen by nine art pixels.
            func block(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ hex:Int) {
                c.fill(Path(CGRect(x:x*pixel,y:y*pixel,width:w*pixel,height:h*pixel)),with:.color(Color(hex:hex)))
            }
            block(1,7,13,2,0x245c4a)
            block(0,6,15,2,0x7dbd4d)
            block(3,6,5,1,0xa9dc6a)
            switch size {
            case 4:
                block(7,4,1,2,color.0)
            case 3:
                block(6,3,3,3,color.0)
                block(7,2,1,3,color.1)
            case 2:
                block(4,3,7,3,color.0)
                block(6,1,3,5,color.1)
                block(7,3,1,2,0xffd34d)
            default:
                // The fullest bloom spreads two more petals and catches the light.
                if size == 0 {
                    block(1,3,13,2,color.0)
                    for (x,y) in [(1,0),(13,1),(11,0)] { block(x,y,1,1,0xffd34d) }
                }
                block(3,2,9,4,color.0)
                block(5,0,5,6,color.1)
                block(6,4,3,2,0xffd34d)
            }
        }.frame(width:CGFloat(15*pixel),height:CGFloat(9*pixel)).accessibilityHidden(true)
    }
}
