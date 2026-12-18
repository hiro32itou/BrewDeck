// アプリアイコン（1024×1024 の PNG）を描く。使い方: swift make_icon.swift <出力先.png>
// 図柄: 淡い青の地に、ウインドウと、その中のジョッキ。
import AppKit

let side = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"

func color(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { exit(1) }

// 以下は「左上が原点、アイコンの地が (40,40) から 130×130」の座標で描く。
// macOS のアイコンの枠に合わせ、地は 1024 のうち中央の 824 を占める。
let scale = 824.0 / 130.0
context.translateBy(x: 0, y: CGFloat(side))
context.scaleBy(x: 1, y: -1)
context.translateBy(x: 100, y: 100)
context.scaleBy(x: scale, y: scale)
context.translateBy(x: -40, y: -40)

func fill(_ path: CGPath, _ hex: UInt32) {
    context.addPath(path)
    context.setFillColor(color(hex))
    context.fillPath()
}
func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
}
func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ hex: UInt32) {
    fill(CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2), transform: nil), hex)
}

// 地
fill(rounded(40, 40, 130, 130, 29), 0xC9DDF2)

// ウインドウ（タイトルバーと中身）
let window = rounded(60, 62, 90, 86, 10)
context.saveGState()
context.addPath(window)
context.clip()
context.setFillColor(color(0xF2F6FB))
context.fill(CGRect(x: 60, y: 62, width: 90, height: 18))
context.setFillColor(color(0x3F6A99))
context.fill(CGRect(x: 60, y: 80, width: 90, height: 68))
context.restoreGState()
circle(72, 71, 3.5, 0xF09595)
circle(83, 71, 3.5, 0xFAC775)
circle(94, 71, 3.5, 0x97C459)

// ジョッキ（取っ手、本体、泡）
context.addPath(rounded(109, 110, 15, 16, 5))
context.setStrokeColor(color(0xF0AE45))
context.setLineWidth(4)
context.strokePath()
fill(rounded(91, 104, 24, 30, 4), 0xF0AE45)
fill(rounded(89, 101, 28, 7, 3.5), 0xFFFFFF)
circle(95, 101, 5.5, 0xFFFFFF)
circle(105, 98, 6.5, 0xFFFFFF)
circle(115, 101, 5.5, 0xFFFFFF)

guard let image = context.makeImage(),
      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
try data.write(to: URL(fileURLWithPath: output))
print("wrote", output)
