import SwiftUI
import AppKit

enum Art {
    enum Idle: String, CaseIterable {
        case breathe = "Breathe and Blink"
        case hop = "Lily Pad Hop"
        case swim = "Pond to Lily Pad"

        static let rate = 12
        static let restFrames = 9 * rate

        static func ambient(at frame: Int) -> (motion: Idle, frame: Int) {
            let phase = frame % (restFrames + Idle.swim.frames)
            if phase >= restFrames { return (.swim, phase-restFrames) }
            return (.breathe, phase)
        }

        var frames: Int {
            switch self {
            case .breathe: 48
            case .hop: 28
            case .swim: 66
            }
        }

        func pose(at frame: Int, width: Int) -> IdlePose {
            var pose = IdlePose()
            switch self {
            case .breathe:
                let phase = frame % Self.breathe.frames
                pose.stretch = (9..<18).contains(phase) || (32..<41).contains(phase) ? 1 : 0
                pose.blink = (23...24).contains(phase)
            case .hop:
                if (4...6).contains(frame) { pose.compress(frame == 4 ? 1 : 2, width:width) }
                if (7...17).contains(frame) {
                    let t = Double(frame-7)/10
                    pose.y += Int((4*t*(1-t)*14).rounded())
                    pose.flight(at:t)
                    pose.keepToesAbovePad(width:width)
                }
                if (18...21).contains(frame) { pose.land(frame-18,width:width) }
            case .swim:
                let index = Art.idleWidths.firstIndex(of:width) ?? 2
                return PondPlay.allCases[index].pose(at:frame,width:width)
            }
            return pose
        }
    }

    enum PondPlay: Int, CaseIterable {
        case tiny, small, chubby, large, absoluteUnit

        // Entry and return keep their own rhythm while sharing the same preview length.
        private var timing: (entry: ClosedRange<Int>, exit: ClosedRange<Int>, inHeight: Double, outHeight: Double) {
            switch self {
            case .tiny: (10...15,49...55,9,13)
            case .small: (6...14,47...55,12,17)
            case .chubby: (7...16,48...58,13,20)
            case .large: (8...19,48...59,17,20)
            case .absoluteUnit: (9...20,47...59,17,18)
            }
        }

        private var dive: (frame: Int, span: Double, depth: Double) {
            switch self {
            case .tiny: (33,4,0.18)
            case .small: (27,5,0.38)
            case .chubby: (32,6,0.62)
            case .large: (38,8,0.68)
            case .absoluteUnit: (23,7,0.8)
            }
        }

        var splashStrength: Int { rawValue + 1 }

        func pose(at frame: Int, width: Int) -> IdlePose {
            let timing = timing
            let left = 69
            let right = 139
            // The swim lane lies behind the lily pad, so neither the frog nor its ripples cross the pad.
            let surface = 24
            let floatingY = surface - width/3
            let entry = timing.entry
            let exit = timing.exit
            var pose = IdlePose()
            if (entry.lowerBound-3..<entry.lowerBound).contains(frame) {
                let depth = frame == entry.lowerBound-3 ? 1 : self == .absoluteUnit ? 3 : 2
                pose.compress(depth,width:width)
            }
            if self == .tiny && (3...6).contains(frame) {
                let t = Double(frame-3)/3
                pose.jump(from:104,y:15,to:104,y:15,progress:t,height:7)
                pose.keepToesAbovePad(width:width)
            }
            if entry.contains(frame) {
                let progress = Double(frame-entry.lowerBound)/Double(entry.count-1)
                pose.jump(from:104,y:15,to:left,y:floatingY,progress:progress,height:timing.inHeight)
                if self == .absoluteUnit && progress > 0.55 {
                    // Flatten out before the belly flop rather than entering feet first.
                    pose.stretch = -8
                    pose.widen = 10
                    pose.legs = .crouch
                }
                pose.blink = frame == entry.upperBound
                if frame == entry.lowerBound { pose.keepToesAbovePad(width:width) }
            }
            if (entry.upperBound+1..<exit.lowerBound).contains(frame) {
                let step = frame-entry.upperBound-1
                let progress = Double(step)/Double(exit.lowerBound-entry.upperBound-2)
                let strokeRate = self == .tiny || self == .small ? 2 : 1
                let stroke = (step*strokeRate)%8
                let drift = progress - sin(progress*6*Double.pi)*0.018
                pose.x = left + Int((Double(right-left)*drift).rounded())
                let dive = dive
                let submersion = max(0,1-abs(Double(frame-dive.frame)/dive.span))
                let bob = [0,1,2,1,0,1,2,1][stroke]
                pose.y = floatingY + bob - Int((submersion*Double(width)*dive.depth).rounded())
                pose.wake = true
                if submersion < 0.25 {
                    pose.paddle = stroke
                }
                if self == .tiny && ((20...24).contains(frame) || (39...43).contains(frame)) {
                    let beat = [0,5,8,5,0][frame < 30 ? frame-20 : frame-39]
                    pose.y += beat
                    pose.legs = .tuck
                    pose.paddle = nil
                }
                if self == .small {
                    // Quick strokes trace a shallow curve toward the back of the pond.
                    let bend = Int((4*sin(progress*Double.pi)).rounded())
                    pose.y += bend
                    pose.waterline = surface+bend
                }
            }
            if exit.contains(frame) {
                let progress = Double(frame-exit.lowerBound)/Double(exit.count-1)
                pose.jump(from:right,y:floatingY,to:104,y:15,progress:progress,height:timing.outHeight)
                if frame == exit.upperBound { pose.keepToesAbovePad(width:width) }
            }
            let landing = frame-exit.upperBound-1
            if (0...3).contains(landing) { pose.land(landing,width:width) }
            // Only the water hides the frog. Over the pad, the whole frog stays visible.
            let entering = frame-entry.lowerBound >= entry.count/2
            let leaving = exit.upperBound-frame >= exit.count/2
            if entering && leaving && pose.waterline == nil {
                pose.waterline = surface
            }
            let entrySplash = frame-entry.upperBound
            let exitSplash = frame-exit.lowerBound
            if (0..<(5+splashStrength*2)).contains(entrySplash) {
                pose.ripple = (x:left, y:surface, frame:entrySplash, strength:splashStrength)
            } else if (0..<8).contains(exitSplash) {
                pose.ripple = (x:right, y:surface, frame:exitSplash, strength:min(2,splashStrength))
            }
            return pose
        }
    }

    struct IdlePose {
        var x = 104
        var y = 15
        var stretch = 0
        var widen = 0
        var sproutLean = 0
        var legs: Legs?
        var blink = false
        var padDrop = 0
        var waterline: Int?
        var wake = false
        var paddle: Int?
        var ripple: (x: Int, y: Int, frame: Int, strength: Int)?

        mutating func compress(_ amount: Int, width: Int) {
            stretch = -amount * (width >= 34 ? 2 : 1)
            widen = min(4,amount * 2)
            legs = .crouch
            padDrop = amount
            y -= padDrop
        }

        mutating func land(_ frame: Int, width: Int) {
            if frame < 3 {
                compress(3-frame,width:width)
                blink = frame < 2
                sproutLean = [3,1,-1][frame]
            } else {
                // One small rebound before the frog and pad return to their resting height.
                padDrop = -1
                y += 1
            }
        }

        mutating func jump(from startX: Int, y startY: Int, to endX: Int, y endY: Int,
                           progress t: Double, height: Double) {
            x = startX + Int((Double(endX-startX)*t).rounded())
            y = startY + Int((Double(endY-startY)*t + 4*t*(1-t)*height).rounded())
            flight(at:t)
            sproutLean = (endX < startX ? 1 : -1) * Int((3*(1-t)).rounded())
        }

        mutating func flight(at t: Double) {
            // Push off with straight legs, pull them under the belly, then reach for the pad.
            legs = t <= 0.2 ? .push : t < 0.8 ? .tuck : .reach
            stretch = t <= 0.2 ? 1 : t < 0.8 ? -1 : 0
            sproutLean = Int((4*t-2).rounded())
        }

        mutating func keepToesAbovePad(width: Int) {
            // The kick extends three sprite rows past the seated feet. The reaching pose extends one.
            let toeRows = legs == .push ? 3 : 1
            y = max(y, 15 + Int((Double(toeRows * width)/26).rounded()))
        }
    }

    enum Legs: Hashable {
        case crouch, push, tuck, reach

        // The left half of the lower body from sprite row 18 down, mirrored for the right.
        // Every row ends at column 11 of the 24 × 26 grid, so wider rows reach past the seated silhouette.
        // # outline, g skin, l highlight, d shade, c belly edge, w belly, p belly shadow, t toe shade.
        var rows: [String] {
            switch self {
            case .crouch: [
                "..######cwwwwwww",
                ".#lgggggcwwwwwww",
                ".#ggggg#gccwwwww",
                ".#ggddg#gccwwwww",
                ".#gddgg#gggppccc",
                ".#dgggg#ggg#####",
                "##gtgtg##ggg#...",
                "#############..."
            ]
            case .push: [
                "....##ggcwwwwwww",
                "....#ldgcwwwwwww",
                "...#gggggccwwwww",
                "...#ggdggccwwwww",
                "...#gdg#gggppccc",
                "...#gdg##gg#####",
                "...#gdg##gg#....",
                "...#gdg#.##.....",
                "..##ggg##.......",
                "..#gtgtg#.......",
                "..#######......."
            ]
            case .tuck: [
                "...####gcwwwwwww",
                "..#lggggcwwwwwww",
                "..#ggdgggccwwwww",
                "..#gdgg#gccwwwww",
                "..#ggg#gg#gg#ccc",
                "...#tgt##gg#####",
                "....###..##....."
            ]
            case .reach: [
                "....##ggcwwwwwww",
                "....#ldgcwwwwwww",
                "...#gggggccwwwww",
                "...#ggdggccwwwww",
                "...#gdggggggpccc",
                "...#gdg##gg#####",
                "..##ggg##gg#....",
                "..#gtgtg#gg#....",
                "..##########...."
            ]
            }
        }
    }

    /// A frog's species and skin pattern. Both come from the task, never from the stage, so history indices stay as they are.
    struct Look: Hashable {
        var species = 0
        var pattern = Pattern.plain
        init() {}
        init(species: Int, pattern: Pattern) {
            self.species = species
            self.pattern = pattern
        }
        /// The low byte picks the species and the next byte picks the pattern.
        init(seed: Int) {
            species = abs(seed) % 256 % Art.species.count
            pattern = Pattern.allCases[abs(seed) / 256 % Pattern.allCases.count]
        }
    }

    enum Pattern: String, CaseIterable {
        case plain = "Plain", spots = "Spotted", stripes = "Striped", cap = "Two-Tone"

        // Marks on the left half of the 24 × 26 sprite as (column, row), mirrored for the right.
        // They stay above row 18, where the leg poses take over, and favor rows that Tiny keeps.
        private var marks: [(Int, Int)] {
            switch self {
            case .plain: []
            case .spots: [(9,11),(10,11),(9,12),(10,12),(5,14),(6,14),(5,15),(6,15),(2,17),(3,17),(3,16)]
            case .stripes: (8...11).flatMap { [($0,10),($0,12)] } + (1...5).map { ($0,14) } + (2...6).map { ($0,16) }
            case .cap: (6...12).flatMap { row in (0...11).map { ($0,row) } }
            }
        }

        static let masks: [Pattern: [Bool]] = Dictionary(uniqueKeysWithValues: allCases.map { pattern in
            var mask = [Bool](repeating:false,count:24*26)
            for (column, row) in pattern.marks {
                mask[row*24+column] = true
                mask[row*24+23-column] = true
            }
            return (pattern, mask)
        })
    }

    // Skin, highlight, shade, toes, eye shadow, then the sprout's leaf, vein, and shine.
    // None of these colors appear in the pad, pond, or props, so one swap covers every sheet.
    static let species: [(name: String, colors: [UInt32])] = [
        ("Pond Green", [0x63dca6,0xaaf6ba,0x39b692,0x247481,0x288779,0xaadf42,0x62b73e,0xefff88]),
        ("Dart Blue", [0x4fa4f0,0xa6dcff,0x2f6fd0,0x27408f,0x2b55ad,0xffdb55,0xe39b51,0xfff9da]),
        ("Strawberry", [0xff6f7d,0xffb3b0,0xd9475f,0x8f2a4f,0xb0365a,0xaadf42,0x62b73e,0xefff88]),
        ("Golden", [0xffcf4a,0xfff0a0,0xe39b2e,0x9a5a1f,0xb97524,0xaadf42,0x62b73e,0xefff88]),
        ("Tomato", [0xff9a4a,0xffd08f,0xe0662e,0x96381f,0xb54a25,0xaadf42,0x62b73e,0xefff88]),
        ("Lilac", [0xb594f5,0xe0ccff,0x8762d6,0x4d3a96,0x6a4cb8,0xff8baf,0xd9577f,0xffe1e8]),
        ("Mud Toad", [0xb98a5e,0xe0bf90,0x8f6442,0x5a3b2e,0x735038,0xe39b51,0xae3d28,0xffda86]),
        ("Ghost", [0xe8f0f4,0xffffff,0xb9c8d6,0x7f8fa8,0x98a8bf,0xff8baf,0xd9577f,0xffe1e8])
    ]
    // Bitmap contexts here store red in the low byte.
    private static func packed(_ hex: UInt32) -> UInt32 {
        0xff000000 | (hex & 0xff) << 16 | (hex & 0xff00) | hex >> 16
    }
    private static let inks = species.map { $0.colors.map(packed) }

    /// Darken the skin under a pattern's marks. `frame` is where the body's skin lies in the buffer:
    /// sprite columns 1–22 and rows 7–24 stretch over it, so marks follow a squeezed or scaled frog.
    private static func mark(_ pixels: UnsafeMutableBufferPointer<UInt32>, width: Int, pattern: Pattern,
                             frame: (x: Int, y: Int, width: Int, height: Int)? = nil) {
        guard pattern != .plain, let mask = Pattern.masks[pattern] else { return }
        let green = inks[0]
        var box = frame
        if box == nil {
            var left = Int.max, right = -1, top = Int.max, bottom = -1
            for i in pixels.indices where green[0..<5].contains(pixels[i]) {
                left = min(left,i%width); right = max(right,i%width)
                top = min(top,i/width); bottom = max(bottom,i/width)
            }
            guard right >= 0 else { return }
            box = (left, top, right-left+1, bottom-top+1)
        }
        guard let box else { return }
        for y in box.y..<box.y+box.height {
            for x in box.x..<box.x+box.width {
                guard mask[(7+(y-box.y)*18/box.height)*24 + 1+(x-box.x)*22/box.width] else { continue }
                let i = y*width+x
                if pixels[i] == green[0] { pixels[i] = green[2] } else if pixels[i] == green[1] { pixels[i] = green[0] }
            }
        }
    }

    private static func dye(_ pixels: UnsafeMutableBufferPointer<UInt32>, species: Int) {
        guard species != 0 else { return }
        let green = inks[0], ink = inks[species]
        for i in pixels.indices {
            if let match = green.firstIndex(of:pixels[i]) { pixels[i] = ink[match] }
        }
    }

    static let names = ["Tiny", "Small", "Chubby", "Large", "Absolute Unit", "Frog King", "Ancient Toad", "Demon Frog", "Retired Frog", "Kaiju Frog"]
    static let counts = [47, 52, 58, 85, 127]
    static let idleWidths = [16, 24, 34, 44, 60]
    static func duration(_ stage: Int) -> Double {
        stage >= 5 ? 8.96 : Double(counts[stage]) * 0.05
    }
    @MainActor static var sheets = [String:CGImage]()
    @MainActor static func tile(_ name: String, _ index: Int) -> CGImage {
        if sheets[name] == nil {
            let path = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Art")!
            sheets[name] = CGImage(pngDataProviderSource: CGDataProvider(url: path as CFURL)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        }
        let sheet = sheets[name]!
        let w = sheet.width / 16
        let h = name.hasPrefix("boss") ? 100 : name.hasPrefix("idle") ? 26 : 96
        return sheet.cropping(to: CGRect(x: index % 16 * w, y: index / 16 * h, width: w, height: h))!
    }

    @MainActor private static var tinted = [String:CGImage]()
    /// An eating frame in a task's look. The sheets stay green on disk.
    @MainActor static func tile(_ name: String, _ index: Int, look: Look) -> CGImage {
        let plain = tile(name,index)
        guard look != Look() else { return plain }
        let key = "\(name)-\(index)-\(look.species)-\(look.pattern)"
        if let cached = tinted[key] { return cached }
        let context = CGContext(data:nil,width:plain.width,height:plain.height,bitsPerComponent:8,bytesPerRow:plain.width*4,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(plain,in:CGRect(x:0,y:0,width:plain.width,height:plain.height))
        let count = plain.width*plain.height
        let pixels = UnsafeMutableBufferPointer(start:context.data!.bindMemory(to:UInt32.self,capacity:count),count:count)
        mark(pixels,width:plain.width,pattern:look.pattern)
        dye(pixels,species:look.species)
        if tinted.count > 300 { tinted.removeAll() }
        let image = context.makeImage()!
        tinted[key] = image
        return image
    }

    // Draw onto a small integer grid. Both the window and Dock scale this without smoothing.
    /// The short reactions ride on top of the idle scene and never change its timing:
    /// `flinch` is the frog noticing the button, `sparkle` marks growth, `ripples` are clicks on the water,
    /// and `wilt` steps the finished flower back toward a bud.
    @MainActor static func scene(stage: Int, hour: Int, tick: Int, elapsed: Double?, done: Bool,
                                 idle: Idle = .breathe, idleFrame: Int = 0, look: Look = Look(),
                                 flinch: Int? = nil, sparkle: Int? = nil,
                                 ripples: [(x: Int, y: Int, frame: Int)] = [], wilt: Int = 0) -> CGImage {
        if stage >= 5 && !done {
            let index = elapsed.map { min(127,Int($0 / 0.07)) } ?? tick % 12
            return tile("boss\(stage-5)",index)
        }
        let context = CGContext(data: nil, width: 208, height: 96, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .none
        let sky = min(42,max(0,(hour-6)*3))
        // Adjacent tiles move the sun. Only alternate the water below the shoreline.
        context.draw(tile("pond",sky), in: CGRect(x:0,y:0,width:208,height:96))
        if (tick / 6) % 2 == 1 {
            let water = tile("pond", sky + 1).cropping(to: CGRect(x:0,y:65,width:208,height:31))!
            context.draw(water, in: CGRect(x:0,y:0,width:208,height:31))
        }
        let type = done ? 0 : min(stage,4)
        let index = done ? max(bloomStart,counts[0]-1-wilt) : elapsed.map { min(counts[type]-1, Int($0 / 0.05)) } ?? 0
        let action = tile("eat\(type)",index)
        if elapsed == nil && !done {
            let pad = action.cropping(to: CGRect(x:0,y:83,width:104,height:13))!
            let w = idleWidths[type]
            var pose = idle.pose(at:idleFrame,width:w)
            if let flinch, idle == .breathe {
                // Duck and blink, then sit up straight with the sprout swaying.
                if flinch < 2 {
                    pose.compress(1,width:w)
                    pose.blink = true
                } else if flinch < flinchFrames {
                    pose.stretch = 1
                    pose.sproutLean = flinch == 2 ? 2 : -1
                }
            }
            func drawPad() {
                context.draw(pad,in:CGRect(x:52,y:-pose.padDrop,width:104,height:13))
                context.setFillColor(red:0.49,green:0.74,blue:0.3,alpha:1)
                context.fillEllipse(in:CGRect(x:71,y:11-pose.padDrop,width:66,height:8))
                if pose.y > 19 && abs(pose.x-104) < 22 && pose.waterline == nil {
                    let lift = pose.y-15
                    let shadowWidth = max(6,w/2-lift/3)
                    context.setFillColor(red:0.12,green:0.26,blue:0.18,alpha:0.32-Double(min(lift,24))*0.007)
                    context.fillEllipse(in:CGRect(x:pose.x-shadowWidth/2,y:13,width:shadowWidth,height:3))
                }
            }
            drawPad()
            let frog = frog(type:type,blink:pose.blink,legs:pose.legs,lean:pose.sproutLean,look:look,
                            width:w+pose.widen,height:Int(Double(w)*(1.09 - 0.045*Double(type))),stretch:pose.stretch)
            context.saveGState()
            if let waterline = pose.waterline {
                context.clip(to:CGRect(x:0,y:waterline,width:208,height:96-waterline))
            }
            context.draw(frog.image,in:CGRect(x:pose.x-(w+pose.widen)/2-frog.left,y:pose.y-frog.below,
                                              width:frog.image.width,height:frog.image.height))
            context.restoreGState()
            if let line = pose.waterline, pose.wake {
                drawWake(pose, width:w, waterline:line, species:look.species, in:context)
            }
            if let ripple = pose.ripple { drawSplash(ripple, width:w, in:context) }
            if let sparkle { drawSparkles(age:sparkle, x:pose.x, y:pose.y, width:w, in:context) }
        } else {
            // The finished pond has no frog, so only a running ending takes the task's look.
            let action = done ? action : tile("eat\(type)",index,look:look)
            context.draw(action,in:CGRect(x:52,y:0,width:104,height:96))
            if type == 4 && (77...111).contains(index) {
                context.draw(action.cropping(to:CGRect(x:103,y:0,width:1,height:96))!,in:CGRect(x:156,y:0,width:52,height:96))
            }
        }
        for ripple in ripples where ripple.frame < rippleFrames {
            drawSplash((x:ripple.x,y:ripple.y,frame:ripple.frame,strength:1), width:8, in:context)
        }
        return context.makeImage()!
    }

    // Lengths of the short reactions, in idle frames.
    static let flinchFrames = 5
    static let sparkleFrames = 14
    static let rippleFrames = 7
    /// The Tiny ending grows its flower over its last frames. Undo plays them backward.
    static let bloomStart = 38
    static var wiltFrames: Int { counts[0]-bloomStart }

    private static func drawSparkles(age: Int, x: Int, y: Int, width: Int, in context: CGContext) {
        context.setFillColor(red:1,green:0.98,blue:0.7,alpha:max(0,1-Double(age)/Double(sparkleFrames)))
        let radius = Double(width/2+4+age)
        for (dx, dy) in [(-1.0,0.9),(1.0,0.9),(-0.9,0.2),(0.9,0.2),(-0.5,1.3),(0.5,1.3)] {
            let centerX = x+Int(dx*radius)
            let centerY = y+width/2+Int(dy*radius*0.6)
            context.fill(CGRect(x:centerX-1,y:centerY,width:3,height:1))
            context.fill(CGRect(x:centerX,y:centerY-1,width:1,height:3))
        }
    }

    private static func drawSplash(_ splash: (x: Int, y: Int, frame: Int, strength: Int),
                                   width: Int, in context: CGContext) {
        let (x, y, frame, strength) = splash
        let spread = width/4 + 2*frame
        let length = 3 + strength*2
        let opacity = 0.78 * (1-Double(frame)/Double(5+strength*2))
        context.setFillColor(red:0.72,green:0.94,blue:0.9,alpha:opacity)
        context.fill(CGRect(x:x-spread-length/2,y:y,width:length,height:1))
        context.fill(CGRect(x:x+spread-length/2,y:y,width:length,height:1))
        context.fill(CGRect(x:x-length/2,y:y-3,width:length,height:1))
        if strength >= 3 {
            context.fill(CGRect(x:x-spread/2-length/2,y:y-5,width:length,height:1))
            context.fill(CGRect(x:x+spread/2-length/2,y:y-5,width:length,height:1))
        }
        let flight = Double(frame+1)/Double(4+strength)
        guard flight < 1 else { return }
        if strength >= 4 {
            let crest = Int((4*flight*(1-flight)*Double(strength+4)).rounded())
            for side in [-1,1] {
                for step in 0..<3 {
                    let offset = side*(width/6 + step*4 + frame)
                    context.fill(CGRect(x:x+offset-3,y:y+crest*step/2,width:6,height:2+step))
                }
            }
        }
        // Larger frogs throw more droplets, and the outer drops travel farther.
        for drop in 0..<(strength*2) {
            let side = drop.isMultiple(of:2) ? -1 : 1
            let fan = drop/2
            let distance = width/8 + fan*3 + Int((Double(4+fan*2)*flight).rounded())
            let height = 2 + Int((4*flight*(1-flight)*Double(4+strength*3-fan*2)).rounded())
            let pixel = fan == 0 && strength >= 3 ? 2 : 1
            context.fill(CGRect(x:x+side*distance,y:y+height+drop%2,width:pixel+1,height:pixel))
        }
    }

    private static func drawWake(_ pose: IdlePose, width: Int, waterline: Int, species: Int, in context: CGContext) {
        let span = max(5,width/4)
        context.setFillColor(red:0.66,green:0.91,blue:0.87,alpha:0.62)
        context.fill(CGRect(x:pose.x-span-8,y:waterline-2,width:span+8,height:1))
        context.fill(CGRect(x:pose.x-span-13,y:waterline-5,width:9,height:1))
        guard let stroke = pose.paddle else {
            context.fill(CGRect(x:pose.x-1,y:waterline-1,width:2,height:2))
            return
        }
        // One front paw at a time breaks the surface beside the body, then slips back under.
        let side = stroke < 4 ? -1 : 1
        let lift = [1,3,3,2][stroke%4]
        let paw = max(2,width/10)
        let edge = pose.x + side*(pose.widen+width)/2
        let pawX = side < 0 ? edge-paw-1 : edge-1
        context.setFillColor(red:0x20/255.0,green:0x24/255.0,blue:0x39/255.0,alpha:1)
        context.fill(CGRect(x:pawX,y:waterline,width:paw+2,height:lift))
        context.fill(CGRect(x:pawX+1,y:waterline+lift,width:paw,height:1))
        func fill(_ hex: UInt32) {
            context.setFillColor(red:Double(hex>>16)/255,green:Double(hex>>8&255)/255,blue:Double(hex&255)/255,alpha:1)
        }
        fill(Art.species[species].colors[0])
        context.fill(CGRect(x:pawX+1,y:waterline,width:paw,height:lift))
        if lift > 1 {
            fill(Art.species[species].colors[1])
            context.fill(CGRect(x:pawX+1,y:waterline+lift-1,width:paw,height:1))
        }
        context.setFillColor(red:0.79,green:0.97,blue:0.92,alpha:0.84)
        context.fill(CGRect(x:side < 0 ? pawX-3 : pawX+paw+2,y:waterline-1,width:3,height:1))
    }

    private static let palette: [Character: UInt32] = [
        "#":0x202439, "g":0x63dca6, "l":0xaaf6ba, "d":0x39b692,
        "c":0xfff0ac, "w":0xfffceb, "p":0xeecc78, "t":0x247481
    ]
    private static let reach = 6
    @MainActor private static var sprites = [String:[UInt32]]()
    @MainActor private static var frogs = [String:(image: CGImage, left: Int, below: Int)]()

    // Compose one pose on the sprite's own grid, with `reach` spare columns per side and rows below.
    // Limbs, belly, and sprout share that grid, so scaling treats every part alike.
    @MainActor private static func sprite(type: Int, blink: Bool, legs: Legs?, lean: Int, look: Look) -> [UInt32] {
        let key = "\(type)-\(blink)-\(String(describing:legs))-\(lean)-\(look.species)-\(look.pattern)"
        if let cached = sprites[key] { return cached }
        var base = [UInt32](repeating:0,count:24*26)
        base.withUnsafeMutableBytes { bytes in
            let context = CGContext(data:bytes.baseAddress,width:24,height:26,bitsPerComponent:8,bytesPerRow:96,
                                    space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.interpolationQuality = .none
            context.draw(tile("idle\(type)",blink ? 13 : 0),in:CGRect(x:0,y:0,width:24,height:26))
        }
        // The atlas scatters the stem across three columns and leaves a gap. Draw it straight.
        for row in 5...7 {
            for column in 12...14 where column != 13 && base[row*24+column] != 0 {
                base[row*24+13] = base[row*24+column]
                base[row*24+column] = 0
            }
        }
        base.withUnsafeMutableBufferPointer { mark($0,width:24,pattern:look.pattern,frame:(1,7,22,18)) }
        let width = 24+reach*2
        var canvas = [UInt32](repeating:0,count:width*(26+reach))
        let top = legs == nil ? 26 : 18
        for row in 0..<top {
            // The leaves move as one piece and the junction follows halfway, so the stem stays attached.
            let shift = row < 4 ? max(-2,min(2,lean)) : row == 4 ? max(-2,min(2,lean))/2 : 0
            for column in 0..<24 where base[row*24+column] != 0 {
                canvas[row*width+column+shift+reach] = base[row*24+column]
            }
        }
        for (row, line) in (legs?.rows ?? []).enumerated() {
            for (offset, pixel) in line.enumerated() {
                guard let hex = palette[pixel] else { continue }
                let color = packed(hex)
                let column = 12-line.count+offset
                canvas[(top+row)*width+column+reach] = color
                canvas[(top+row)*width+23-column+reach] = color
            }
        }
        canvas.withUnsafeMutableBufferPointer { dye($0,species:look.species) }
        sprites[key] = canvas
        return canvas
    }

    // Scale a pose with nearest-neighbor sampling mirrored about the center and anchored at the feet.
    // The seated frog stays symmetric at every size, and its feet stay on the same rows in every pose.
    @MainActor static func frog(type: Int, blink: Bool, legs: Legs?, lean: Int, look: Look = Look(),
                                width: Int, height: Int, stretch: Int) -> (image: CGImage, left: Int, below: Int) {
        let key = "\(type)-\(blink)-\(String(describing:legs))-\(lean)-\(width)-\(height)-\(stretch)-\(look.species)-\(look.pattern)"
        if let cached = frogs[key] { return cached }
        let source = sprite(type:type,blink:blink,legs:legs,lean:lean,look:look)
        let sourceWidth = 24+reach*2
        // A squash scales every row. A breath only lifts the head by repeating belly rows.
        let scaled = height + min(0,stretch)
        let extra = max(0,(legs?.rows.count ?? 8)-8)
        var rows: [Int]
        var below: Int
        if scaled < 26 {
            // Below full size, give up the rows the drawing can spare so outlines, eyes, and mouth survive.
            var spare = [21,19,5,10,24,2,15,11,22,3,16,20,7,12]
            if legs == .tuck { spare.remove(at:4); spare.insert(25,at:0) }
            let dropped = Set(spare.prefix(26-scaled))
            below = extra == 0 ? 0 : max(1,Int((Double(extra*scaled)/26).rounded()))
            rows = (0..<26).filter { !dropped.contains($0) } + Array(26+extra-below..<26+extra)
        } else {
            below = Int((Double(reach*scaled)/26).rounded(.up))
            rows = (-below..<scaled).reversed().map { 25 - Int((Double(2*$0+1)*13/Double(scaled)).rounded(.down)) }
        }
        if stretch > 0, let belly = rows.firstIndex(where: { $0 >= 19 }) {
            rows.insert(contentsOf:Array(repeating:rows[belly],count:stretch),at:belly)
        }
        // Each output column reads one source column, or the outer of a pair so the silhouette keeps its outline.
        var columns: [[Int]]
        let left: Int
        if width < 24 && width.isMultiple(of:2) {
            let dropped = Set([11,8,6].prefix(max(0,11-width/2)))
            let merged: Set<Int> = width <= 20 ? [0,-2,-4] : [0]
            var half = [[Int]]()
            var column = -reach
            while column <= 11 {
                if merged.contains(column) { half.append([column,column+1]); column += 2; continue }
                if !dropped.contains(column) { half.append([column]) }
                column += 1
            }
            left = half.count-width/2
            columns = half + half.reversed().map { $0.map { 23-$0 } }
        } else {
            left = Int((Double(reach*width)/24).rounded(.up))
            columns = (-left..<width+left).map { column in
                let offset = Double(2*column+1-width)*12/Double(width)
                return [offset >= 0 ? 12+Int(offset) : 11-Int(-offset)]
            }
        }
        let context = CGContext(data:nil,width:columns.count,height:rows.count,bitsPerComponent:8,bytesPerRow:columns.count*4,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        let pixels = context.data!.bindMemory(to:UInt32.self,capacity:columns.count*rows.count)
        for (y, row) in rows.enumerated() {
            for (x, group) in columns.enumerated() {
                var color: UInt32 = 0
                for column in group where color == 0 && (0..<26+reach).contains(row) && (-reach..<24+reach).contains(column) {
                    color = source[row*sourceWidth+column+reach]
                }
                pixels[y*columns.count+x] = color
            }
        }
        if frogs.count > 600 { frogs.removeAll() }
        if sprites.count > 600 { sprites.removeAll() }
        let result = (image:context.makeImage()!,left:left,below:below)
        frogs[key] = result
        return result
    }
    // Extend a scene downward with open water. The window shows this at exactly three points per art pixel.
    // With `fade`, the last rows dither to transparent so the window background shows through.
    @MainActor static func window(_ scene: CGImage, rows: Int, fade: Bool, tick: Int) -> CGImage {
        let width = 208
        let rows = max(rows,scene.height)
        let context = CGContext(data: nil, width: width, height: rows, bitsPerComponent: 8, bytesPerRow: width*4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .none
        // Boss scenes are wider than the pond, so center them and trim the sides.
        context.draw(scene,in:CGRect(x:(width-scene.width)/2,y:rows-scene.height,width:scene.width,height:scene.height))
        let pixels = context.data!.bindMemory(to:UInt32.self,capacity:width*rows)
        // Match the most common color near the scene's lower edge, including while a boss scene darkens.
        var tally = [UInt32:Int]()
        for i in (scene.height-4)*width..<scene.height*width { tally[pixels[i],default:0] += 1 }
        let base = tally.max { ($0.value,$0.key) < ($1.value,$1.key) }!.key
        func shade(_ target: Double, _ amount: Double) -> UInt32 {
            [0,8,16].reduce(UInt32(0xff000000)) { color,shift in
                let channel = Double(base >> UInt32(shift) & 255)
                return color | UInt32(channel + (target-channel)*amount) << UInt32(shift)
            }
        }
        let ripples = [shade(255,0.3),shade(255,0.14),shade(0,0.18)]
        for i in scene.height*width..<rows*width { pixels[i] = base }
        var seed = 11
        func random(_ limit: Int) -> Int {
            seed = (seed*1103515245+12345) & 0x7fffffff
            return (seed >> 8) % limit
        }
        let drift = (tick / 6) % 2
        // Ripples are placed from the top down, so a taller window never moves the existing ones.
        for y in scene.height..<max(scene.height,rows) {
            for _ in 0..<2 {
                let x = random(width)-4+drift*2, length = 3+random(12), color = ripples[random(3)]
                for column in max(0,x)..<max(0,min(width,x+length)) where x+length > 0 { pixels[y*width+column] = color }
            }
        }
        if fade {
            let bayer = [0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5]
            for y in rows-16..<rows {
                for x in 0..<width where (y-rows+16)*16 > bayer[y%4*4+x%4]*15 { pixels[y*width+x] = 0 }
            }
        }
        return context.makeImage()!
    }
    // The Dock shows the frog alone on one color, close enough to read its face at small sizes.
    static let dockRooms = [24,32,42,52,66]

    /// One frame of a Dock act. `near` runs from the ground (0) to flat against the screen (1).
    struct DockPose: Equatable {
        var near = 0.0
        var wide = 1.0
        var tall = 1.0
        var dx = 0
        var dy = 0
        var lean = 0
        var stretch = 0
        var blink = false
        var flash = false
        var shadow = 1.0
        /// Draw the stage before this one, for the first half of a growth pop.
        var younger = false
        var effect: Effect?
    }

    enum Effect: Equatable {
        case zeds(Int), sparkles(Int), fly(Int)
    }

    /// What the Dock frog does while the window frog plays in the pond. Each act lasts as long as pond play.
    enum DockAct: String, CaseIterable {
        case press = "Press Against the Glass"
        case sleepy = "Sleepy"
        case pop = "Growth Pop"
        case tap = "Glass Tap"
        case peek = "Peek"
        case look = "Look Around"
        case fly = "Fly Catch"

        // The frog dozes at night and taps for attention late in the day. A growth pop only follows real growth.
        static func ambient(cycle: Int, hour: Int) -> DockAct {
            if hour >= 21 || hour < 6 { return .sleepy }
            let acts: [DockAct] = hour >= 16 ? [.tap,.press,.peek,.tap,.look,.fly] : [.press,.peek,.look,.fly]
            return acts[cycle % acts.count]
        }

        func pose(at frame: Int, stage: Int) -> DockPose {
            var pose = DockPose()
            let room = Art.dockRooms[stage]
            let w = Art.idleWidths[stage]
            let h = Int(Double(w)*(1.09 - 0.045*Double(stage)))
            switch self {
            case .press:
                // Crouch, leap at the viewer, flatten against the glass, slide down, then peel off and land.
                switch frame {
                case 3...5:
                    pose.wide = 1.08
                    pose.tall = 0.9
                case 6...10:
                    let t = Double(frame-5)/5
                    pose.near = t*t
                    pose.tall = 1.06
                case 11...13:
                    pose.near = 1
                    pose.wide = [1.3,1.2,1.25][frame-11]
                    pose.tall = [0.76,0.88,0.84][frame-11]
                    pose.blink = frame < 13
                case 14...44:
                    pose.near = 1
                    pose.wide = 1.25
                    pose.tall = 0.84
                    pose.dy = -(frame-14)/5
                    pose.blink = (28...29).contains(frame)
                case 45...49:
                    let t = Double(49-frame)/5
                    pose.near = t
                    pose.wide = 1+0.25*t
                    pose.tall = 1.06-0.22*t
                    pose.dy = -Int(6*t)
                case 50...51:
                    pose.wide = 1.08
                    pose.tall = 0.92
                default: break
                }
            case .sleepy:
                // Nod off, start awake, then drift off once more before settling.
                func nod(_ depth: Double) {
                    pose.blink = true
                    pose.dy = -Int(3*depth)
                    pose.tall = 1-0.08*depth
                    pose.wide = 1+0.04*depth
                    pose.lean = Int(2*depth)
                    pose.stretch = (frame/12)%2
                }
                switch frame {
                case 4...40:
                    nod(Double(frame-4)/36)
                    if frame >= 8 { pose.effect = .zeds(frame-8) }
                case 41:
                    pose.dy = 1
                    pose.tall = 1.06
                case 48...60:
                    nod(Double(frame-48)/24)
                    if frame >= 50 { pose.effect = .zeds(frame-50) }
                case 61: pose.dy = 1
                default: break
                }
            case .pop:
                // The younger frog leaps into a flash, and the grown frog lands out of it.
                pose.younger = frame < 28
                switch frame {
                case 18...22:
                    pose.wide = 1.1
                    pose.tall = 0.86
                case 23...26:
                    pose.near = Double(frame-22)/8
                    pose.wide = 0.94
                    pose.tall = 1.12
                case 27:
                    pose.near = 0.5
                    pose.tall = 1.15
                    pose.flash = true
                case 28:
                    pose.near = 0.45
                    pose.wide = 1.2
                    pose.tall = 0.82
                    pose.flash = true
                case 29...31:
                    pose.near = 0.3-Double(frame-29)*0.1
                    pose.wide = 1.12
                    pose.tall = 0.9
                case 32...34: pose.tall = 1.06
                default: break
                }
                if (28...42).contains(frame) { pose.effect = .sparkles(frame-28) }
            case .tap:
                // Two bumps on the glass, a look from up close, then back to the ground.
                func hit() {
                    pose.near = 0.6
                    pose.wide = 1.16
                    pose.tall = 0.88
                    pose.blink = true
                }
                switch frame {
                case 5...7:
                    pose.wide = 1.06
                    pose.tall = 0.92
                case 8...11: pose.near = Double(frame-7)*0.15
                case 12...13: hit()
                case 14...16: pose.near = 0.6-Double(frame-13)*0.1
                case 17...19: pose.near = 0.3+Double(frame-16)*0.1
                case 20...21: hit()
                case 22...33:
                    pose.near = 0.45
                    pose.wide = 1.04
                    pose.blink = (27...28).contains(frame)
                case 34...38: pose.near = 0.45-Double(frame-33)*0.09
                case 39...40:
                    pose.wide = 1.06
                    pose.tall = 0.93
                default: break
                }
            case .peek:
                // Duck under the icon, rise to eye level, glance both ways, and pop back up.
                let ground = (room-h)/2
                let gone = -(ground+h+6)
                // The sprout takes the top of the sprite, so the eyes clear the edge a little above a quarter.
                let eyes = -(ground+h*28/100)
                pose.shadow = (6...47).contains(frame) ? 0 : 1
                switch frame {
                case 3...5:
                    pose.wide = 1.08
                    pose.tall = 0.9
                case 6...11: pose.dy = gone*(frame-5)/6
                case 12...20: pose.dy = gone
                case 21...26: pose.dy = gone+(eyes-gone)*(frame-20)/6
                case 27...44:
                    pose.dy = eyes
                    pose.dx = (30...35).contains(frame) ? -2 : (38...43).contains(frame) ? 2 : 0
                    pose.blink = (36...37).contains(frame)
                case 45...47: pose.dy = eyes-2
                case 48...51:
                    pose.dy = [eyes/2,0,3,2][frame-48]
                    pose.tall = 1.08
                    pose.shadow = 0.5
                case 52...53:
                    pose.wide = 1.1
                    pose.tall = 0.9
                default: break
                }
            case .look:
                // Shuffle to one side, then the other, with the sprout trailing behind.
                func ease(_ from: Int, _ to: Int) -> Double {
                    let t = min(1,max(0,Double(frame-from)/Double(to-from)))
                    return t*t*(3-2*t)
                }
                let side = -ease(8,13)+2*ease(26,33)-ease(48,54)
                pose.dx = Int((side*Double(max(3,room/7))).rounded())
                pose.lean = (9...12).contains(frame) || (49...53).contains(frame) ? 2 : (27...32).contains(frame) ? -2 : 0
                pose.blink = (19...20).contains(frame) || (40...41).contains(frame)
                pose.stretch = (14...24).contains(frame) || (34...46).contains(frame) ? 1 : 0
            case .fly:
                // Follow a fly across the icon, snap it up, and gulp.
                if (2..<Art.flyCaught).contains(frame) {
                    let x = Art.flySpot(frame).x
                    pose.lean = x > 0.5 ? -2 : 2
                    pose.dx = x > 0.6 ? 1 : x < 0.4 ? -1 : 0
                }
                switch frame {
                case 32...35:
                    pose.wide = 1.06
                    pose.tall = 0.92
                case 36...38: pose.tall = 1.08
                case 40...46:
                    pose.wide = 1.08
                    pose.tall = 0.93
                    pose.blink = true
                case 50...51: pose.blink = true
                default: break
                }
                if (2...Art.flyCaught+3).contains(frame) { pose.effect = .fly(frame) }
            }
            return pose
        }
    }

    static let flyCaught = 36
    // The fly's place in the icon as fractions of its width and height, drifting in from the upper right.
    static func flySpot(_ frame: Int) -> (x: Double, y: Double) {
        let t = Double(frame)/Double(flyCaught)
        return (0.95-0.75*t+0.08*sin(Double(frame)*0.9), 0.86+0.07*cos(Double(frame)*0.7)-0.06*t)
    }

    private static func drawEffect(_ effect: Effect, room: Int, ground: Int, width w: Int, height h: Int, in context: CGContext) {
        func fill(_ x: Int, _ y: Int, _ width: Int = 1, _ height: Int = 1) {
            context.fill(CGRect(x:x,y:y,width:width,height:height))
        }
        switch effect {
        case .zeds(let age):
            func zed(x: Int, y: Int, size: Int, alpha: Double) {
                context.setFillColor(red:1,green:1,blue:1,alpha:max(0,alpha))
                fill(x,y,size)
                fill(x,y+size-1,size)
                for step in 1..<size-1 { fill(x+step,y+step) }
            }
            // A small letter leaves the head first, and a larger one follows it up.
            let x = min(room-7,room/2+w/2-3)
            let y = ground+h-4
            let large = max(4,room/8)
            zed(x:x+(age/6)%2,y:y+age/3,size:3,alpha:1-Double(age)/34)
            if age > 9 { zed(x:x-large-((age-9)/6)%2,y:y-1+(age-9)/3,size:large,alpha:1-Double(age-9)/26) }
        case .sparkles(let age):
            context.setFillColor(red:1,green:0.98,blue:0.7,alpha:max(0,1-Double(age)/14))
            let radius = w/2+2+age*room/40
            for (x, y) in [(-1.0,0.9),(1.0,0.9),(-0.9,0.2),(0.9,0.2),(-0.5,1.3),(0.5,1.3)] {
                let centerX = room/2+Int(x*Double(radius))
                let centerY = ground+h/2+Int(y*Double(radius)*0.6)
                fill(centerX-1,centerY,3,1)
                fill(centerX,centerY-1,1,3)
            }
        case .fly(let frame):
            let spot = flySpot(min(frame,flyCaught))
            let x = Int(spot.x*Double(room))
            let y = Int(spot.y*Double(room))
            let size = max(2,room/14)
            if frame >= flyCaught {
                // The tongue reaches the fly on its second frame and takes it back to the mouth.
                let reach = [0.6,1,0.6,0.25][frame-flyCaught]
                let mouthX = Double(room/2)
                let mouthY = Double(ground)+Double(h)*0.4
                let steps = room
                context.setFillColor(red:0.96,green:0.45,blue:0.55,alpha:1)
                for step in 0...steps {
                    let t = Double(step)/Double(steps)*reach
                    fill(Int(mouthX+(Double(x)-mouthX)*t),Int(mouthY+(Double(y)-mouthY)*t),size,size)
                }
            }
            if frame <= flyCaught+1 {
                context.setFillColor(red:0x20/255.0,green:0x24/255.0,blue:0x39/255.0,alpha:1)
                fill(x,y,size,size)
                context.setFillColor(red:1,green:1,blue:1,alpha:0.85)
                fill(frame.isMultiple(of:2) ? x-size/2-1 : x+size,y+size-1,max(1,size/2+1),max(1,size/2))
            }
        }
    }

    @MainActor private static var waters = [Int:CGColor]()
    // The most common water color of the hour, so the Dock still follows the time of day.
    @MainActor private static func water(hour: Int) -> CGColor {
        let sky = min(42,max(0,(hour-6)*3))
        if let cached = waters[sky] { return cached }
        var pixels = [UInt32](repeating:0,count:208*96)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data:bytes.baseAddress,width:208,height:96,bitsPerComponent:8,bytesPerRow:208*4,
                                    space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(tile("pond",sky),in:CGRect(x:0,y:0,width:208,height:96))
        }
        var tally = [UInt32:Int]()
        for pixel in pixels[(70*208)...] { tally[pixel,default:0] += 1 }
        let common = tally.max { ($0.value,$0.key) < ($1.value,$1.key) }!.key
        let color = CGColor(red:Double(common & 255)/255,green:Double(common >> 8 & 255)/255,
                            blue:Double(common >> 16 & 255)/255,alpha:1)
        waters[sky] = color
        return color
    }

    @MainActor static func portrait(stage: Int, hour: Int, idle: Idle, idleFrame: Int, look: Look,
                                    act: DockAct = .press) -> CGImage {
        // Pond play has no room here, so the Dock plays one of its own acts instead.
        let acting = idle == .swim
        let dock = acting ? act.pose(at:idleFrame,stage:stage) : DockPose()
        let type = dock.younger && stage > 0 ? stage-1 : stage
        let room = dockRooms[type]
        let w = idleWidths[type]
        let h = Int(Double(w)*(1.09 - 0.045*Double(type)))
        let pose = acting ? IdlePose() : idle.pose(at:idleFrame,width:w)
        let zoom = 1 + (Double(room)/Double(w)-1)*dock.near
        let width = 2*Int((Double(w)*zoom*dock.wide/2).rounded()) + pose.widen
        let height = Int((Double(h)*zoom*dock.tall).rounded())
        let ground = (room-h)/2
        let feet = ground + Int(((Double(room-height)/2-Double(ground))*dock.near).rounded()) + dock.dy + pose.y - 15
        let context = CGContext(data:nil,width:room,height:room,bitsPerComponent:8,bytesPerRow:0,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .none
        context.setShouldAntialias(false)
        context.setFillColor(water(hour:hour))
        context.fill(CGRect(x:0,y:0,width:room,height:room))
        let lift = max(0,pose.y-15)
        let shadow = max(6,w-2-lift)
        context.setFillColor(red:0,green:0.15,blue:0.2,alpha:0.25*dock.shadow*(1-dock.near))
        context.fillEllipse(in:CGRect(x:(room-shadow)/2+dock.dx,y:ground-1,width:shadow,height:max(3,w/6)))
        let frog = frog(type:type,blink:pose.blink || dock.blink,legs:pose.legs,lean:pose.sproutLean+dock.lean,look:look,
                        width:width,height:height,stretch:pose.stretch+dock.stretch)
        context.draw(frog.image,in:CGRect(x:room/2+dock.dx-width/2-frog.left,y:feet-frog.below,
                                          width:frog.image.width,height:frog.image.height))
        if let effect = dock.effect { drawEffect(effect,room:room,ground:ground,width:w,height:h,in:context) }
        if dock.flash {
            context.setFillColor(red:1,green:1,blue:1,alpha:0.75)
            context.fill(CGRect(x:0,y:0,width:room,height:room))
        }
        return context.makeImage()!
    }

    @MainActor static func dockImage(stage: Int, hour: Int, done: Bool, tick: Int, elapsed: Double? = nil,
                                     idle: Idle = .breathe, idleFrame: Int = 0, look: Look = Look(),
                                     act: DockAct = .press) -> NSImage {
        let crop: CGImage
        if elapsed == nil && !done && stage < 5 {
            crop = portrait(stage:stage,hour:hour,idle:idle,idleFrame:idleFrame,look:look,act:act)
        } else {
            let pond = scene(stage:stage,hour:hour,tick:tick,elapsed:elapsed,done:done,idle:idle,idleFrame:idleFrame,look:look)
            let size = elapsed != nil ? 92 : done ? 48 : 52
            let y = elapsed != nil ? 3 : done ? 48 : 28
            crop = pond.cropping(to:CGRect(x:pond.width/2-(size+1)/2,y:y,width:size,height:size))!
        }
        let icon = NSImage(size:NSSize(width:128,height:128))
        icon.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .none
        let rect = NSRect(x:10,y:10,width:108,height:108)
        NSBezierPath(roundedRect:rect,xRadius:24,yRadius:24).addClip()
        NSImage(cgImage:crop,size:rect.size).draw(in:rect)
        icon.unlockFocus()
        return icon
    }

    @MainActor static func dock(stage: Int, hour: Int, done: Bool, tick: Int, elapsed: Double? = nil,
                                idle: Idle = .breathe, idleFrame: Int = 0, look: Look = Look(), act: DockAct = .press) {
        NSApp.applicationIconImage = dockImage(stage:stage,hour:hour,done:done,tick:tick,
                                              elapsed:elapsed,idle:idle,idleFrame:idleFrame,look:look,act:act)
    }
}
