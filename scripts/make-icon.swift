// Renders the Landfall app icon, in the family style (dark tile, isometric grid, one orange block):
// a block coming in to land in the one empty slot of a 3×3 grid.
//
//   swift scripts/make-icon.swift flat <out.png> [size]   one flattened image (previews, README)
//   swift scripts/make-icon.swift icon <Landfall.icon>     Icon Composer document for macOS 26+:
//        full-bleed layers (ground, block) over a solid fill; the system adds the shape and shadow,
//        and actool derives the flat icns for older macOS.
import AppKit
import CoreGraphics

let cs = CGColorSpace(name: CGColorSpace.displayP3)!

func c(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [CGFloat((hex >> 16) & 0xff) / 255, CGFloat((hex >> 8) & 0xff) / 255,
                                         CGFloat(hex & 0xff) / 255, a])!
}

/// The design lives on a 1024 grid where the icon body spans 100…924.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let background: UInt32 = 0x1C1C1E

func canvas(_ size: CGFloat) -> CGContext {
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: size)
    ctx.scaleBy(x: 1, y: -1)  // y grows downward, like the design grid
    return ctx
}

/// Full-bleed: map the body (100…924) onto the whole canvas.
func fullBleed(_ ctx: CGContext, _ size: CGFloat) {
    let k = size / body.width
    ctx.scaleBy(x: k, y: k)
    ctx.translateBy(x: -body.minX, y: -body.minY)
}

func save(_ ctx: CGContext, _ url: URL) {
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

// MARK: - Isometric geometry

/// Plane coordinates (u to the front-right, v to the front-left), lifted by `z`, onto the 1024 grid.
let center = CGPoint(x: 512, y: 615), k: CGFloat = 112
func P(_ u: CGFloat, _ v: CGFloat, _ z: CGFloat = 0) -> CGPoint {
    CGPoint(x: center.x + (u - v) * k, y: center.y + (u + v) * k * 0.5 - z)
}

func poly(_ ctx: CGContext, _ pts: [CGPoint], _ color: CGColor) {
    ctx.beginPath()
    ctx.addLines(between: pts)
    ctx.closePath()
    ctx.setFillColor(color)
    ctx.fillPath()
}

let thickness: CGFloat = 26, gap: CGFloat = 0.07

func drawGround(_ ctx: CGContext) {
    // Back to front, so nearer tiles overlap farther ones.
    var cells: [(CGFloat, CGFloat)] = []
    for i in -1...1 { for j in -1...1 { cells.append((CGFloat(i), CGFloat(j))) } }
    cells.sort { $0.0 + $0.1 < $1.0 + $1.1 }
    for (i, j) in cells {
        let u0 = i - 0.5 + gap, u1 = i + 0.5 - gap, v0 = j - 0.5 + gap, v1 = j + 0.5 - gap
        let back = P(u0, v0), right = P(u1, v0), front = P(u1, v1), left = P(u0, v1)
        let down = { (p: CGPoint) in CGPoint(x: p.x, y: p.y + thickness) }
        if i == 0 && j == 0 {
            // The empty slot: a dark opening with its far walls showing.
            poly(ctx, [back, right, front, left], c(0x0E0E10))
            ctx.saveGState()
            ctx.beginPath(); ctx.addLines(between: [back, right, front, left]); ctx.closePath(); ctx.clip()
            poly(ctx, [back, right, down(right), down(back)], c(0x2E2E31))
            poly(ctx, [back, left, down(left), down(back)], c(0x3A3A3D))
            ctx.restoreGState()
            continue
        }
        poly(ctx, [left, front, down(front), down(left)], c(0x343437))
        poly(ctx, [front, right, down(right), down(front)], c(0x29292B))
        poly(ctx, [back, right, front, left], c(0x5A5A5E))
    }
}

let blockLift: CGFloat = 125, blockHeight: CGFloat = 150, half: CGFloat = 0.42

func drawBlock(_ ctx: CGContext) {
    let z0 = blockLift, z1 = blockLift + blockHeight
    let (u0, u1, v0, v1) = (-half, half, -half, half)
    // A warm glow in the slot below: where it lands.
    ctx.saveGState()
    let (g0, g1) = (-0.5 + gap, 0.5 - gap)
    ctx.beginPath(); ctx.addLines(between: [P(g0, g0), P(g1, g0), P(g1, g1), P(g0, g1)]); ctx.closePath(); ctx.clip()
    let s = P(0.1, 0.1)
    ctx.setFillColor(c(0xFF8A1A, 0.28))
    ctx.fillEllipse(in: CGRect(x: s.x - 70, y: s.y - 26, width: 140, height: 52))
    ctx.restoreGState()
    poly(ctx, [P(u0, v1, z1), P(u1, v1, z1), P(u1, v1, z0), P(u0, v1, z0)], c(0xFF8A1A))   // front-left face
    poly(ctx, [P(u1, v1, z1), P(u1, v0, z1), P(u1, v0, z0), P(u1, v1, z0)], c(0xE06F05))   // front-right face
    poly(ctx, [P(u0, v0, z1), P(u1, v0, z1), P(u1, v1, z1), P(u0, v1, z1)], c(0xFFFFFF))   // top
    // The glyph on top: an arrow pointing to the front corner — the way it's headed, down into the grid.
    let a: [(CGFloat, CGFloat)] = [(-0.065, -0.24), (0.065, -0.24), (0.065, 0.0), (0.17, 0.0), (0, 0.22), (-0.17, 0.0), (-0.065, 0.0)]
    // In plane terms "toward the viewer" is +u+v; rotate the arrow (drawn along +y) by 45°.
    let r = { (x: CGFloat, y: CGFloat) in P((y + x) / 1.414 * 1.25, (y - x) / 1.414 * 1.25, z1) }
    poly(ctx, a.map { r($0.0, $0.1) }, c(background))
}

// MARK: - Outputs

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "flat"

if mode == "icon" {
    let doc = URL(fileURLWithPath: args.count > 2 ? args[2] : "Resources/Landfall.icon")
    let assets = doc.appendingPathComponent("Assets")
    try? FileManager.default.removeItem(at: doc)
    try! FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
    for (name, draw) in [("ground", { drawGround($0) }), ("block", { drawBlock($0) })] as [(String, (CGContext) -> Void)] {
        let ctx = canvas(1024)
        fullBleed(ctx, 1024)
        draw(ctx)
        save(ctx, assets.appendingPathComponent("\(name).png"))
    }
    // Front to back, over the solid fill.
    let json = """
    {
      "fill" : { "solid" : "display-p3:0.10980,0.10980,0.11765,1.00000" },
      "groups" : [
        {
          "layers" : [ { "glass" : false, "image-name" : "block.png", "name" : "block" } ],
          "shadow" : { "kind" : "neutral", "opacity" : 0.5 }
        },
        {
          "layers" : [ { "glass" : false, "image-name" : "ground.png", "name" : "ground" } ],
          "shadow" : { "kind" : "neutral", "opacity" : 0.3 }
        }
      ],
      "supported-platforms" : { "squares" : "shared" }
    }
    """
    try! json.write(to: doc.appendingPathComponent("icon.json"), atomically: true, encoding: .utf8)
    print("wrote \(doc.path)")
} else {
    let out = URL(fileURLWithPath: args.count > 2 ? args[2] : "icon-1024.png")
    let S = CGFloat(args.count > 3 ? Double(args[3])! : 1024)
    let ctx = canvas(S)
    ctx.scaleBy(x: S / 1024, y: S / 1024)
    let squircle = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 28, color: c(0x000000, 0.35))
    ctx.addPath(squircle)
    ctx.setFillColor(c(background))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    drawGround(ctx)
    drawBlock(ctx)
    ctx.restoreGState()
    save(ctx, out)
    print("wrote \(out.path) (\(Int(S))px)")
}
