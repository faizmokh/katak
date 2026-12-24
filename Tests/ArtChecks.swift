import AppKit
@main struct ArtChecks {
 @MainActor static func main() throws {
  // The completed pond has no moving frog, isolating the background cycle.
  for hour in 0..<24 {
   let first = Art.scene(stage:0,hour:hour,tick:0,elapsed:nil,done:true)
   let second = Art.scene(stage:0,hour:hour,tick:11,elapsed:nil,done:true)
   let a = NSBitmapImageRep(cgImage:first)
   let b = NSBitmapImageRep(cgImage:second)
   var ripple = false
   for y in 0..<96 {
    for x in 0..<208 where a.colorAt(x:x,y:y) != b.colorAt(x:x,y:y) {
     precondition(y >= 65, "Sky moved during the idle cycle at hour \(hour)")
     ripple = true
    }
   }
   precondition(ripple, "Water animation stopped at hour \(hour)")
  }
  print("Stable sky and animated water passed for all 24 hours")
  for stage in 0..<5 {
   for motion in Art.Idle.allCases {
    var frames = [Data]()
    for frame in 0..<motion.frames {
     let image = Art.scene(stage:stage,hour:10,tick:0,elapsed:nil,done:false,idle:motion,idleFrame:frame)
     frames.append(NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!)
    }
    precondition(frames.first == frames.last, "Idle motion must return to its resting pose")
    let minimum = motion == .breathe ? 3 : motion == .hop ? 6 : 20
    precondition(Set(frames).count >= minimum, "\(motion.rawValue) lost distinct poses at stage \(stage)")
    if stage == 2 {
     for (frame, png) in frames.enumerated() {
      try png.write(to:URL(fileURLWithPath:"idle-\(motion)-\(String(format:"%02d",frame)).png"))
     }
    }
   }
  }
  print("All three idle animations rendered and returned to rest at all five growth stages")
  for (frame, legs) in [(6, Art.Legs.crouch), (8, .push), (12, .tuck), (16, .reach), (18, .crouch)] {
   precondition(Art.Idle.hop.pose(at:frame,width:34).legs == legs, "Hop lost a leg pose")
  }
  for (motion, impact) in [(Art.Idle.hop, 18), (.swim, 59)] {
   let contact = motion.pose(at:impact,width:34)
   let rebound = motion.pose(at:impact+3,width:34)
   let rest = motion.pose(at:impact+4,width:34)
   precondition(contact.blink && contact.padDrop > rebound.padDrop && rebound.padDrop < rest.padDrop)
   precondition(contact.y < rest.y && rebound.y > rest.y, "Frog and pad must settle together")
  }
  let restFrames = Art.Idle.restFrames
  precondition(Art.Idle.ambient(at:restFrames-1).motion == .breathe)
  precondition(Art.Idle.ambient(at:restFrames).motion == .swim)
  precondition(Art.Idle.ambient(at:restFrames+Art.Idle.swim.frames).motion == .breathe)
  let playBeats = [(15,33,48), (14,27,46), (16,32,47), (19,38,47), (20,23,46)]
  for (stage, width) in Art.idleWidths.enumerated() {
   let (entry, dive, crossing) = playBeats[stage]
   let splash = Art.Idle.swim.pose(at:entry,width:width)
   let submerged = Art.Idle.swim.pose(at:dive,width:width)
   let end = Art.Idle.swim.pose(at:crossing,width:width)
   precondition(splash.ripple?.strength == stage+1, "The splash must grow with the frog")
   precondition(splash.x < submerged.x && submerged.x < end.x)
   precondition(submerged.y < end.y && submerged.paddle == nil)
  }
  for (stage, width) in Art.idleWidths.enumerated() {
   for frame in 0..<Art.Idle.swim.frames {
    let pose = Art.Idle.swim.pose(at:frame,width:width)
    // The pad's far edge sits at row 19. Water effects reach five rows in front of the swim lane.
    precondition(pose.waterline.map { $0 >= 24 } ?? true, "The swim lane crossed the lily pad")
    precondition(pose.waterline != nil || !pose.wake, "A wake appeared without water")
   }
   // Every pose keeps a mirrored body and a closed outline at every size.
   let height = Int(Double(width)*(1.09 - 0.045*Double(stage)))
   // Patterns and species must not break the mirror or open the outline.
   for look in [Art.Look(), Art.Look(species:6,pattern:.spots), Art.Look(species:1,pattern:.stripes), Art.Look(species:7,pattern:.cap)] {
    for legs in [nil, Art.Legs.crouch, .push, .tuck, .reach] {
     for (widen, stretch) in [(0,0), (0,1), (2,-1), (4,-3)] {
      let frog = Art.frog(type:stage,blink:false,legs:legs,lean:0,look:look,width:width+widen,height:height,stretch:stretch)
      let image = NSBitmapImageRep(cgImage:frog.image)
      let outline = NSColor(red:0x20/255.0,green:0x24/255.0,blue:0x39/255.0,alpha:1)
      func alpha(_ x: Int, _ y: Int) -> CGFloat {
       (0..<image.pixelsWide).contains(x) && (0..<image.pixelsHigh).contains(y) ? image.colorAt(x:x,y:y)!.alphaComponent : 0
      }
      // The sprout is the only part drawn off center.
      let head = image.pixelsHigh*8/26+1
      for y in 0..<image.pixelsHigh {
       for x in 0..<image.pixelsWide where alpha(x,y) > 0 {
        if y > head {
         // Large glances sideways, so only the silhouette must match across the face.
         let mirror = image.pixelsWide-1-x
         precondition(alpha(mirror,y) > 0 && (y <= head*2 || image.colorAt(x:x,y:y) == image.colorAt(x:mirror,y:y)),
                      "Stage \(stage) lost its symmetry with \(String(describing:legs)) legs")
        }
        let edge = [(x-1,y), (x+1,y), (x,y-1), (x,y+1)].contains { alpha($0.0,$0.1) == 0 }
        let color = image.colorAt(x:x,y:y)!
        let dark = abs(color.redComponent-outline.redComponent) + abs(color.greenComponent-outline.greenComponent) < 0.02
        precondition(!edge || dark || y < head, "Stage \(stage) has an open outline at \(x),\(y) with \(String(describing:legs)) legs")
       }
      }
     }
    }
   }
  }
  print("Swim lane clears the pad, and every pose stays mirrored with a closed outline")
  precondition(Art.Idle.swim.pose(at:4,width:16).y > 15, "Tiny lost its opening skip")
  precondition(Art.Idle.swim.pose(at:18,width:60).widen > 4, "Absolute Unit lost its belly flop pose")
  for stage in 0..<5 {
   var images = Set<Data>()
   for frame in [0, 6, 8, 12, 16] {
    let icon = Art.dockImage(stage:stage,hour:10,done:false,tick:0,idle:.hop,idleFrame:frame)
    let png = NSBitmapImageRep(data:icon.tiffRepresentation!)!.representation(using:.png,properties:[:])!
    images.insert(png)
    try png.write(to:URL(fileURLWithPath:"dock-hop-\(stage)-\(frame).png"))
   }
   precondition(images.count == 5, "A hop pose disappeared in the Dock crop at stage \(stage)")
  }
  for stage in 0..<5 {
   var images = [Data]()
   // In the Dock, pond play becomes a leap against the glass: crouch, leap, impact, slide, peel, rest.
   for frame in [0, 4, 8, 11, 30, 47, Art.Idle.swim.frames-1] {
    let icon = Art.dockImage(stage:stage,hour:10,done:false,tick:0,idle:.swim,idleFrame:frame)
    let png = NSBitmapImageRep(data:icon.tiffRepresentation!)!.representation(using:.png,properties:[:])!
    images.append(png)
    try png.write(to:URL(fileURLWithPath:"dock-swim-\(stage)-\(frame).png"))
   }
   precondition(images.first == images.last && Set(images).count == 6, "The Dock press did not return to rest")
   let rep = NSBitmapImageRep(data:images[3])!
   let glass = rep.colorAt(x:rep.pixelsWide/2,y:rep.pixelsHigh*3/4)
   precondition(rep.colorAt(x:rep.pixelsWide*12/128,y:rep.pixelsHigh/2) != glass, "The pressed frog did not reach the edge of the Dock icon at stage \(stage)")
  }
  let last = Art.Idle.swim.frames-1
  let pressed = Art.DockAct.press.pose(at:20,stage:2)
  precondition(pressed.near == 1 && pressed.wide > 1 && pressed.tall < 1, "The frog no longer flattens against the glass")
  for stage in 0..<5 {
   for act in Art.DockAct.allCases {
    precondition(act.pose(at:last,stage:stage) == Art.DockPose(), "\(act.rawValue) did not end at rest")
    precondition(act == .pop || act.pose(at:0,stage:stage) == Art.DockPose(), "\(act.rawValue) did not start at rest")
    var frames = Set<Data>()
    for frame in 0...last {
     let icon = Art.dockImage(stage:stage,hour:act == .sleepy ? 22 : 10,done:false,tick:0,idle:.swim,idleFrame:frame,act:act)
     let png = NSBitmapImageRep(data:icon.tiffRepresentation!)!.representation(using:.png,properties:[:])!
     frames.insert(png)
     if stage == 2 && frame % 6 == 0 {
      try png.write(to:URL(fileURLWithPath:"dock-\(act)-\(String(format:"%02d",frame)).png"))
     }
    }
    precondition(frames.count >= 6, "\(act.rawValue) lost distinct Dock frames at stage \(stage)")
   }
  }
  precondition(Art.DockAct.pop.pose(at:0,stage:2).younger && !Art.DockAct.pop.pose(at:28,stage:2).younger, "The growth pop no longer changes frogs")
  precondition(Art.DockAct.sleepy.pose(at:20,stage:2).blink && Art.DockAct.sleepy.pose(at:20,stage:2).effect != nil, "The sleepy frog lost its closed eyes or its letters")
  precondition(Art.DockAct.peek.pose(at:15,stage:2).dy < -Art.dockRooms[2]/2, "The peeking frog no longer ducks out of the icon")
  for hour in 0..<24 {
   let acts = Set((0..<12).map { Art.DockAct.ambient(cycle:$0,hour:hour) })
   let night = hour >= 21 || hour < 6
   precondition(!acts.contains(.pop), "A growth pop played without growth")
   precondition(night ? acts == [.sleepy] : !acts.contains(.sleepy), "The frog sleeps at the wrong hour")
   precondition(acts.contains(.tap) == (hour >= 16 && !night), "The glass tap plays at the wrong hour")
  }
  print("All seven Dock acts rendered at all five growth stages and follow the hour")
  print("Hop and the press against the glass passed in all five Dock portraits")
  var count = 0
  for stage in 0..<10 {
   for i in -1..<(stage < 5 ? Art.counts[stage] : 128) {
    let image = Art.scene(stage:stage,hour:10,tick:0,elapsed:i < 0 ? nil : Double(i)*(stage < 5 ? 0.05 : 0.07)+0.001,done:false)
    precondition(image.width >= 208 && image.height >= 96)
    if i == -1 || i == 49 {
     let bytes = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!
     try bytes.write(to:URL(fileURLWithPath:"test-\(stage)-\(i).png"))
    }
    count += 1
   }
  }
  print("Rendered \(count) frames")
  // The window art keeps the scene intact, reaches the requested height, and fades only its last rows.
  for stage in 0..<10 {
   let scene = Art.scene(stage:stage,hour:10,tick:0,elapsed:nil,done:false)
   let plain = NSBitmapImageRep(cgImage:Art.window(scene,rows:152,fade:false,tick:0))
   let faded = NSBitmapImageRep(cgImage:Art.window(scene,rows:152,fade:true,tick:0))
   let source = NSBitmapImageRep(cgImage:scene)
   let inset = (scene.width-208)/2
   precondition(plain.pixelsWide == 208 && plain.pixelsHigh == 152)
   for x in 0..<208 {
    for y in stride(from:0,to:scene.height,by:5) {
     // Boss sheets carry another color space tag, so compare the components.
     let a = plain.colorAt(x:x,y:y)!, b = source.colorAt(x:x+inset,y:y)!
     precondition(abs(a.redComponent-b.redComponent) + abs(a.greenComponent-b.greenComponent) + abs(a.blueComponent-b.blueComponent) < 0.02)
    }
    for y in 0..<152 { precondition(plain.colorAt(x:x,y:y)!.alphaComponent == 1) }
    precondition(faded.colorAt(x:x,y:135)!.alphaComponent == 1)
   }
   precondition((0..<208).filter { faded.colorAt(x:$0,y:151)!.alphaComponent == 0 }.count > 190)
   try faded.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"window-\(stage).png"))
  }
  print("Window art passed for all 10 frogs")
  // Every task maps to one of the looks, and the two seed bytes choose independently.
  precondition(Set((0..<65536).map { Art.Look(seed:$0) }).count == Art.species.count*Art.Pattern.allCases.count)
  precondition(Art.Look(seed:0x0103) == Art.Look(species:3,pattern:.spots) && Art.Look(seed:0) == Art.Look())
  func png(_ image: CGImage) -> Data { NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])! }
  for stage in 0..<5 {
   var idle = Set<Data>(), eating = Set<Data>(), finished = Set<Data>()
   for species in Art.species.indices {
    for pattern in Art.Pattern.allCases {
     let look = Art.Look(species:species,pattern:pattern)
     let resting = Art.scene(stage:stage,hour:10,tick:0,elapsed:nil,done:false,look:look)
     idle.insert(png(resting))
     eating.insert(png(Art.scene(stage:stage,hour:10,tick:0,elapsed:1,done:false,look:look)))
     finished.insert(png(Art.scene(stage:stage,hour:10,tick:0,elapsed:nil,done:true,look:look)))
     // A look repaints the frog and nothing else. The pad and water below it keep their colors.
     let plain = NSBitmapImageRep(cgImage:Art.scene(stage:stage,hour:10,tick:0,elapsed:nil,done:false))
     let dyed = NSBitmapImageRep(cgImage:resting)
     for x in 0..<208 {
      for y in 84..<96 { precondition(plain.colorAt(x:x,y:y) == dyed.colorAt(x:x,y:y), "A look recolored the pond") }
     }
    }
   }
   // Tiny drops the rows that carry some marks, so only the larger frogs must show every pattern.
   let looks = Art.species.count*Art.Pattern.allCases.count
   precondition(idle.count >= (stage == 0 ? Art.species.count*2 : looks), "Looks collapsed while idle at stage \(stage)")
   precondition(eating.count >= (stage == 0 ? Art.species.count*2 : looks), "Looks collapsed while eating at stage \(stage)")
   precondition(finished.count == 1, "The finished pond must not depend on the look")
  }
  for stage in 5..<10 {
   let plain = png(Art.scene(stage:stage,hour:10,tick:0,elapsed:1,done:false))
   precondition(plain == png(Art.scene(stage:stage,hour:10,tick:0,elapsed:1,done:false,look:Art.Look(species:2,pattern:.cap))), "Bosses keep their own look")
  }
  // One sheet per moment at stage 2. Rows are patterns and columns are species.
  for (label, elapsed) in [("idle", nil as Double?), ("eat", 1.0)] {
   let sheet = CGContext(data:nil,width:104*8,height:96*4,bitsPerComponent:8,bytesPerRow:0,
                         space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
   for (row, pattern) in Art.Pattern.allCases.enumerated() {
    for species in Art.species.indices {
     let scene = Art.scene(stage:2,hour:10,tick:0,elapsed:elapsed,done:false,look:Art.Look(species:species,pattern:pattern))
     sheet.draw(scene.cropping(to:CGRect(x:52,y:0,width:104,height:96))!,in:CGRect(x:species*104,y:(3-row)*96,width:104,height:96))
    }
   }
   try png(sheet.makeImage()!).write(to:URL(fileURLWithPath:"looks-\(label).png"))
  }
  print("All \(Art.species.count*Art.Pattern.allCases.count) looks render while idle and eating, and leave the pond, finished scene, and bosses alone")
  // The short pond reactions change the idle scene while they run and leave no trace once they end.
  for stage in 0..<5 {
   func idle(flinch: Int? = nil, sparkle: Int? = nil, ripples: [(x: Int, y: Int, frame: Int)] = []) -> Data {
    png(Art.scene(stage:stage,hour:10,tick:0,elapsed:nil,done:false,flinch:flinch,sparkle:sparkle,ripples:ripples))
   }
   let rest = idle()
   for frame in 0..<Art.flinchFrames { precondition(idle(flinch:frame) != rest, "The flinch lost frame \(frame) at stage \(stage)") }
   precondition(idle(flinch:Art.flinchFrames) == rest, "The flinch must end at rest")
   precondition(png(Art.scene(stage:stage,hour:10,tick:0,elapsed:nil,done:false,idle:.hop,idleFrame:10,flinch:0))
                == png(Art.scene(stage:stage,hour:10,tick:0,elapsed:nil,done:false,idle:.hop,idleFrame:10)), "A flinch must not interrupt a hop")
   for frame in 0..<Art.sparkleFrames-1 { precondition(idle(sparkle:frame) != rest, "Growth sparkles vanished early") }
   for frame in 0..<Art.rippleFrames-1 { precondition(idle(ripples:[(x:30,y:20,frame:frame)]) != rest, "A click ripple vanished early") }
   precondition(idle(ripples:[(x:30,y:20,frame:Art.rippleFrames)]) == rest, "A click ripple must end")
  }
  let bloom = (0..<Art.wiltFrames).map { png(Art.scene(stage:0,hour:10,tick:0,elapsed:nil,done:true,wilt:$0)) }
  precondition(bloom[0] == png(Art.scene(stage:0,hour:10,tick:0,elapsed:nil,done:true)), "The finished flower changed")
  precondition(Set(bloom).count >= 5, "The closing flower lost frames")
  precondition(png(Art.scene(stage:0,hour:10,tick:0,elapsed:nil,done:true,wilt:99)) == bloom.last, "Wilting must stop at the bud")
  try png(Art.scene(stage:2,hour:10,tick:0,elapsed:nil,done:false,flinch:0,sparkle:3,ripples:[(x:30,y:20,frame:2)])).write(to:URL(fileURLWithPath:"reactions.png"))
  try bloom.last!.write(to:URL(fileURLWithPath:"wilt-last.png"))
  print("Flinch, growth sparkles, click ripples, and the closing flower passed")
 }
}
