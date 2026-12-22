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
 }
}
