// Draws the real Apple symbols the app uses (tool/sym_names.txt) into one file for the iPhone build.
// It runs on the Mac that builds the app; Samsung builds never carry it and keep their own glyphs.
//
//   swift tool/sym_atlas.swift tool/sym_names.txt assets/sym/sym.bin
//
// File: "SYM1", count (u16); then for each: codepoint (u32), width and height in points at size 100
// (f32, f32), PNG length (u32), PNG (black on clear, a mask the app colours).
import AppKit
import Foundation

let args = CommandLine.arguments
guard args.count >= 3 else { print("usage: sym_atlas names.txt out.bin"); exit(1) }
let lines = (try? String(contentsOfFile: args[1], encoding: .utf8)) ?? ""
let pointSize: CGFloat = 72
let scale: CGFloat = 2

var out = Data("SYM1".utf8)
var entries: [(UInt32, Float, Float, Data)] = []
var missing: [String] = []

for line in lines.split(separator: "\n") {
  let parts = line.split(separator: "\t")
  guard parts.count >= 2 else { continue }
  // "m…": a Material mark, kept apart from the open glyphs by the top bit
  let key = String(parts[0])
  let isMat = key.hasPrefix("m")
  guard let raw = UInt32(isMat ? String(key.dropFirst()) : key, radix: 16) else { continue }
  let cp = isMat ? (raw | 0x80000000) : raw
  let name = String(parts[1])
  guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else {
    missing.append(name)
    continue
  }
  let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular, scale: .medium)
  guard let img = base.withSymbolConfiguration(cfg) else { missing.append(name); continue }
  let size = img.size
  let w = Int(ceil(size.width * scale)), h = Int(ceil(size.height * scale))
  guard w > 0, h > 0,
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
  else { missing.append(name); continue }
  rep.size = size
  NSGraphicsContext.saveGraphicsState()
  let ctx = NSGraphicsContext(bitmapImageRep: rep)!
  NSGraphicsContext.current = ctx
  let rect = NSRect(origin: .zero, size: size)
  img.draw(in: rect)
  // keep only the shape, in black: the app gives it its colour
  NSColor.black.set()
  rect.fill(using: .sourceIn)
  ctx.flushGraphics()
  NSGraphicsContext.restoreGraphicsState()
  guard let png = rep.representation(using: .png, properties: [:]) else { missing.append(name); continue }
  entries.append((cp, Float(size.width / pointSize * 100), Float(size.height / pointSize * 100), png))
}

func put<T>(_ v: T) { var x = v; withUnsafeBytes(of: &x) { out.append(contentsOf: $0) } }
put(UInt16(entries.count).littleEndian)
for (cp, w, h, png) in entries {
  put(cp.littleEndian)
  put(w.bitPattern.littleEndian)
  put(h.bitPattern.littleEndian)
  put(UInt32(png.count).littleEndian)
  out.append(png)
}
try! out.write(to: URL(fileURLWithPath: args[2]))
print("symbols drawn: \(entries.count), size \(out.count) bytes")
if !missing.isEmpty { print("not found (they keep the open glyph): \(missing.joined(separator: ", "))") }
