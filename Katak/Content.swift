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
    private var quick:Animation? { reduced ? nil : .easeOut(duration:0.2) }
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
                welcome.padding(.horizontal,16).padding(.top,8).padding(.bottom,16)
            } else {
                panel
                    .padding(.horizontal,16)
                    .padding(.top,Pond.sceneHeight-4)
                    // Leave room for the water to dither away above a list, or to run to the window's edge.
                    .padding(.bottom,listed ? 54 : 16)
                    .background(alignment:.top) {
                        GeometryReader { Pond(store:store,height:$0.size.height,fade:listed) }
                    }
            }
            if listed { VStack(spacing:0) { upNext }.padding(.bottom,16) }
        }
        .frame(width:Pond.width)
        .fixedSize()
        .tint(TaskField.label)
        .background(Color(nsColor:.textBackgroundColor))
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
    private var panel: some View {
        VStack(alignment:.leading,spacing:12) {
            if let stage = store.playing {
                HStack {
                    heading(store.preview == nil ? "Task complete" : "Preview · " + Art.names[stage])
                    Spacer()
                    Button("Skip") { store.stop() }.keyboardShortcut(.cancelAction)
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large).tint(nil)
                }
            } else if store.done {
                HStack(spacing:16) {
                    let title = store.data.history.first?.task.title ?? ""
                    // The state is the headline here. The finished task steps back to a detail line.
                    VStack(alignment:.leading,spacing:6) {
                        heading("Done for today")
                        note(title).lineLimit(2).help(title)
                    }
                    .frame(maxWidth:.infinity,alignment:.leading)
                    Button("Undo") { if store.commit({ $0.undo(Date()) }) { store.wilt() } }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large).tint(nil)
                }
            } else if let task = store.data.active {
                HStack(spacing:16) {
                    titled("Today’s frog",task.title,lines:3)
                        .contentShape(Rectangle())
                        .contextMenu { options(task) }
                    primary("Eat the Frog") { store.play() }
                        .onHover { inside in if inside { store.flinch() } }
                }
            } else {
                VStack(alignment:.leading,spacing:6) {
                    heading("Choose today’s frog")
                    note("Pick the one you’d most like to avoid.")
                }
            }
        }
        // A 12-point gap under a 28-point corner leaves the primary button a 16-point concentric corner.
        .padding(.leading,16).padding([.vertical,.trailing],12)
        .frame(maxWidth:.infinity,alignment:.leading)
        .containerShape(.rect(cornerRadius:28))
        .background(Color(nsColor:.textBackgroundColor),in:.rect(cornerRadius:28))
        .overlay { RoundedRectangle(cornerRadius:28).strokeBorder(.primary.opacity(0.08)) }
        .shadow(color:.black.opacity(0.1),radius:2,y:1)
        .shadow(color:.black.opacity(0.18),radius:14,y:8)
    }
    // The dither covers sixteen art rows of open water below the scene.
    private static let shore = CGFloat(16*Pond.pixel)
    /// The first-run form, set straight on the window background.
    private var welcome: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("What are you putting off?").font(Scale.title).accessibilityAddTraits(.isHeader)
                .padding(.leading,16)
            VStack(spacing:0) { ForEach(drafts.indices,id:\.self) { field($0) } }
                .onAppear { draft = 0 }
            HStack(spacing:16) {
                note("Next, you’ll pick the one you dread most.").frame(maxWidth:.infinity,alignment:.leading)
                    .padding(.leading,16)
                primary("Pick a Frog",action:submit)
            }
        }
    }
    /// A small label over the task it describes.
    private func titled(_ label:String,_ title:String,lines:Int) -> some View {
        VStack(alignment:.leading,spacing:3) {
            eyebrow(label,TaskField.label)
            Text(title).font(Scale.title).lineLimit(lines).help(title).accessibilityAddTraits(.isHeader)
                .contentTransition(.opacity).animation(quick,value:title)
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .accessibilityElement(children:.combine)
    }
    /// The small tracked caps used over a title and over the queue.
    private func eyebrow(_ text:String,_ color:Color) -> some View {
        Text(text.uppercased()).font(Scale.label).tracking(0.7).foregroundStyle(color)
    }
    private func note(_ text:String) -> some View {
        Text(text).font(Scale.detail).foregroundStyle(Ink.note)
    }
    private func field(_ index:Int) -> some View {
        let examples = ["Reply to the landlord","Book the dentist","Finish the slides"]
        return TaskField(label:"Task \(index+1)",prompt:examples[index],text:$drafts[index])
            .focused($draft,equals:index)
            .background(TaskField.accent.opacity(draft == index ? 0.1 : 0),in:.rect(cornerRadius:14))
            .contentShape(Rectangle())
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
        withAnimation(reduced ? nil : .easeOut(duration:0.2)) { composing = true;store.expanded = true }
        composer = true
    }
    private func close() {
        guard composing else { return }
        fresh = ""
        withAnimation(reduced ? nil : .easeOut(duration:0.2)) { composing = false }
    }
    /// Return adds the task and keeps the row open for another. Return on an empty row closes it.
    private func add(_ list:ScrollViewProxy) {
        guard !fresh.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { close();return }
        guard withAnimation(quick,{ store.commit({ $0.add([fresh],at:Date()) }) }) else { return }
        fresh = ""
        composer = true
        if let added = store.data.queue.last?.id {
            withAnimation(reduced ? nil : .easeOut(duration:0.2)) { list.scrollTo(added,anchor:.bottom) }
        }
    }
    private func newTask(_ list:ScrollViewProxy) -> some View {
        HStack(spacing:0) {
            TaskField(label:"New task",prompt:"New task",text:$fresh)
                .focused($composer)
                .onSubmit { add(list) }
                .onExitCommand { close() }
                // Line the text up with the task names in the rows below.
                .padding(.leading,-4)
            Text("Return to add").font(Scale.detail).foregroundStyle(Ink.note).padding(.trailing,14)
                .opacity(fresh.isEmpty ? 0 : 1).accessibilityHidden(true)
        }
        .background(TaskField.accent.opacity(0.1),in:.rect(cornerRadius:14))
        .contentShape(Rectangle())
        .onTapGesture { composer = true }
        .onAppear { composer = true }
        // Clicking away from an empty row puts it away. Text in progress stays.
        .onChange(of:composer) { _,focused in
            if !focused && fresh.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { close() }
        }
        .padding(.horizontal,16)
    }
    private func heading(_ text:String) -> some View {
        HStack(spacing:10) {
            Flower(index:0)
            Text(text).font(Scale.title).accessibilityAddTraits(.isHeader)
        }
    }
    private func primary(_ title:String,action:@escaping ()->Void) -> some View {
        Button(title,action:action)
        // Return belongs to the new-task row while it is open, so it can never eat the frog by accident.
        .keyboardShortcut(composing ? nil : .defaultAction)
        // Corners follow the card's container shape, inset by its padding.
        .buttonStyle(Gloss(shape:ConcentricRectangle(corners:.concentric,isUniform:true)))
        .fixedSize()
    }
    @ViewBuilder private var upNext: some View {
        if !choosing {
            Button {
                withAnimation(reduced ? nil : .easeOut(duration:0.2)) { store.expanded.toggle() }
            } label: {
                HStack(spacing:8) {
                    eyebrow("Up Next · \(queue.count)",Ink.note)
                        .contentTransition(.numericText()).animation(quick,value:queue.count)
                    Spacer()
                    Image(systemName:"chevron.down").font(Scale.detail).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(store.expanded ? 180 : 0))
                }.frame(height:40).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.horizontal,32)
            .accessibilityLabel("Up Next, \(queue.count)")
        }
        ScrollViewReader { list in
            VStack(spacing:0) {
                if composing { newTask(list) }
                if (choosing || store.expanded) && !queue.isEmpty {
                    // Up to five rows sit at their own height, so a long title can wrap while choosing.
                    let rows = VStack(spacing:0) {
                        ForEach(queue) { row($0).id($0.id).transition(reduced ? .identity : .opacity.combined(with:.offset(y:-8))) }
                    }
                    Group {
                        if queue.count <= 5 { rows } else { ScrollView { rows }.frame(height:5*44) }
                    }
                    .padding(.horizontal,16)
                }
            }
        }
    }
    private func row(_ task:Todo) -> some View {
        // Reveal the controls on hover. Choosing is the only next step on a new day, so keep that label visible.
        let shown = hovered == task.id
        return HStack(spacing:0) {
            Button {
                if store.done { store.edit = task }
                else {
                    if store.commit({ $0.choose(task.id,at:Date()) }) { store.hop() }
                    store.expanded = false
                }
            } label: {
                HStack(spacing:12) {
                    // The row's frog perks up under the pointer.
                    Image(decorative:Art.tile("idle0",0),scale:1).interpolation(.none)
                        .offset(y:shown ? -2 : 0)
                        .animation(reduced ? nil : .spring(duration:0.25,bounce:0.6),value:shown)
                    // Choosing is when the whole title matters, so give it a second line.
                    Text(task.title).font(Scale.body).lineLimit(choosing ? 2 : 1).multilineTextAlignment(.leading)
                        .padding(.vertical,choosing ? 6 : 0)
                    Spacer()
                    if !store.done {
                        Text(choosing ? "Choose" : "Switch").font(Scale.detail.weight(.medium)).foregroundStyle(.tint)
                            .opacity(shown || choosing ? 1 : 0)
                            .offset(x:shown || choosing ? 0 : 6)
                            .animation(reduced ? nil : .easeOut(duration:0.15),value:shown)
                    }
                }.frame(minHeight:44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(task.title)
            .accessibilityLabel(store.done ? "Edit \(task.title)" : "\(choosing ? "Choose" : "Switch to") \(task.title)")
            .accessibilityActions { options(task) }
            Menu { options(task) } label: { Image(systemName:"ellipsis").frame(width:44,height:44).contentShape(Rectangle()) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Task options")
                .opacity(shown ? 1 : 0)
        }
        .padding(.leading,16)
        .frame(minHeight:44)
        .background(.quaternary.opacity(shown ? 0.6 : 0),in:.rect(cornerRadius:14))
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

/// A short sideways shake that ends where it began. Each whole step of the value is one shake.
struct Shake: GeometryEffect {
    var animatableData:CGFloat
    func effectValue(size:CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX:6*sin(animatableData * .pi*4),y:0))
    }
}

/// The four text sizes. Every label in the app uses one of these.
enum Scale {
    static let title = Font.system(size:22,weight:.bold)
    static let body = Font.system(size:16)
    static let detail = Font.system(size:13)
    static let label = Font.system(size:12,weight:.semibold)
}

/// The two quieter text colors: notes and metadata, then placeholders.
enum Ink {
    static let note = Color.primary.opacity(0.62)
    static let hint = Color.primary.opacity(0.36)
}

/// The glossy mint button for the one loud action on the card. It darkens and settles while held.
struct Gloss<Outline:Shape>: ButtonStyle {
    /// A capsule by default. The card passes a shape concentric with its own corners.
    var shape:Outline
    /// Sized to sit beside a large system button, as in the editor.
    var compact = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration) -> some View {
        let pressed = configuration.isPressed
        let deep = Color(red:0.13,green:0.50,blue:0.36)
        let fill = pressed
            ? [Color(red:0.33,green:0.78,blue:0.58),Color(red:0.27,green:0.70,blue:0.51)]
            : [Color(red:0.53,green:0.94,blue:0.75),Color(red:0.31,green:0.79,blue:0.58)]
        return configuration.label
            .font((compact ? Scale.detail : Scale.body).weight(.semibold)).foregroundStyle(Color(red:0.11,green:0.13,blue:0.22))
            .padding(.horizontal,compact ? 16 : 24).frame(height:compact ? 28 : 40)
            .background(LinearGradient(colors:fill,startPoint:.top,endPoint:.bottom),in:shape)
            // A concentric shape can’t be inset, so each border is stroked at double width and clipped to its inner half.
            .overlay { shape.stroke(LinearGradient(colors:[.white.opacity(pressed ? 0.15 : 0.6),.white.opacity(0)],startPoint:.top,endPoint:.center),lineWidth:2).clipShape(shape) }
            .overlay { shape.stroke(deep.opacity(0.35),lineWidth:1).clipShape(shape) }
            .shadow(color:deep.opacity(pressed ? 0.2 : 0.4),radius:pressed ? 2 : (compact ? 4 : 7),y:pressed ? 1 : (compact ? 2 : 4))
            .shadow(color:.black.opacity(0.15),radius:0.5,y:0.5)
            .scaleEffect(pressed ? 0.98 : 1)
            .opacity(enabled ? 1 : 0.5)
            .contentShape(shape)
            .animation(reduced ? nil : .easeOut(duration:0.08),value:pressed)
    }
}
extension Gloss where Outline == Capsule {
    init(compact:Bool = false) { self.init(shape:Capsule(),compact:compact) }
}

/// A task name beside a lily pad. A frog hops on once there is text. The caller owns focus.
struct TaskField: View {
    // Deep enough to show on white, bright enough to show on dark.
    static let accent = Color(nsColor:NSColor(name:nil) { $0.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        ? NSColor(srgbRed:0.39,green:0.86,blue:0.65,alpha:1) : NSColor(srgbRed:0.12,green:0.56,blue:0.40,alpha:1) })
    // Small label text: darker than the accent so it stays readable on white.
    static let label = Color(nsColor:NSColor(name:nil) { $0.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        ? NSColor(srgbRed:0.39,green:0.86,blue:0.65,alpha:1) : NSColor(srgbRed:0.09,green:0.41,blue:0.29,alpha:1) })
    let label:String
    let prompt:String
    @Binding var text:String
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let filled = !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        HStack(spacing:12) {
            ZStack(alignment:.bottom) {
                // An empty pad floats mid-row, then dips under the frog.
                LilyPad().offset(y:filled ? 0 : -11)
                if filled {
                    Image(decorative:Art.tile("idle0",0),scale:1).interpolation(.none).padding(.bottom,5)
                        .transition(reduced ? .identity : .offset(y:-10).combined(with:.opacity))
                }
            }
            .frame(width:30,height:34,alignment:.bottom)
            .animation(reduced ? nil : .spring(duration:0.3,bounce:0.45),value:filled)
            .accessibilityHidden(true)
            // The prompt needs a plain color: hierarchical styles draw it as solid text.
            TextField(label,text:$text,prompt:Text(prompt).foregroundStyle(Ink.hint))
                .labelsHidden().textFieldStyle(.plain).font(Scale.body).tint(Self.accent)
                .accessibilityLabel(label)
        }
        .padding(.horizontal,14).frame(height:44)
    }
}

extension View {
    /// The raised card behind one or more task fields.
    func fieldCard() -> some View {
        background(Color(nsColor:.textBackgroundColor)).clipShape(.rect(cornerRadius:14))
            .shadow(color:.black.opacity(0.12),radius:3,y:1)
    }
}

struct LilyPad: View {
    var body: some View {
        Canvas { c,_ in
            // Two points per art pixel, to match the small frog that sits on it.
            func block(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ color:Color) {
                c.fill(Path(CGRect(x:x*2,y:y*2,width:w*2,height:h*2)),with:.color(color))
            }
            let leaf = Color(red:0.49,green:0.74,blue:0.30)
            block(1,2,11,2,Color(red:0.14,green:0.36,blue:0.29))
            block(0,1,13,2,leaf)
            block(2,0,9,1,leaf)
            block(2,1,5,1,Color(red:0.66,green:0.86,blue:0.42))
        }.frame(width:26,height:8)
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
        VStack(alignment:.leading,spacing:16) {
            Text("Edit Task").font(Scale.title)
            TaskField(label:"Task name",prompt:"Task name",text:$title)
                .focused($focused)
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                .fieldCard()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    .buttonStyle(.bordered)
                Button {
                    if store.commit({ d in
                        if let i=d.queue.firstIndex(where:{$0.id==task.id}) { d.queue[i].title = clean }
                    }) { dismiss() }
                } label: { Text("Save") }
                .disabled(clean.isEmpty).keyboardShortcut(.defaultAction)
                .buttonStyle(Gloss(compact:true))
            }
            .buttonBorderShape(.capsule).controlSize(.large)
        }.padding(24).frame(width:400).onAppear { title=task.title;focused=true }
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
    // The pond at two art pixels to the point, so the sheet is one scene wide.
    private static let width = CGFloat(208*2)
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            art.frame(width:Self.width,height:96*2).clipped().accessibilityHidden(true)
            VStack(alignment:.leading,spacing:8) {
                Text(Self.steps[step].0).font(Scale.title).accessibilityAddTraits(.isHeader)
                Text(Self.steps[step].1).font(Scale.body).foregroundStyle(Ink.note).fixedSize(horizontal:false,vertical:true)
            }
            .padding(.horizontal,24).padding(.top,20)
            // Tall enough for the longest step, so the buttons never move.
            .frame(height:124,alignment:.topLeading)
            HStack(spacing:8) {
                HStack(spacing:6) {
                    ForEach(Self.steps.indices,id:\.self) { i in
                        Circle().fill(.primary.opacity(i == step ? 0.85 : 0.2)).frame(width:7,height:7)
                    }
                }
                .accessibilityElement().accessibilityLabel("Step \(step+1) of \(Self.steps.count)")
                Spacer()
                if step == 0 {
                    Button("Skip") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.bordered)
                } else {
                    Button("Back") { step -= 1 }.buttonStyle(.bordered)
                }
                Button(step == Self.steps.count-1 ? "Get Started" : "Next") {
                    if step == Self.steps.count-1 { dismiss() } else { step += 1 }
                }
                .keyboardShortcut(.defaultAction).buttonStyle(Gloss(compact:true))
            }
            .buttonBorderShape(.capsule).controlSize(.large)
            .padding(.horizontal,24).padding(.bottom,24)
        }
        .frame(width:Self.width)
    }
    @ViewBuilder private var art: some View {
        if step == 0 {
            VStack(spacing:8) {
                ForEach(["Reply to the landlord","Book the dentist","Finish the slides"],id:\.self) { title in
                    HStack(spacing:12) {
                        ZStack(alignment:.bottom) {
                            LilyPad()
                            Image(decorative:Art.tile("idle0",0),scale:1).interpolation(.none).padding(.bottom,5)
                        }.frame(width:30,height:34,alignment:.bottom)
                        Text(title).font(Scale.body)
                        Spacer()
                    }
                    .padding(.horizontal,14).frame(width:280,height:44).fieldCard()
                }
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity).background(TaskField.accent.opacity(0.14))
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
        VStack(spacing:12) {
            HStack {
                Text("Pond History").font(Scale.title).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(Gloss(compact:true))
            }
            if store.data.history.isEmpty {
                ContentUnavailableView {
                    Label { Text("No blooms yet") } icon: {
                        LilyPad().scaleEffect(3).frame(width:78,height:24).padding(.bottom,8)
                    }
                } description: { Text("Finish today’s frog to grow your first flower.") }
            } else {
                List(Array(store.data.history.enumerated()),id:\.element.id) { index,bloom in
                    HStack(spacing:12) {
                        Flower(index:bloom.stage,size:bloom.growth)
                            .scaleEffect(visible ? 1 : 0.4,anchor:.bottom)
                        VStack(alignment:.leading,spacing:2) {
                            Text(bloom.task.title).font(Scale.body)
                            Text(Self.detail(bloom)).font(Scale.detail).foregroundStyle(Ink.note)
                        }
                    }
                    .padding(.vertical,2)
                    .opacity(visible ? 1 : 0)
                    .animation(.spring(duration:0.35,bounce:0.4).delay(Double(min(index,10))*0.04),value:shown)
                }
            }
        }.padding(20).frame(width:480,height:390).onAppear { shown = true }
    }
    /// "24 Dec · Tiny frog". The year appears only for earlier years, and bosses already carry their own name.
    private static func detail(_ bloom:Bloom) -> String {
        let thisYear = Calendar.current.isDate(bloom.date,equalTo:Date(),toGranularity:.year)
        let day = bloom.date.formatted(thisYear ? .dateTime.day().month(.abbreviated) : .dateTime.day().month(.abbreviated).year())
        return day+" · "+Art.names[bloom.stage]+(bloom.stage < 5 ? " frog" : "")
    }
}
