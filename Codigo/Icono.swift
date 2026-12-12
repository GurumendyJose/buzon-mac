import SwiftUI
import AppKit

struct Logo: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius:195,style:.continuous)
                .fill(LinearGradient(colors:[Color(red:0.12,green:0.2,blue:0.34),Color(red:0.04,green:0.07,blue:0.15)],startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius:195,style:.continuous).strokeBorder(.white.opacity(0.12),lineWidth:6))
                .frame(width:834,height:834).shadow(color:.black.opacity(0.26),radius:18,y:14)
            RoundedRectangle(cornerRadius:72,style:.continuous)
                .fill(LinearGradient(colors:[Color(red:0.65,green:0.94,blue:1),Color(red:0.24,green:0.72,blue:1)],startPoint:.top,endPoint:.bottom))
                .frame(width:530,height:380).offset(y:18)
            Path { path in
                path.move(to:CGPoint(x:250,y:395))
                path.addLine(to:CGPoint(x:468,y:556))
                path.addQuadCurve(to:CGPoint(x:556,y:556),control:CGPoint(x:512,y:590))
                path.addLine(to:CGPoint(x:774,y:395))
            }.stroke(Color(red:0.07,green:0.14,blue:0.25),style:StrokeStyle(lineWidth:34,lineCap:.square))
            Circle().fill(Color(red:0.32,green:0.97,blue:0.81)).frame(width:170,height:170).overlay(Circle().stroke(Color(red:0.085,green:0.135,blue:0.23),lineWidth:32)).offset(x:235,y:-169)
        }.frame(width:1024,height:1024)
    }
}
func chunk(_ tag: String, _ content:Data) -> Data {
    var length = UInt32(content.count + 8).bigEndian
    return Data(tag.utf8) + withUnsafeBytes(of:&length) { Data($0) } + content
}
var payload = Data()
for (tag,size) in [("icp4",16),("icp5",32),("icp6",64),("ic07",128),("ic08",256),("ic09",512),("ic10",1024),("ic11",32),("ic12",64),("ic13",256),("ic14",512)] {
    let renderer = ImageRenderer(content:Logo())
    renderer.scale = CGFloat(size) / 1024
    let png = NSBitmapImageRep(cgImage:renderer.cgImage!).representation(using:.png,properties:[:])!
    payload.append(chunk(tag,png))
}
let output = URL(fileURLWithPath:CommandLine.arguments[1])
try chunk("icns",payload).write(to:output)
guard NSImage(contentsOf:output) != nil else { fatalError("Icono no válido") }
