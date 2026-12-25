import SwiftUI

// MARK: Shared values

/// The four text sizes. Every label in the app uses one of these.
enum Scale {
    static let title = Font.system(size:22,weight:.bold)
    static let body = Font.system(size:16)
    static let detail = Font.system(size:13)
    static let label = Font.system(size:12,weight:.semibold)
}

/// The five gaps. Fixed sizes, such as a row's height, are not gaps and live with their component.
enum Space {
    static let xs:CGFloat = 4
    static let s:CGFloat = 8
    static let m:CGFloat = 12
    static let l:CGFloat = 16
    static let xl:CGFloat = 24
}

/// Corner radii. Buttons, badges, and labels are capsules.
enum Corner {
    static let card:CGFloat = 28
    static let row:CGFloat = 14
    static let tile:CGFloat = 10
}

/// Every interface color, light then dark. The pixel art keeps its own colors.
enum Palette {
    static let surface = Color(nsColor:.textBackgroundColor)
    static let ink = Color.primary
    /// Notes, metadata, and placeholders. At least 4.5:1 on the surface and on the wash.
    static let note = adaptive(0x666666,0xA6A6A6)
    static let line = adaptive(0xE3E3E3,0x3A3A3A)
    static let fill = adaptive(0xEAEAEA,0x3B3B3B)
    static let hover = adaptive(0xF1F1F1,0x2B2B2B)
    /// Mint for text and focus: deep enough to read on white, bright enough on dark.
    static let mint = adaptive(0x176949,0x63DBA6)
    /// The pale mint behind fields, badges, and row actions, and the edge that keeps a field visible.
    static let wash = adaptive(0xE6F2ED,0x24382F)
    static let edge = adaptive(0xB9CFC6,0x4B6B5E)
    /// Pond water. Flowers always sit on it, since the cream one disappears on white.
    static let water = Color(hex:0x3F8095)

    private static func adaptive(_ light:Int,_ dark:Int) -> Color {
        Color(nsColor:NSColor(name:nil) { $0.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? NSColor(hex:dark) : NSColor(hex:light) })
    }
}

extension NSColor {
    convenience init(hex:Int) {
        self.init(srgbRed:CGFloat(hex>>16&255)/255,green:CGFloat(hex>>8&255)/255,blue:CGFloat(hex&255)/255,alpha:1)
    }
}
extension Color {
    init(hex:Int) { self.init(nsColor:NSColor(hex:hex)) }
}

/// The two interface motions. Callers pass nil instead when Reduce Motion is on.
enum Motion {
    static let quick = Animation.easeOut(duration:0.2)
    static let spring = Animation.spring(duration:0.3,bounce:0.45)
}

/// The small tracked caps over a list.
struct Eyebrow: View {
    let text:String
    var body: some View {
        Text(text.uppercased()).font(Scale.label).tracking(0.7).foregroundStyle(Palette.note)
    }
}

struct Note: View {
    let text:String
    init(_ text:String) { self.text = text }
    var body: some View { Text(text).font(Scale.detail).foregroundStyle(Palette.note) }
}

// MARK: Buttons

/// Large buttons sit on the card and the first-run form. Regular ones sit in sheets and rows.
enum ButtonSize {
    case large, regular
    var height:CGFloat { self == .large ? 40 : 28 }
    var padding:CGFloat { self == .large ? Space.xl : Space.l }
    var font:Font { (self == .large ? Scale.body : Scale.detail).weight(.semibold) }
}

/// The glossy mint button, for the one action that changes your day. It darkens and settles while held.
struct Gloss: ButtonStyle {
    var size = ButtonSize.large
    func makeBody(configuration:Configuration) -> some View { Face(size:size,configuration:configuration) }

    private struct Face: View {
        let size:ButtonSize
        let configuration:Configuration
        @State private var hovered = false
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduced
        var body: some View {
            let pressed = configuration.isPressed
            let deep = Color(hex:0x21805C)
            let fill = pressed ? [Color(hex:0x54C794),Color(hex:0x45B382)]
                : hovered && enabled ? [Color(hex:0x9AF6CC),Color(hex:0x5FD6A3)]
                : [Color(hex:0x87F0BF),Color(hex:0x4FC994)]
            let large = size == .large
            configuration.label
                .font(size.font).foregroundStyle(Color(hex:0x1C2138))
                .padding(.horizontal,size.padding).frame(height:size.height)
                .background {
                    Capsule().fill(LinearGradient(colors:fill,startPoint:.top,endPoint:.bottom))
                        .shadow(color:deep.opacity(!enabled ? 0 : pressed ? 0.2 : 0.4),radius:pressed ? 2 : large ? 7 : 4,y:pressed ? 1 : large ? 4 : 2)
                }
                .overlay { Capsule().strokeBorder(LinearGradient(colors:[.white.opacity(pressed ? 0.15 : 0.6),.white.opacity(0)],startPoint:.top,endPoint:.center)) }
                .overlay { Capsule().strokeBorder(deep.opacity(0.35),lineWidth:0.5) }
                .scaleEffect(pressed ? 0.98 : 1)
                .opacity(enabled ? 1 : 0.5)
                .contentShape(.capsule).contentShape(.focusEffect,.capsule)
                .onHover { hovered = $0 }
                .animation(reduced ? nil : .easeOut(duration:0.08),value:pressed)
        }
    }
}

/// The gray button for stepping back, closing, or undoing.
struct Soft: ButtonStyle {
    var size = ButtonSize.large
    func makeBody(configuration:Configuration) -> some View { Face(size:size,configuration:configuration) }

    private struct Face: View {
        let size:ButtonSize
        let configuration:Configuration
        @State private var hovered = false
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .font(size.font).foregroundStyle(Palette.ink)
                .padding(.horizontal,size.padding).frame(height:size.height)
                .background(Palette.fill,in:.capsule)
                .overlay { Capsule().fill(.primary.opacity(configuration.isPressed ? 0.12 : hovered && enabled ? 0.05 : 0)) }
                .opacity(enabled ? 1 : 0.5)
                .contentShape(.capsule).contentShape(.focusEffect,.capsule)
                .onHover { hovered = $0 }
        }
    }
}

// MARK: Pixel pictures

struct LilyPad: View {
    /// Points per art pixel. Two matches the small frog that sits on it.
    var pixel = 2
    var body: some View {
        Canvas { c,_ in
            func block(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ hex:Int) {
                c.fill(Path(CGRect(x:x*pixel,y:y*pixel,width:w*pixel,height:h*pixel)),with:.color(Color(hex:hex)))
            }
            block(1,2,11,2,0x245c4a)
            block(0,1,13,2,0x7dbd4d)
            block(2,0,9,1,0x7dbd4d)
            block(2,1,5,1,0xa9dc6a)
        }.frame(width:CGFloat(13*pixel),height:CGFloat(4*pixel)).accessibilityHidden(true)
    }
}

/// The small sitting frog, in its task's own look.
struct Frog: View {
    var look = Art.Look()
    var scale:CGFloat = 1
    var body: some View {
        Image(decorative:Art.tile("idle0",0,look:look),scale:1).interpolation(.none).resizable()
            .frame(width:24*scale,height:26*scale)
    }
}

extension Todo {
    var look:Art.Look { Art.Look(seed:variant) }
}

/// A flower on its own patch of pond.
struct FlowerTile: View {
    let bloom:Bloom
    var size = CGSize(width:44,height:36)
    var body: some View {
        Flower(index:bloom.stage,size:bloom.growth,pixel:2)
            .padding(.bottom,6).frame(width:size.width,height:size.height,alignment:.bottom)
            .background(Palette.water,in:.rect(cornerRadius:Corner.tile))
    }
}

// MARK: Card, rows, and headers

/// The solid card over the water. Every state of the day uses the same picture, title, detail, and action places.
struct DayCard<Picture:View,Action:View>: View {
    let title:String
    let detail:String
    @ViewBuilder let picture:Picture
    @ViewBuilder let action:Action
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        HStack(spacing:Space.l) {
            HStack(spacing:Space.m) {
                picture.frame(width:48,height:44).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:2) {
                    Text(title).font(Scale.title).lineLimit(3).help(title).accessibilityAddTraits(.isHeader)
                        .contentTransition(.opacity).animation(reduced ? nil : Motion.quick,value:title)
                    Note(detail).lineLimit(2).help(detail)
                }
                .frame(maxWidth:.infinity,alignment:.leading)
                .accessibilityElement(children:.combine)
            }
            action
        }
        .padding(.horizontal,Space.l).padding(.vertical,Space.m)
        .frame(maxWidth:.infinity,minHeight:72,alignment:.leading)
        // The shape alone casts the shadow, so none falls on the words and buttons.
        .background { RoundedRectangle(cornerRadius:Corner.card).fill(Palette.surface).shadow(color:.black.opacity(0.18),radius:12,y:6) }
        .overlay { RoundedRectangle(cornerRadius:Corner.card).strokeBorder(Palette.line) }
    }
}

/// The height of a task line, listed or typed.
let rowHeight:CGFloat = 44

/// One line for a task, whether it is listed or being typed: a picture, then words, then anything trailing.
struct RowLayout<Picture:View,Words:View>: View {
    @ViewBuilder let picture:Picture
    @ViewBuilder let words:Words
    var body: some View {
        HStack(spacing:Space.m) {
            picture.frame(width:28,height:34,alignment:.bottom).accessibilityHidden(true)
            words
        }
        .padding(.leading,Space.l).frame(minHeight:rowHeight)
    }
}

/// A task name beside a lily pad. A frog hops on once there is text. The caller owns focus.
struct TaskField: View {
    let label:String
    let prompt:String
    @Binding var text:String
    var focused:Bool
    var look = Art.Look()
    /// A quiet reminder at the end of the line, shown once there is text.
    var hint:String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let filled = !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        RowLayout {
            ZStack(alignment:.bottom) {
                // An empty pad floats mid-row, then dips under the frog.
                LilyPad().offset(y:filled ? 0 : -13)
                if filled {
                    Frog(look:look).padding(.bottom,5)
                        .transition(reduced ? .identity : .offset(y:-10).combined(with:.opacity))
                }
            }
            .animation(reduced ? nil : Motion.spring,value:filled)
        } words: {
            // The prompt needs a plain color: hierarchical styles draw it as solid text.
            TextField(label,text:$text,prompt:Text(prompt).foregroundStyle(Palette.note))
                .labelsHidden().textFieldStyle(.plain).font(Scale.body).tint(Palette.mint)
                .accessibilityLabel(label)
            if let hint { Note(hint).opacity(filled ? 1 : 0).accessibilityHidden(true) }
        }
        .padding(.trailing,Space.l)
        .background(Palette.wash,in:.rect(cornerRadius:Corner.row))
        // The edge keeps the field visible in dark mode, where a shadow does not show.
        .overlay { RoundedRectangle(cornerRadius:Corner.row).strokeBorder(focused ? Palette.mint : Palette.edge,lineWidth:focused ? 2 : 1) }
        .contentShape(Rectangle())
    }
}

/// The title and count over a list. With `expanded` it also shows which way the list will fold.
struct ListHeader: View {
    let title:String
    let count:Int
    var expanded:Bool?
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        HStack(spacing:Space.s) {
            Eyebrow(text:title)
            Text("\(count)").font(Scale.label).foregroundStyle(Palette.mint)
                .padding(.horizontal,Space.s).padding(.vertical,2).background(Palette.wash,in:.capsule)
                .contentTransition(.numericText()).animation(reduced ? nil : Motion.quick,value:count)
            Spacer()
            if let expanded {
                Image(systemName:"chevron.down").font(Scale.detail).foregroundStyle(Palette.note)
                    .rotationEffect(.degrees(expanded ? 180 : 0))
            }
        }
        .padding(.leading,Space.l).padding(.trailing,20)
        .frame(height:40).contentShape(Rectangle())
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("\(title), \(count)")
    }
}

// MARK: Sheets

enum SheetWidth: CGFloat {
    // The form width is the pond at two points to the art pixel.
    case form = 416, list = 480
}

/// Every sheet: a picture of the pond, a title, the content, then the actions at the bottom right.
struct SheetLayout<Banner:View,Main:View,Actions:View>: View {
    let title:String
    let width:SheetWidth
    @ViewBuilder let banner:Banner
    @ViewBuilder let content:Main
    @ViewBuilder let actions:Actions
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            banner.frame(width:width.rawValue).clipped().accessibilityHidden(true)
            VStack(alignment:.leading,spacing:Space.l) {
                Text(title).font(Scale.title).accessibilityAddTraits(.isHeader)
                content
                HStack(spacing:Space.s) { actions }.frame(maxWidth:.infinity,alignment:.trailing)
            }
            .padding(Space.xl)
        }
        .frame(width:width.rawValue)
    }
}

/// The middle of the pond, from the hills to the lily pad, at the window's pixel size.
struct PondStrip: View {
    let hour:Int
    var look = Art.Look()
    var done = false
    var body: some View {
        Image(decorative:Art.scene(stage:0,hour:hour,tick:0,elapsed:nil,done:done,look:look),scale:1)
            .interpolation(.none).resizable()
            .frame(width:Pond.width,height:Pond.sceneHeight)
            .offset(y:-168).frame(height:100,alignment:.top)
    }
}

/// A short sideways shake that ends where it began. Each whole step of the value is one shake.
struct Shake: GeometryEffect {
    var animatableData:CGFloat
    func effectValue(size:CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX:6*sin(animatableData * .pi*4),y:0))
    }
}
