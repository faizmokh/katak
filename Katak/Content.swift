import SwiftUI

struct Content: View {
    @Bindable var store:Store
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var removing:Todo?
    @State private var hovered:UUID?
    @State private var titleBar:CGFloat = 0
    @State private var drafts = ["","",""]
    @FocusState private var draft:Int?
    @State private var composing = false
    @State private var fresh = ""
    @FocusState private var composer:Bool
    @AppStorage("introSeen") private var introSeen = false
    @State private var shakes = 0
    private var quick:Animation? { reduced ? nil : Motion.quick }
    private var queue:[Todo] { store.data.queue.filter { $0.id != store.data.selected } }
    private var choosing:Bool { !store.done && store.data.active == nil }
    // The first-run form has its own fields, so the new-task row is not needed there.
    private var firstRun:Bool { !store.done && store.data.active == nil && queue.isEmpty }
    private var welcoming:Bool { store.playing == nil && firstRun }
    /// Previews fill the More menu in debug builds. Release builds only offer the active task's options.
    private var moreEmpty:Bool {
        #if DEBUG
        false
        #else
        store.data.active == nil
        #endif
    }
    private var listed:Bool { store.playing == nil && (!queue.isEmpty || composing) }
    var body: some View {
        VStack(spacing:0) {
            if welcoming {
                // First run has no card: the water dithers away and the form sits on the page.
                Pond(store:store,height:Pond.sceneHeight+Self.shore,fade:true)
                welcome.padding(.horizontal,Space.l).padding(.top,Space.s).padding(.bottom,Space.l)
            } else {
                panel
                    .padding(.horizontal,Space.l)
                    .padding(.top,Pond.sceneHeight-4)
                    // Leave room for the water to dither away above a list, or to run to the window's edge.
                    .padding(.bottom,listed ? 54 : Space.l)
                    .background(alignment:.top) {
                        GeometryReader { Pond(store:store,height:$0.size.height,fade:listed) }
                    }
            }
            if listed { VStack(spacing:0) { upNext }.padding(.horizontal,Space.l).padding(.bottom,Space.l) }
        }
        .frame(width:Pond.width)
        .fixedSize()
        .tint(Palette.mint)
        .background(Palette.surface)
        .ignoresSafeArea(.container,edges:.top)
        // The pond runs under the title bar, so do not let its height be added below the content.
        // Only ever grow the measurement: following it down during an animated resize loops the window layout and crashes.
        .padding(.bottom,-titleBar)
        .background { GeometryReader { proxy in Color.clear.onChange(of:proxy.safeAreaInsets.top,initial:true) { _,inset in titleBar = max(titleBar,inset) } } }
        .toolbar {
            ToolbarSpacer(.flexible,placement:.primaryAction)
            ToolbarItem(placement:.primaryAction) {
                Button("New Task",systemImage:"plus") { store.newTask = true }.help("New Task")
            }
            ToolbarSpacer(.fixed,placement:.primaryAction)
            ToolbarItemGroup(placement:.primaryAction) {
                Button("Pond History",systemImage:"clock") { store.showHistory = true }.help("Pond History")
                Menu("More",systemImage:"ellipsis") {
                    if let active = store.data.active { options(active) }
                    #if DEBUG
                    if store.data.active != nil { Divider() }
                    Menu("Preview Idle Animations") {
                        ForEach(Art.Idle.allCases, id:\.self) { motion in
                            Button(motion.rawValue) { store.previewIdle(motion) }
                        }
                    }.disabled(reduced || store.playing != nil)
                    Menu("Preview Dock Animations") {
                        ForEach(Art.DockAct.allCases, id:\.self) { act in
                            Button(act.rawValue) { store.previewDock(act) }
                        }
                    }.disabled(reduced || store.playing != nil || store.done || store.stage >= 5)
                    Menu("Preview Endings") {
                        ForEach(Art.names.indices,id:\.self) { i in
                            if i == 5 { Divider() }
                            Button(Art.names[i]) { store.play(i) }
                        }
                    }
                    #endif
                }
                .menuIndicator(.hidden)
                .disabled(moreEmpty)
            }
        }
        .sheet(item:$store.edit) { task in Editor(store:store,task:task) }
        .sheet(isPresented:$store.showHistory) { History(store:store) }
        .sheet(isPresented:$store.showIntro,onDismiss:{ introSeen = true }) { Intro() }
        // The intro is for an empty pond. Anyone with tasks or blooms already knows the routine.
        .onAppear {
            if !store.data.queue.isEmpty || !store.data.history.isEmpty { introSeen = true }
            else if !introSeen && store.error == nil { store.showIntro = true }
        }
        .confirmationDialog("Delete this task?",isPresented:Binding(get:{ removing != nil },set:{ if !$0 { removing=nil } }),presenting:removing) { task in
            Button("Delete",role:.destructive) {
                _ = withAnimation(quick) {
                    store.commit { d in
                        d.queue.removeAll { $0.id == task.id }
                        if d.selected == task.id { d.selected = nil }
                    }
                }
            }
        } message: { task in Text(task.title) }
        .alert("Couldn’t save changes",isPresented:Binding(get:{store.error != nil},set:{_ in store.error=nil})) {
            Button("OK") { store.error=nil }
        } message: { Text(store.error ?? "") }
        .onChange(of:store.newTask,initial:true) { _,asked in
            guard asked else { return }
            store.newTask = false
            compose()
        }
        .onChange(of:store.playing) { _,stage in if stage != nil { close() } }
        .onChange(of:reduced,initial:true) { _,value in store.reduced = value;store.refresh() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in store.refresh() }
    }
    // The solid card over the water: today's frog, or whatever stands in for it.
    @ViewBuilder private var panel: some View {
        if let stage = store.playing {
            let ending = store.preview == nil
            DayCard(title:ending ? "Eating the frog" : "Preview · "+Art.names[stage],
                    detail:ending ? store.data.history.first?.task.title ?? "" : "Nothing is saved.") {
                Frog(look:store.look,scale:1.5)
            } action: {
                Button("Skip") { store.stop() }.keyboardShortcut(.cancelAction).buttonStyle(Soft())
            }
        } else if store.done {
            let bloom = store.data.history.first
            DayCard(title:"Done for today",detail:bloom?.task.title ?? "") {
                if let bloom { FlowerTile(bloom:bloom,size:CGSize(width:48,height:44)) }
            } action: {
                Button("Undo") { if store.commit({ $0.undo(Date()) }) { store.wilt() } }.buttonStyle(Soft())
            }
        } else if let task = store.data.active {
            DayCard(title:task.title,detail:"Today’s frog · "+store.data.growth(store.now)) {
                Frog(look:task.look,scale:1.5)
            } action: {
                primary("Eat the Frog") { store.play() }
                    .onHover { inside in if inside { store.flinch() } }
            }
            .contextMenu { options(task) }
        } else {
            DayCard(title:"Choose today’s frog",detail:"Pick the one you’d most like to avoid.") {
                LilyPad(pixel:3)
            } action: { EmptyView() }
        }
    }
    // The dither covers sixteen art rows of open water below the scene.
    private static let shore = CGFloat(16*Pond.pixel)
    /// The first-run form, set straight on the window background.
    private var welcome: some View {
        VStack(alignment:.leading,spacing:Space.m) {
            Text("What are you putting off?").font(Scale.title).accessibilityAddTraits(.isHeader)
                .padding(.leading,Space.l)
            VStack(spacing:Space.s) { ForEach(drafts.indices,id:\.self) { field($0) } }
                .onAppear { draft = 0 }
            HStack(spacing:Space.l) {
                Note("Next, you’ll pick the one you dread most.").frame(maxWidth:.infinity,alignment:.leading)
                    .padding(.leading,Space.l)
                primary("Pick a Frog",action:submit)
            }
        }
    }
    private func field(_ index:Int) -> some View {
        let examples = ["Reply to the landlord","Book the dentist","Finish the slides"]
        return TaskField(label:"Task \(index+1)",prompt:examples[index],text:$drafts[index],focused:draft == index)
            .focused($draft,equals:index)
            .onTapGesture { draft = index }
            .modifier(Shake(animatableData:index == 0 ? CGFloat(shakes) : 0))
    }
    private func submit() {
        guard drafts.contains(where:{ !$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }) else {
            // Nothing to pick from yet: point back at the first field.
            draft = 0
            withAnimation(reduced ? nil : .linear(duration:0.35)) { shakes += 1 }
            return
        }
        if store.commit({ $0.add(drafts,at:Date()) }) {
            drafts = ["","",""]
            if store.data.active != nil { store.hop() }
        }
    }
    private func compose() {
        guard store.playing == nil else { return }
        if firstRun { draft = drafts.firstIndex { $0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty } ?? 0;return }
        withAnimation(quick) { composing = true;store.expanded = true }
        composer = true
    }
    private func close() {
        guard composing else { return }
        fresh = ""
        withAnimation(quick) { composing = false }
    }
    /// Return adds the task and keeps the row open for another. Return on an empty row closes it.
    private func add(_ list:ScrollViewProxy) {
        guard !fresh.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { close();return }
        guard withAnimation(quick,{ store.commit({ $0.add([fresh],at:Date()) }) }) else { return }
        fresh = ""
        composer = true
        if let added = store.data.queue.last?.id {
            withAnimation(quick) { list.scrollTo(added,anchor:.bottom) }
        }
    }
    private func newTask(_ list:ScrollViewProxy) -> some View {
        TaskField(label:"New task",prompt:"New task",text:$fresh,focused:composer,hint:"Return to add")
            .focused($composer)
            .onSubmit { add(list) }
            .onExitCommand { close() }
            .onTapGesture { composer = true }
            .onAppear { composer = true }
            // Clicking away from an empty row puts it away. Text in progress stays.
            .onChange(of:composer) { _,focused in
                if !focused && fresh.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { close() }
            }
            .padding(.bottom,Space.xs)
    }
    private func primary(_ title:String,action:@escaping ()->Void) -> some View {
        Button(title,action:action)
        // Return belongs to the new-task row while it is open, so it can never eat the frog by accident.
        .keyboardShortcut(composing ? nil : .defaultAction)
        .buttonStyle(Gloss())
        .fixedSize()
    }
    @ViewBuilder private var upNext: some View {
        if choosing {
            // The whole list is on show while choosing, so there is nothing to fold.
            ListHeader(title:"Your tasks",count:queue.count).accessibilityAddTraits(.isHeader)
        } else {
            Button { withAnimation(quick) { store.expanded.toggle() } } label: {
                ListHeader(title:"Up Next",count:queue.count,expanded:store.expanded)
            }.buttonStyle(.plain)
        }
        ScrollViewReader { list in
            VStack(spacing:0) {
                if composing { newTask(list) }
                if (choosing || store.expanded) && !queue.isEmpty {
                    // Up to five rows sit at their own height, so a long title can wrap while choosing.
                    let rows = VStack(spacing:0) {
                        ForEach(queue) { row($0).id($0.id).transition(reduced ? .identity : .opacity.combined(with:.offset(y:-8))) }
                    }
                    if queue.count <= 5 { rows } else { ScrollView { rows }.frame(height:5*rowHeight) }
                }
            }
        }
    }
    private func row(_ task:Todo) -> some View {
        // Reveal the action on hover. Choosing is the only next step on a new day, so keep that label visible.
        let shown = hovered == task.id
        return HStack(spacing:0) {
            Button {
                if store.done { store.edit = task }
                else {
                    if store.commit({ $0.choose(task.id,at:Date()) }) { store.hop() }
                    store.expanded = false
                }
            } label: {
                RowLayout {
                    // The row's frog perks up under the pointer. It is the same frog that lands on the pad.
                    Frog(look:task.look).padding(.bottom,Space.xs)
                        .offset(y:shown ? -2 : 0)
                        .animation(reduced ? nil : Motion.spring,value:shown)
                } words: {
                    // Choosing is when the whole title matters, so give it a second line.
                    Text(task.title).font(Scale.body).lineLimit(choosing ? 2 : 1).multilineTextAlignment(.leading)
                        .padding(.vertical,choosing ? Space.xs : 0)
                    Spacer()
                    if !store.done {
                        // The whole row is the button. This only names what a click does.
                        Text(choosing ? "Choose" : "Switch").font(ButtonSize.regular.font).foregroundStyle(Palette.mint)
                            .padding(.horizontal,Space.m).frame(height:ButtonSize.regular.height).background(Palette.wash,in:.capsule)
                            .opacity(shown || choosing ? 1 : 0)
                            .offset(x:shown || choosing ? 0 : 6)
                            .animation(quick,value:shown)
                    }
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(task.title)
            .accessibilityLabel(store.done ? "Edit \(task.title)" : "\(choosing ? "Choose" : "Switch to") \(task.title)")
            .accessibilityActions { options(task) }
            Menu { options(task) } label: {
                Image(systemName:"ellipsis").foregroundStyle(Palette.note).frame(width:36,height:rowHeight).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Options for \(task.title)")
            .padding(.trailing,Space.s)
        }
        .background(shown ? Palette.hover : .clear,in:.rect(cornerRadius:Corner.row))
        .onHover { inside in
            if inside { hovered = task.id } else if hovered == task.id { hovered = nil }
        }
        .contextMenu { options(task) }
    }
    @ViewBuilder func options(_ task:Todo) -> some View {
        Button("Edit Task…") { store.edit = task }
        Button("Delete Task…",role:.destructive) { removing = task }
    }
}

struct Editor: View {
    var store: Store
    var task: Todo
    @State private var title = ""
    @FocusState private var focused:Bool
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let clean = title.trimmingCharacters(in:.whitespacesAndNewlines)
        SheetLayout(title:"Edit Task",width:.form) {
            PondStrip(hour:store.hour,look:task.look)
        } content: {
            TaskField(label:"Task name",prompt:"Task name",text:$title,focused:focused,look:task.look)
                .focused($focused)
                .onTapGesture { focused = true }
        } actions: {
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(Soft(size:.regular))
            Button("Save") {
                if store.commit({ d in
                    if let i=d.queue.firstIndex(where:{$0.id==task.id}) { d.queue[i].title = clean }
                }) { dismiss() }
            }
            .disabled(clean.isEmpty).keyboardShortcut(.defaultAction).buttonStyle(Gloss(size:.regular))
        }
        .onAppear { title=task.title;focused=true }
    }
}

/// Three steps shown once on an empty pond, and again from the Help menu.
struct Intro: View {
    @Environment(\.dismiss) private var dismiss
    @State private var step:Int
    init(step:Int = 0) { _step = State(initialValue:step) }
    private static let steps = [
        ("List what you’re putting off","Add the tasks you keep avoiding. As many as you like."),
        ("Pick one. That’s today’s frog","Choose the one you dread most and do it first. The rest wait in Up Next."),
        ("Eat it. Done for today","You get a flower, and Katak rests until tomorrow. Then you pick the next frog. One a day, no more.")
    ]
    var body: some View {
        SheetLayout(title:Self.steps[step].0,width:.form) {
            art.frame(height:96*2)
        } content: {
            // Tall enough for the longest step, so the buttons never move.
            Text(Self.steps[step].1).font(Scale.body).foregroundStyle(Palette.note)
                .fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,minHeight:60,alignment:.topLeading)
        } actions: {
            // One button moves on. The dots go back, so there is no row of choices to read.
            HStack(spacing:0) {
                ForEach(Self.steps.indices,id:\.self) { i in
                    Button { step = i } label: {
                        Circle().fill(i == step ? Palette.mint : Palette.edge).frame(width:8,height:8)
                            .frame(width:Space.l,height:ButtonSize.regular.height).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help("Step \(i+1)")
                    .accessibilityLabel("Step \(i+1) of \(Self.steps.count)")
                    .accessibilityAddTraits(i == step ? .isSelected : [])
                }
            }
            // Line the first dot up with the text above, past its wider click area.
            .padding(.leading,-Space.xs)
            Spacer()
            Button(step == Self.steps.count-1 ? "Get Started" : "Next") {
                if step == Self.steps.count-1 { dismiss() } else { step += 1 }
            }
            .keyboardShortcut(.defaultAction).buttonStyle(Gloss(size:.regular))
        }
        .background { shortcuts }
        .accessibilityAction(.escape) { dismiss() }
    }
    /// Escape skips the intro and the arrow keys turn its pages, without a button on show for each.
    private var shortcuts: some View {
        Group {
            Button("Skip") { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Back") { step = max(0,step-1) }.keyboardShortcut(.leftArrow,modifiers:[])
            Button("Forward") { step = min(Self.steps.count-1,step+1) }.keyboardShortcut(.rightArrow,modifiers:[])
        }
        .focusable(false).opacity(0).allowsHitTesting(false).accessibilityHidden(true)
    }
    @ViewBuilder private var art: some View {
        if step == 0 {
            VStack(spacing:Space.s) {
                // Each task brings its own frog.
                ForEach(Array(["Reply to the landlord","Book the dentist","Finish the slides"].enumerated()),id:\.element) { i,title in
                    RowLayout {
                        ZStack(alignment:.bottom) {
                            LilyPad()
                            Frog(look:Art.Look(species:[0,1,4][i],pattern:.plain)).padding(.bottom,5)
                        }
                    } words: {
                        Text(title).font(Scale.body)
                        Spacer()
                    }
                    .frame(width:280).background(Palette.surface,in:.rect(cornerRadius:Corner.row))
                    .overlay { RoundedRectangle(cornerRadius:Corner.row).strokeBorder(Palette.edge) }
                }
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity).background(Palette.wash)
        } else {
            // Midday with the frog waiting, then night with the day's flower in its place.
            let scene = Art.scene(stage:0,hour:step == 1 ? 12 : 21,tick:0,elapsed:nil,done:step == 2)
            Image(decorative:scene,scale:1).interpolation(.none).resizable()
        }
    }
}

struct History: View {
    var store:Store
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var shown = false
    var body: some View {
        // Flowers bloom in one after another the first time the sheet draws.
        let visible = shown || reduced
        let history = store.data.history
        SheetLayout(title:"Pond History",width:.list) {
            PondStrip(hour:store.hour,done:!history.isEmpty)
        } content: {
            Group {
                if history.isEmpty {
                    VStack(spacing:Space.s) {
                        LilyPad(pixel:4).padding(.bottom,Space.m).frame(width:112,height:56,alignment:.bottom)
                            .background(Palette.water,in:.rect(cornerRadius:Corner.row)).padding(.bottom,Space.xs)
                        Text("No blooms yet").font(Scale.body.weight(.semibold))
                        Note("Finish today’s frog to grow your first flower.")
                    }
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing:0) {
                            ForEach(Array(history.enumerated()),id:\.element.id) { index,bloom in
                                HStack(spacing:Space.m) {
                                    FlowerTile(bloom:bloom).scaleEffect(visible ? 1 : 0.4,anchor:.bottom)
                                    VStack(alignment:.leading,spacing:2) {
                                        Text(bloom.task.title).font(Scale.body).lineLimit(1).help(bloom.task.title)
                                        Note(Self.detail(bloom))
                                    }
                                    Spacer(minLength:0)
                                }
                                .frame(height:52)
                                .accessibilityElement(children:.combine)
                                .opacity(visible ? 1 : 0)
                                .animation(reduced ? nil : Motion.spring.delay(Double(min(index,10))*0.04),value:shown)
                            }
                        }
                    }
                }
            }
            // Three and a half rows: the sheet stays inside the window, and the cut row shows there is more.
            .frame(height:52*3.5)
        } actions: {
            // Closing changes nothing, so this is not the mint button.
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(Soft(size:.regular))
        }
        .onAppear { shown = true }
    }
    /// "24 Dec · Tiny frog". Bosses already carry their own name.
    private static func detail(_ bloom:Bloom) -> String {
        bloom.day+" · "+Art.names[bloom.stage]+(bloom.stage < 5 ? " frog" : "")
    }
}

extension Bloom {
    /// "24 Dec". The year appears only for earlier years.
    var day:String {
        let thisYear = Calendar.current.isDate(date,equalTo:Date(),toGranularity:.year)
        return date.formatted(thisYear ? .dateTime.day().month(.abbreviated) : .dateTime.day().month(.abbreviated).year())
    }
}
