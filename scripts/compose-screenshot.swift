import AppKit
// compose <out.png> <title> <subtitle> <image>...   (one image: a window; several: a stack of toasts)
let a = CommandLine.arguments
let out = a[1], title = a[2], sub = a[3], imgs = a[4...].compactMap { NSImage(contentsOfFile: $0) }
let W: CGFloat = 1440, H: CGFloat = 900
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: W, height: H)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGradient(colors: [NSColor(red: 0.06, green: 0.09, blue: 0.16, alpha: 1), NSColor(red: 0.05, green: 0.23, blue: 0.30, alpha: 1)])!
    .draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -60)
func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, top: CGFloat) {
    let p = NSMutableParagraphStyle(); p.alignment = .center
    let str = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: p])
    let h = str.boundingRect(with: NSSize(width: W - 200, height: 400), options: [.usesLineFragmentOrigin]).height
    str.draw(with: NSRect(x: 100, y: H - top - h, width: W - 200, height: h), options: [.usesLineFragmentOrigin])
}
text(title, 46, .bold, .white, top: 56)
text(sub, 21, .regular, NSColor(white: 0.82, alpha: 1), top: 122)
let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.55); shadow.shadowBlurRadius = 34; shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.set()
let areaTop: CGFloat = 186, areaH = H - areaTop - 40
if imgs.count == 1 {
    let i = imgs[0]; let s = min(1, (W - 160) / i.size.width, areaH / i.size.height)
    let w = i.size.width * s, h = i.size.height * s
    i.draw(in: NSRect(x: (W - w) / 2, y: H - areaTop - h - max(0, (areaH - h) / 2) * 0.4, width: w, height: h))
} else {
    var y = H - areaTop - 10
    for i in imgs { y -= i.size.height; i.draw(in: NSRect(x: (W - i.size.width) / 2, y: y, width: i.size.width, height: i.size.height)); y -= 14 }
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print(out)
