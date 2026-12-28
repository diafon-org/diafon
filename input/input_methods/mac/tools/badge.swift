// The keyboard's icon for the input menu, the menu bar and the keyboard switcher:
// a PDF, 22 x 16 pt as the system's own (US, HU). All of the icon is drawn here,
// the frame included: a filled rounded frame with the mark cut out of it (two dots
// and the stroke below them, docs/logo/mark.svg), in one colour, so the system
// tints it for the highlight and the dark menu bar (TISIconIsTemplate).
//
// Usage: swift tools/badge.swift <out directory> <name> …
import CoreGraphics
import Foundation

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
let W: CGFloat = 22, H: CGFloat = 16, markHeight: CGFloat = 11
// the mark's drawing is y down, 712 high, centred on 460, 450
let s = markHeight / 712
let place = CGAffineTransform(translationX: W / 2, y: H / 2).scaledBy(x: s, y: -s).translatedBy(x: -460, y: -450)

for name in CommandLine.arguments.dropFirst(2) {
    var box = CGRect(x: 0, y: 0, width: W, height: H)
    guard let ctx = CGContext(dir.appendingPathComponent(name + ".pdf") as CFURL, mediaBox: &box, nil) else { exit(1) }
    ctx.beginPDFPage(nil)
    let path = CGMutablePath()       // what is cut out of the frame
    for cx in [322.0, 598.0] as [CGFloat] {
        path.addEllipse(in: CGRect(x: cx - 99.36, y: 193.2 - 99.36, width: 198.72, height: 198.72), transform: place)
    }
    let stroke = CGMutablePath()
    stroke.move(to: CGPoint(x: 528.6, y: 421.4))
    stroke.addArc(center: CGPoint(x: 579.6, y: 450.8), radius: 58.88, startAngle: atan2(421.4 - 450.8, 528.6 - 579.6),
                  endAngle: atan2(480.2 - 450.8, 630.6 - 579.6), clockwise: false)
    stroke.addCurve(to: CGPoint(x: 338.0, y: 737.1), control1: CGPoint(x: 571.9, y: 588.0), control2: CGPoint(x: 452.2, y: 692.2))
    stroke.addArc(center: CGPoint(x: 314.7, y: 673.1), radius: 68.08, startAngle: atan2(737.1 - 673.1, 338.0 - 314.7),
                  endAngle: atan2(609.1 - 673.1, 291.4 - 314.7), clockwise: false)
    stroke.addCurve(to: CGPoint(x: 528.6, y: 421.4), control1: CGPoint(x: 407.7, y: 570.0), control2: CGPoint(x: 464.6, y: 526.1))
    stroke.closeSubpath()
    path.addPath(stroke, transform: place)
    ctx.addPath(CGPath(roundedRect: box, cornerWidth: 3.6, cornerHeight: 3.6, transform: nil).subtracting(path, using: .winding))
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.fillPath()
    ctx.endPDFPage()
    ctx.closePDF()
}
