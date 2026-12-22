import SwiftUI
import AppKit

enum Art {
    static let names = ["Tiny", "Small", "Chubby", "Large", "Absolute Unit", "Frog King", "Ancient Toad", "Demon Frog", "Retired Frog", "Kaiju Frog"]
    static let counts = [47, 52, 58, 85, 127]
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

    // Draw onto a small integer grid. Both the window and Dock scale this without smoothing.
    @MainActor static func scene(stage: Int, hour: Int, tick: Int, elapsed: Double?, done: Bool) -> CGImage {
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
        let index = done ? counts[0]-1 : elapsed.map { min(counts[type]-1, Int($0 / 0.05)) } ?? 0
        let action = tile("eat\(type)",index)
        if elapsed == nil && !done {
            let pad = action.cropping(to: CGRect(x:0,y:83,width:104,height:13))!
            context.draw(pad,in:CGRect(x:52,y:0,width:104,height:13))
            context.setFillColor(red:0.49,green:0.74,blue:0.3,alpha:1)
            context.fillEllipse(in:CGRect(x:71,y:11,width:66,height:8))
            let w = [16,24,34,44,60][type]
            let h = Int(Double(w)*(1.09 - 0.045*Double(type))) + (tick%20 < 9 ? 1 : 0)
            context.draw(tile("idle\(type)",tick%54),in:CGRect(x:104-w/2,y:15,width:w,height:h))
        } else {
            context.draw(action,in:CGRect(x:52,y:0,width:104,height:96))
            if type == 4 && (77...111).contains(index) {
                context.draw(action.cropping(to:CGRect(x:103,y:0,width:1,height:96))!,in:CGRect(x:156,y:0,width:52,height:96))
            }
        }
        return context.makeImage()!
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
    @MainActor static func dock(stage: Int, hour: Int, done: Bool, tick: Int, elapsed: Double? = nil) {
        let img = scene(stage:stage,hour:hour,tick:tick,elapsed:elapsed,done:done)
        let size = elapsed != nil ? 92 : done ? 48 : stage >= 5 ? 52 : 62
        let y = elapsed != nil ? 3 : done ? 48 : stage >= 5 ? 28 : max(0, 28-stage*6)
        let crop = img.cropping(to:CGRect(x:(img.width-size)/2,y:y,width:size,height:size))!
        let icon = NSImage(size:NSSize(width:128,height:128))
        icon.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .none
        let rect = NSRect(x:10,y:10,width:108,height:108)
        NSBezierPath(roundedRect:rect,xRadius:24,yRadius:24).addClip()
        NSImage(cgImage:crop,size:rect.size).draw(in:rect)
        icon.unlockFocus()
        NSApp.applicationIconImage = icon
    }
}
