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
    private var queue:[Todo] { store.data.queue.filter { $0.id != store.data.selected } }
    private var choosing:Bool { !store.done && store.data.active == nil }
    // The first-run form has its own fields, so the new-task row is not needed there.
    private var firstRun:Bool { !store.done && store.data.active == nil && queue.isEmpty }
    private var welcoming:Bool { store.playing == nil && firstRun }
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
        .background(Color(nsColor:.textBackgroundColor))
        .ignoresSafeArea(.container,edges:.top)
        // The pond runs under the title bar, so do not let its height be added below the content.
        // Only ever grow the measurement: following it down during an animated resize loops the window layout and crashes.
        .padding(.bottom,-titleBar)
        .background { GeometryReader { proxy in Color.clear.onChange(of:proxy.safeAreaInsets.top,initial:true) { _,inset in titleBar = max(titleBar,inset) } } }
        .toolbar {
            ToolbarSpacer(.flexible,placement:.primaryAction)
            ToolbarItem(placement:.primaryAction) {
                Button("New Task",systemImage:"plus") { store.newTask += 1 }.help("New Task")
            }
            ToolbarSpacer(.fixed,placement:.primaryAction)
            ToolbarItemGroup(placement:.primaryAction) {
                Button("Pond History",systemImage:"clock") { store.showHistory = true }.help("Pond History")
                Menu("More",systemImage:"ellipsis") {
                    if let active = store.data.active { options(active);Divider() }
                    Menu("Preview Endings") {
                        ForEach(Art.names.indices,id:\.self) { i in
                            if i == 5 { Divider() }
                            Button(Art.names[i]) { store.play(i) }
                        }
                    }
                }.menuIndicator(.hidden)
            }
        }
        .sheet(item:$store.edit) { task in Editor(store:store,task:task) }
        .sheet(isPresented:$store.showHistory) { History(store:store) }
        .confirmationDialog("Delete this task?",isPresented:Binding(get:{ removing != nil },set:{ if !$0 { removing=nil } }),presenting:removing) { task in
            Button("Delete",role:.destructive) {
                store.commit { d in
                    d.queue.removeAll { $0.id == task.id }
                    if d.selected == task.id { d.selected = nil }
                }
            }
        } message: { task in Text(task.title) }
        .alert("Couldn’t save changes",isPresented:Binding(get:{store.error != nil},set:{_ in store.error=nil})) {
            Button("OK") { store.error=nil }
        } message: { Text(store.error ?? "") }
        .onChange(of:store.newTask) { compose() }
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
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large)
                }
            } else if store.done {
                HStack(spacing:16) {
                    let title = store.data.history.first?.task.title ?? ""
                    titled("Done for today",title,lines:2)
                    Button("Undo") { store.commit { $0.undo(Date()) } }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large)
                }
            } else if let task = store.data.active {
                HStack(spacing:16) {
                    titled("Today’s frog",task.title,lines:3)
                        .contentShape(Rectangle())
                        .contextMenu { options(task) }
                    primary("Eat the Frog") { store.play() }
                }
            } else {
                VStack(alignment:.leading,spacing:6) {
                    heading("Choose today’s frog")
                    note("Pick the one you’d most like to avoid.")
                }
            }
        }
        .padding(.vertical,16).padding(.leading,24).padding(.trailing,16)
        .frame(maxWidth:.infinity,alignment:.leading)
        .background(Color(nsColor:.textBackgroundColor),in:.rect(cornerRadius:24))
        .overlay { RoundedRectangle(cornerRadius:24).strokeBorder(.primary.opacity(0.08)) }
        .shadow(color:.black.opacity(0.1),radius:2,y:1)
        .shadow(color:.black.opacity(0.18),radius:14,y:8)
    }
    // The dither covers sixteen art rows of open water below the scene.
    private static let shore = CGFloat(16*Pond.pixel)
    /// The first-run form, set straight on the window background.
    private var welcome: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("What’s on your mind today?").font(.system(size:22,weight:.bold)).accessibilityAddTraits(.isHeader)
                .padding(.leading,14)
            VStack(spacing:0) { ForEach(drafts.indices,id:\.self) { field($0) } }
                .onAppear { draft = 0 }
            HStack(spacing:16) {
                note("Next, you’ll pick the one to do first.").frame(maxWidth:.infinity,alignment:.leading)
                    .padding(.leading,14)
                primary("Pick a Frog",action:submit)
            }
        }
    }
    /// A small label over the task it describes.
    private func titled(_ label:String,_ title:String,lines:Int) -> some View {
        VStack(alignment:.leading,spacing:3) {
            Text(label.uppercased()).font(.system(size:12,weight:.semibold)).tracking(0.7).foregroundStyle(TaskField.label)
            Text(title).font(.system(size:22,weight:.bold)).lineLimit(lines).help(title).accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .accessibilityElement(children:.combine)
    }
    private func note(_ text:String) -> some View {
        Text(text).font(.system(size:14)).opacity(0.8)
    }
    private func field(_ index:Int) -> some View {
        let examples = ["Reply to the landlord","Book the dentist","Finish the slides"]
        return TaskField(label:"Task \(index+1)",prompt:examples[index],text:$drafts[index])
            .focused($draft,equals:index)
            .background(TaskField.accent.opacity(draft == index ? 0.1 : 0),in:.rect(cornerRadius:14))
            .contentShape(Rectangle())
            .onTapGesture { draft = index }
    }
    private func submit() {
        guard drafts.contains(where:{ !$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }) else { draft = 0;return }
        if store.commit({ $0.add(drafts,at:Date()) }) { drafts = ["","",""] }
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
        guard store.commit({ $0.add([fresh],at:Date()) }) else { return }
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
            Text("Return to add").font(.system(size:13)).foregroundStyle(.secondary).padding(.trailing,14)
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
            Text(text).font(.system(size:22,weight:.bold)).accessibilityAddTraits(.isHeader)
        }
    }
    private func primary(_ title:String,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Text(title).fontWeight(.semibold).foregroundStyle(Color(red:0.11,green:0.13,blue:0.22)).padding(.horizontal,8)
        }
        // Return belongs to the new-task row while it is open, so it can never eat the frog by accident.
        .keyboardShortcut(composing ? nil : .defaultAction)
        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.extraLarge)
        .tint(Color(red:0.39,green:0.86,blue:0.65))
        .fixedSize()
    }
    @ViewBuilder private var upNext: some View {
        if !choosing {
            Button {
                withAnimation(reduced ? nil : .easeOut(duration:0.2)) { store.expanded.toggle() }
            } label: {
                HStack(spacing:8) {
                    Text("Up Next").fontWeight(.semibold)
                    Text("\(queue.count)").foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName:store.expanded ? "chevron.up" : "chevron.down").foregroundStyle(.secondary)
                }.font(.system(size:16)).frame(height:40).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.horizontal,32)
        }
        ScrollViewReader { list in
            VStack(spacing:0) {
                if composing { newTask(list) }
                if (choosing || store.expanded) && !queue.isEmpty {
                    ScrollView {
                        VStack(spacing:0) { ForEach(queue) { row($0).id($0.id) } }
                    }
                    .frame(height:CGFloat(min(5,queue.count))*44)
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
                    store.commit { $0.choose(task.id,at:Date()) }
                    store.expanded = false
                }
            } label: {
                HStack(spacing:12) {
                    Image(decorative:Art.tile("idle0",0),scale:1).interpolation(.none)
                    Text(task.title).font(.system(size:16)).lineLimit(1)
                    Spacer()
                    if !store.done {
                        Text(choosing ? "Choose" : "Switch").fontWeight(.medium).foregroundStyle(.tint)
                            .opacity(shown || choosing ? 1 : 0)
                    }
                }.frame(maxHeight:.infinity).contentShape(Rectangle())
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
        .frame(height:44)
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
            TextField(label,text:$text,prompt:Text(prompt).foregroundStyle(Color.primary.opacity(0.5)))
                .labelsHidden().textFieldStyle(.plain).font(.system(size:16)).tint(Self.accent)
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
            Text("Edit Task").font(.system(size:22,weight:.bold))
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
                } label: {
                    Text("Save").fontWeight(.semibold).foregroundStyle(Color(red:0.11,green:0.13,blue:0.22)).padding(.horizontal,4)
                }
                .disabled(clean.isEmpty).keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent).tint(Color(red:0.39,green:0.86,blue:0.65))
            }
            .buttonBorderShape(.capsule).controlSize(.large)
        }.padding(24).frame(width:400).onAppear { title=task.title;focused=true }
    }
}

struct History: View {
    var store:Store
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack {
            HStack {
                Text("Pond History").font(.title.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            if store.data.history.isEmpty {
                ContentUnavailableView("No blooms yet",systemImage:"leaf",description:Text("Finish today’s frog to grow your first flower."))
            } else {
                List(store.data.history) { bloom in
                    HStack {
                        Flower(index:bloom.stage)
                        VStack(alignment:.leading) {
                            Text(bloom.task.title).font(.headline)
                            Text(bloom.date.formatted(date:.abbreviated,time:.shortened)+"  ·  "+Art.names[bloom.stage]).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }.padding(20).frame(width:480,height:390)
    }
}
