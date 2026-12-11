// Draws the priest for one pose at one moment. No clock inside: `PriestView` feeds it time,
// the gallery and the icon script feed it fixed times.
//
// He is drawn as one opaque alpha mask in a 100 x 100 design space, then filled with the
// foreground style, so he is exactly the text colour in dark and light and overlapping parts
// never look denser. Features (eyes, mouth, collar, the gaps between parts) are holes cut with
// `destinationOut`, so they show whatever is behind him.
import SwiftUI

struct PriestFigure: View {
    var pose: PriestPose
    /// Seconds; only differences matter. Ignored when `motion` is false.
    var time: Double
    /// False: a still pose (Reduce Motion, icon).
    var motion: Bool = true
    var size: CGFloat = 96

    var body: some View {
        Rectangle()
            .fill(.foreground)
            .mask {
                Canvas(rendersAsynchronously: false) { context, _ in
                    PriestDrawing(pose: pose, time: time, motion: motion, size: size).draw(in: context)
                }
            }
            .frame(width: size, height: size)
    }
}

/// The drawing itself, in design units (the canvas is scaled to 100 x 100).
struct PriestDrawing {
    var pose: PriestPose
    var time: Double
    var motion: Bool
    var size: CGFloat

    private var scale: CGFloat { size / 100 }
    /// Line weight: about 2.3 units, never thinner than 1 pt.
    fileprivate var lw: CGFloat { max(2.3, 1.0 / scale) }
    /// The gap that separates overlapping parts.
    private var gap: CGFloat { max(1.5, 0.75 / scale) }
    /// Below this size the finest details (buttons, eye bags, book spine) are left out.
    fileprivate var detailed: Bool { size >= 56 }

    // MARK: Motion

    private var t: Double { motion ? time.truncatingRemainder(dividingBy: 100_000) : 0 }

    fileprivate func wave(_ period: Double, _ phase: Double = 0) -> Double {
        motion ? sin((t / period + phase) * 2 * .pi) : 0
    }

    /// Repeating 0...1 ramp; `still` is used when there is no motion.
    fileprivate func ramp(_ period: Double, _ phase: Double = 0, still: Double) -> Double {
        guard motion else { return still }
        let x = t / period + phase
        return x - floor(x)
    }

    /// 0...1 lid closure for a slow, tired blink every 4-7 seconds.
    fileprivate var blink: Double {
        guard motion else { return 0 }
        let period = 5.3
        let n = floor(t / period)
        let jitter = Self.hash(n) * 2.2
        let local = t - n * period - jitter
        let duration = 0.26
        guard local > 0, local < duration else { return 0 }
        return sin(local / duration * .pi)
    }

    private static func hash(_ n: Double) -> Double {
        let x = sin(n * 12.9898 + 4.1414) * 43758.5453
        return x - floor(x)
    }

    // MARK: Drawing

    func draw(in canvas: GraphicsContext) {
        canvas.drawLayer { root in
            root.scaleBy(x: scale, y: scale)
            var ctx = root
            let lean = pose.tilt + 1.1 * wave(7.3)
            ctx.translateBy(x: 50, y: 96)
            ctx.rotate(by: .degrees(lean))
            ctx.translateBy(x: -50, y: -96)
            Ink(ctx: ctx, gap: gap).drawPriest(self)
        }
    }

    fileprivate var breath: Double { (wave(4.6) + 1) / 2 }
}

/// Small drawing helpers: solid parts (with a gap cut around them) and holes.
private struct Ink {
    var ctx: GraphicsContext
    var gap: CGFloat

    func solid(_ path: Path, _ weight: Double = 1, gapped: Bool = true) {
        guard weight > 0.001 else { return }
        if gapped {
            var cut = ctx
            cut.blendMode = .destinationOut
            cut.opacity = weight
            cut.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: gap * 2, lineCap: .round, lineJoin: .round))
        }
        var fill = ctx
        fill.opacity = weight
        fill.fill(path, with: .color(.black))
    }

    func line(_ path: Path, width: CGFloat, _ weight: Double = 1, gapped: Bool = true) {
        solid(path.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)), weight, gapped: gapped)
    }

    func hole(_ path: Path, _ weight: Double = 1) {
        guard weight > 0.001 else { return }
        var cut = ctx
        cut.blendMode = .destinationOut
        cut.opacity = weight
        cut.fill(path, with: .color(.black))
    }

    func holeLine(_ path: Path, width: CGFloat, _ weight: Double = 1) {
        hole(path.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)), weight)
    }

    // MARK: The priest

    func drawPriest(_ d: PriestDrawing) {
        let p = d.pose
        let lw = d.lw
        let breath = d.breath
        let up = CGAffineTransform(translationX: 0, y: -0.7 * breath)

        // Cassock: a little bell, breathing from the feet.
        let chest = CGAffineTransform(translationX: 50, y: 96).scaledBy(x: 1, y: 1 + 0.014 * breath).translatedBy(x: -50, y: -96)
        solid(Self.cassock.applying(chest), gapped: false)
        if d.detailed {
            for y in [75.0, 81.5, 88.0] {
                hole(Path(ellipseIn: CGRect(x: 49, y: y - 1 * breath * 0.6, width: 2, height: 2)))
            }
        }

        // Head, with the white tab of the collar showing under the chin.
        let head = Path(roundedRect: CGRect(x: 28, y: 22, width: 44, height: 39), cornerRadius: 16, style: .continuous).applying(up)
        solid(head)
        hole(Path(roundedRect: CGRect(x: 45.5, y: 61.2, width: 9, height: 5.2), cornerRadius: 1.4).applying(up))

        drawFace(d, up: up)
        drawHat(d, up: up)
        drawArmsAndProps(d, up: up)

        // Worry: a sweat drop sliding down beside the head.
        if p.sweat > 0.001 {
            let s = d.ramp(2.4, 0, still: 0.35)
            let fade = min(1, s * 5) * min(1, (1 - s) * 4)
            solid(Self.drop(at: CGPoint(x: 77, y: 33 + s * 7), r: 2.3).applying(up), p.sweat * fade)
        }

        // Failure: a soot scribble on the cheek and a few puffs of smoke off the hat.
        if p.smudge > 0.001 {
            var scribble = Path()
            scribble.move(to: CGPoint(x: 60.5, y: 55.5))
            scribble.addLine(to: CGPoint(x: 65.5, y: 53))
            scribble.addLine(to: CGPoint(x: 62, y: 58))
            scribble.addLine(to: CGPoint(x: 67, y: 55.5))
            holeLine(scribble.applying(up), width: lw * 0.7, p.smudge)
        }
        if p.smoke > 0.001 {
            for i in 0..<2 {
                let s = d.ramp(3.6, Double(i) / 2, still: [0.2, 0.7][i])
                let r = 1.3 + 1.7 * s
                let c = CGPoint(x: 35 - 9 * s + 1.2 * sin(s * 5 + Double(i)), y: 16 - 12 * s)
                let fade = min(1, s * 4) * min(1, (1 - s) * 2.5)
                solid(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), p.smoke * fade * 0.7, gapped: false)
            }
        }
    }

    private func drawFace(_ d: PriestDrawing, up: CGAffineTransform) {
        let p = d.pose
        let lw = d.lw
        let gx = p.gazeX * 2.6 + 0.4 * d.wave(9.1)
        let gy = p.gazeY * 2.0
        let blink = d.blink
        let eyeW: CGFloat = 5.6
        let eyeH: CGFloat = 10
        // Pill eyes squash as the happy arcs grow; they overlap a little so a blend never goes blank.
        let arcIn = max(0, 1 - 1.6 * p.arc)
        let arcOut = max(0, 1.6 * p.arc - 0.6)

        for (cx, lid) in [(41.0, p.lidL), (59.0, p.lidR)] {
            let x = cx + gx
            let bottom = 46.5 + gy
            let shut = lid + (1 - lid) * blink
            if arcIn > 0 {
                // A pill with its top shaved off by a heavy lid.
                let visible = max(lw * 0.85, eyeH * (1 - shut) * arcIn)
                let r = min(eyeW / 2, visible / 2)
                let eye = Path(
                    roundedRect: CGRect(x: x - eyeW / 2, y: bottom - visible, width: eyeW, height: visible),
                    cornerRadii: RectangleCornerRadii(topLeading: min(0.9, r), bottomLeading: r, bottomTrailing: r, topTrailing: min(0.9, r)))
                hole(eye.applying(up))
                if d.detailed && arcIn > 0.5 && shut < 0.9 {
                    var bag = Path()
                    bag.move(to: CGPoint(x: x - 2.6, y: bottom + 2.2))
                    bag.addQuadCurve(to: CGPoint(x: x + 2.6, y: bottom + 2.2), control: CGPoint(x: x, y: bottom + 3.6))
                    holeLine(bag.applying(up), width: lw * 0.45, 0.9)
                }
            }
            if arcOut > 0 {
                var arc = Path()
                arc.move(to: CGPoint(x: x - 3.2, y: bottom - 2))
                arc.addQuadCurve(to: CGPoint(x: x + 3.2, y: bottom - 2), control: CGPoint(x: x, y: bottom - 2 - 6 * arcOut))
                holeLine(arc.applying(up), width: lw)
            }
        }

        if p.brow > 0.001 {
            var brows = Path()
            brows.move(to: CGPoint(x: 37.2 + gx, y: 35.6))
            brows.addLine(to: CGPoint(x: 43.8 + gx, y: 33.2))
            brows.move(to: CGPoint(x: 56.2 + gx, y: 33.2))
            brows.addLine(to: CGPoint(x: 62.8 + gx, y: 35.6))
            holeLine(brows.applying(up), width: lw * 0.85, p.brow)
        }

        // The lopsided smirk (or a chanting "o").
        let mx = 52.5 + gx * 0.4
        let my = 54.0 + gy * 0.25
        let lineW = p.mouthW * max(0, 1 - 2 * p.mouthO)
        if lineW > 0.2 {
            var mouth = Path()
            mouth.move(to: CGPoint(x: mx - lineW / 2, y: my + p.mouthSkew / 2))
            mouth.addQuadCurve(to: CGPoint(x: mx + lineW / 2, y: my - p.mouthSkew / 2), control: CGPoint(x: mx + 0.6, y: my + p.mouthCurve * 2))
            holeLine(mouth.applying(up), width: lw)
        }
        let o = max(0, 2 * p.mouthO - 1)
        if o > 0 {
            let h = (2.6 + 1.3 * (d.wave(1.7) + 1) / 2) * o
            let w = 3.4 * o
            hole(Path(ellipseIn: CGRect(x: mx - w / 2, y: my - h / 2, width: w, height: h)).applying(up))
        }
    }

    private func drawHat(_ d: PriestDrawing, up: CGAffineTransform) {
        let p = d.pose
        // A saturno: a wide round brim and a low dome.
        var hat = Path(roundedRect: CGRect(x: 21, y: 19.5, width: 58, height: 6.5), cornerRadius: 3.25)
        var dome = Path()
        dome.addArc(center: CGPoint(x: 50, y: 21.5), radius: 12, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        dome.closeSubpath()
        hat.addPath(dome)
        let pivot = CGPoint(x: 50, y: 23)
        let place = CGAffineTransform(translationX: pivot.x + p.hatDX, y: pivot.y + p.hatDY)
            .rotated(by: (p.hatTilt + 0.6 * d.wave(7.3, 0.25)) * .pi / 180)
            .translatedBy(x: -pivot.x, y: -pivot.y)
        solid(hat.applying(place).applying(up))
        // A band where the dome meets the brim.
        if d.detailed {
            var band = Path()
            band.move(to: CGPoint(x: 39.5, y: 17.4))
            band.addLine(to: CGPoint(x: 60.5, y: 17.4))
            holeLine(band.applying(place).applying(up), width: d.lw * 0.6)
        }
    }

    private func drawArmsAndProps(_ d: PriestDrawing, up: CGAffineTransform) {
        let p = d.pose
        let lw = d.lw
        var left = CGPoint(x: p.lx, y: p.ly)
        var right = CGPoint(x: p.rx, y: p.ry)

        // Ritual: the book bobs, the right hand signs a small cross in the air.
        let bob = -1.2 * (d.wave(2.3) + 1) / 2
        left.y += bob * p.bookUp
        let sign = d.ramp(3.4, 0, still: 0.3)
        let sx = sign < 0.5 ? 0 : -2.4 * cos((sign - 0.5) * 2 * .pi)
        let sy = sign < 0.5 ? -2.4 * cos(sign * 2 * .pi) : 0
        right.x += sx * p.cross
        right.y += sy * p.cross
        // The tea is lifted now and then.
        let sip = (d.wave(5.5) + 1) / 2 * 1.2
        right.y -= sip * p.cup

        let shoulderL = CGPoint(x: 35, y: 68)
        let shoulderR = CGPoint(x: 65, y: 68)

        // The book hugged to the chest goes under the sleeves.
        if p.bookHug > 0.001 {
            solid(Self.book(center: CGPoint(x: 50, y: 78.5), tilt: -7, detailed: d.detailed, lw: lw).body, p.bookHug)
            hole(Self.book(center: CGPoint(x: 50, y: 78.5), tilt: -7, detailed: d.detailed, lw: lw).marks, p.bookHug)
        }

        for (shoulder, hand) in [(shoulderL, left), (shoulderR, right)] {
            var sleeve = Path()
            sleeve.move(to: shoulder)
            sleeve.addLine(to: hand)
            line(sleeve, width: 7.6)
        }

        // Scanning: a lantern hanging from the right hand, swinging.
        if p.lantern > 0.001 {
            let swing = 7 * d.wave(2.9)
            let place = CGAffineTransform(translationX: right.x, y: right.y + 1).rotated(by: swing * .pi / 180)
            var cage = Path()
            cage.addArc(center: CGPoint(x: 0, y: 3.2), radius: 3, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            line(cage.applying(place), width: lw * 0.8, p.lantern)
            var body = Path()
            body.move(to: CGPoint(x: -3.2, y: 5.4))
            body.addLine(to: CGPoint(x: 3.2, y: 5.4))
            body.addLine(to: CGPoint(x: 5.4, y: 8.6))
            body.addLine(to: CGPoint(x: -5.4, y: 8.6))
            body.closeSubpath()
            body.addRoundedRect(in: CGRect(x: -5.4, y: 8, width: 10.8, height: 12.5), cornerSize: CGSize(width: 2, height: 2))
            body.addRoundedRect(in: CGRect(x: -6.3, y: 20, width: 12.6, height: 2.8), cornerSize: CGSize(width: 1.4, height: 1.4))
            solid(body.applying(place), p.lantern)
            hole(Path(roundedRect: CGRect(x: -3.5, y: 10.4, width: 7, height: 8.2), cornerRadius: 1.3).applying(place), p.lantern)
            let flicker = 1 + 0.08 * d.wave(0.53) + 0.05 * d.wave(0.31, 0.2)
            solid(Self.flame(base: CGPoint(x: 0, y: 17.6), height: 5.6 * flicker, width: 3.4).applying(place), p.lantern, gapped: false)
        }

        // Ritual: the book raised high in the left hand, and a small cross in the right.
        if p.bookUp > 0.001 {
            let center = CGPoint(x: left.x, y: left.y - 9.5)
            let book = Self.book(center: center, tilt: -5, detailed: d.detailed, lw: lw)
            solid(book.body, p.bookUp)
            hole(book.marks, p.bookUp)
            // Three short strokes of "it's working", pulsing.
            let pulse = 0.55 + 0.45 * (d.wave(2.3, 0.5) + 1) / 2
            var rays = Path()
            rays.move(to: CGPoint(x: center.x, y: center.y - 12.5))
            rays.addLine(to: CGPoint(x: center.x, y: center.y - 15.5))
            rays.move(to: CGPoint(x: center.x - 9, y: center.y - 8.5))
            rays.addLine(to: CGPoint(x: center.x - 11.2, y: center.y - 10.7))
            rays.move(to: CGPoint(x: center.x + 6.2, y: center.y - 11.6))
            rays.addLine(to: CGPoint(x: center.x + 7.6, y: center.y - 14.2))
            line(rays, width: lw * 0.8, p.bookUp * pulse)
        }
        if p.cross > 0.001 {
            var cross = Path(roundedRect: CGRect(x: right.x - 1.25, y: right.y - 13, width: 2.5, height: 11.5), cornerRadius: 0.8)
            cross.addRoundedRect(in: CGRect(x: right.x - 4, y: right.y - 10.4, width: 8, height: 2.5), cornerSize: CGSize(width: 0.8, height: 0.8))
            solid(cross, p.cross)
        }

        // Tea: a cup and saucer on the right hand, steam rising.
        if p.cup > 0.001 {
            let base = CGPoint(x: right.x, y: right.y - 3)
            var cup = Path(
                roundedRect: CGRect(x: base.x - 5.6, y: base.y - 7.5, width: 11.2, height: 8),
                cornerRadii: RectangleCornerRadii(topLeading: 0.8, bottomLeading: 4.6, bottomTrailing: 4.6, topTrailing: 0.8))
            cup.addRoundedRect(in: CGRect(x: base.x - 8.2, y: base.y + 0.4, width: 16.4, height: 2.4), cornerSize: CGSize(width: 1.2, height: 1.2))
            solid(cup, p.cup)
            var handle = Path()
            handle.addArc(center: CGPoint(x: base.x + 6.2, y: base.y - 4.4), radius: 2.1, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            line(handle, width: lw * 0.75, p.cup)
            if p.steam > 0.001 {
                for i in 0..<2 {
                    let s = d.ramp(2.8, Double(i) / 2, still: [0.3, 0.72][i])
                    let x0 = base.x + (i == 0 ? -2.2 : 2.0)
                    let y0 = base.y - 9.5 - s * 7
                    var wisp = Path()
                    for k in 0...8 {
                        let kk = Double(k)
                        let pt = CGPoint(x: x0 + 1.3 * sin(kk * 0.75 + s * 5 + Double(i) * 2), y: y0 - kk * 0.8)
                        if k == 0 { wisp.move(to: pt) } else { wisp.addLine(to: pt) }
                    }
                    line(wisp, width: lw * 0.75, p.steam * sin(s * .pi) * 0.75, gapped: false)
                }
            }
        }
    }

    // MARK: Shapes

    private static let cassock: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 37, y: 58))
        p.addQuadCurve(to: CGPoint(x: 28, y: 71), control: CGPoint(x: 28.5, y: 58.5))
        p.addLine(to: CGPoint(x: 24, y: 92))
        p.addQuadCurve(to: CGPoint(x: 28, y: 96), control: CGPoint(x: 23.4, y: 96))
        p.addLine(to: CGPoint(x: 72, y: 96))
        p.addQuadCurve(to: CGPoint(x: 76, y: 92), control: CGPoint(x: 76.6, y: 96))
        p.addLine(to: CGPoint(x: 72, y: 71))
        p.addQuadCurve(to: CGPoint(x: 63, y: 58), control: CGPoint(x: 71.5, y: 58.5))
        p.closeSubpath()
        return p
    }()

    private static func drop(at c: CGPoint, r: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r * 2.1))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + r * 0.9, y: c.y - r * 0.9))
        p.addArc(center: c, radius: r, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r * 2.1), control: CGPoint(x: c.x - r * 0.9, y: c.y - r * 0.9))
        p.closeSubpath()
        return p
    }

    private static func flame(base: CGPoint, height: CGFloat, width: CGFloat) -> Path {
        var p = Path()
        let r = width / 2
        let c = CGPoint(x: base.x, y: base.y - r)
        p.move(to: CGPoint(x: base.x, y: base.y - height))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + r, y: c.y - height * 0.35))
        p.addArc(center: c, radius: r, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.addQuadCurve(to: CGPoint(x: base.x, y: base.y - height), control: CGPoint(x: c.x - r, y: c.y - height * 0.35))
        p.closeSubpath()
        return p
    }

    /// A closed book seen from the front: the cover, plus a cross and spine line to cut out.
    private static func book(center: CGPoint, tilt: Double, detailed: Bool, lw: CGFloat) -> (body: Path, marks: Path) {
        let place = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: tilt * .pi / 180)
        let body = Path(roundedRect: CGRect(x: -6.5, y: -8, width: 13, height: 16), cornerRadius: 1.8).applying(place)
        var marks = Path()
        marks.move(to: CGPoint(x: 0.8, y: -4.6))
        marks.addLine(to: CGPoint(x: 0.8, y: 4.6))
        marks.move(to: CGPoint(x: -2.2, y: -1.6))
        marks.addLine(to: CGPoint(x: 3.8, y: -1.6))
        if detailed {
            marks.move(to: CGPoint(x: -4.4, y: -6))
            marks.addLine(to: CGPoint(x: -4.4, y: 6))
        }
        let cut = marks.strokedPath(StrokeStyle(lineWidth: lw * 0.75, lineCap: .round)).applying(place)
        return (body, cut)
    }
}
