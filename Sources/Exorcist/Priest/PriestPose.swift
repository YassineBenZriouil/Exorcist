// The priest's pose for each mood, as plain numbers in his 100 x 100 design space (y down).
// A mood change interpolates every number, so it is a morph (hands move, props fade), not a swap.
import Foundation

struct PriestPose: Equatable, Sendable {
    /// Whole-body lean in degrees, around his feet.
    var tilt = 0.0
    /// How far each eyelid is down: 0 = wide open pill, 1 = shut.
    var lidL = 0.45
    var lidR = 0.45
    /// Where he looks, roughly -1...1 on each axis.
    var gazeX = 0.5
    var gazeY = 0.25
    /// 0 = pill eyes, 1 = happy closed arcs.
    var arc = 0.0
    /// Worried brows, 0...1.
    var brow = 0.0
    /// Mouth: width, curve (+ smile, - frown), skew (+ right side up), 0...1 small chanting "o".
    var mouthW = 8.0
    var mouthCurve = 1.0
    var mouthSkew = 1.8
    var mouthO = 0.0
    /// The hat: tilt in degrees and offset.
    var hatTilt = 5.0
    var hatDX = 0.0
    var hatDY = 0.0
    /// Hands (the ends of his sleeves).
    var lx = 43.0
    var ly = 79.0
    var rx = 57.0
    var ry = 79.0
    /// Props and effects, each 0...1 (drawn with that much weight).
    var lantern = 0.0
    var bookUp = 0.0
    var bookHug = 0.0
    var cup = 0.0
    var steam = 0.0
    var cross = 0.0
    var sweat = 0.0
    var smudge = 0.0
    var smoke = 0.0

    private static let fields: [WritableKeyPath<PriestPose, Double>] = [
        \.tilt, \.lidL, \.lidR, \.gazeX, \.gazeY, \.arc, \.brow, \.mouthW, \.mouthCurve, \.mouthSkew,
        \.mouthO, \.hatTilt, \.hatDX, \.hatDY, \.lx, \.ly, \.rx, \.ry, \.lantern, \.bookUp, \.bookHug,
        \.cup, \.steam, \.cross, \.sweat, \.smudge, \.smoke,
    ]

    /// `self` at 0, `other` at 1.
    func blended(with other: PriestPose, _ amount: Double) -> PriestPose {
        var out = self
        for field in Self.fields {
            out[keyPath: field] = self[keyPath: field] + (other[keyPath: field] - self[keyPath: field]) * amount
        }
        return out
    }

    static func of(_ mood: PriestMood) -> PriestPose {
        var p = PriestPose()
        switch mood {
        case .idle:
            break
        case .scanning:
            p.tilt = 1.5
            p.lidL = 0.3
            p.lidR = 0.3
            p.gazeX = 1
            p.gazeY = 0.55
            p.mouthW = 5.5
            p.mouthCurve = 0
            p.mouthSkew = 0.8
            p.hatTilt = 3
            p.lx = 42
            p.ly = 80
            p.rx = 79
            p.ry = 61
            p.lantern = 1
        case .worried:
            p.tilt = -2
            p.lidL = 0.05
            p.lidR = 0.05
            p.gazeX = -0.2
            p.gazeY = -0.2
            p.brow = 1
            p.mouthW = 7
            p.mouthCurve = -1.3
            p.mouthSkew = -1.2
            p.hatTilt = 2
            p.lx = 41
            p.ly = 80
            p.rx = 59
            p.ry = 80
            p.bookHug = 1
            p.sweat = 1
        case .ritual:
            p.tilt = 2
            p.lidL = 0.92
            p.lidR = 0.92
            p.gazeX = 0
            p.gazeY = -0.3
            p.mouthW = 6
            p.mouthCurve = 0
            p.mouthSkew = 0
            p.mouthO = 1
            p.hatTilt = 6
            p.lx = 19
            p.ly = 57
            p.rx = 79
            p.ry = 66
            p.bookUp = 1
            p.cross = 1
        case .triumphant:
            p.tilt = 3
            p.lidL = 0.2
            p.lidR = 0.2
            p.gazeX = 0.3
            p.gazeY = 0
            p.arc = 1
            p.mouthW = 10
            p.mouthCurve = 2.6
            p.mouthSkew = 1.4
            p.hatTilt = 9
            p.lx = 43
            p.ly = 80
            p.rx = 80
            p.ry = 64
            p.cup = 1
            p.steam = 1
        case .failed:
            p.tilt = -5
            p.lidL = 0.82
            p.lidR = 0.3
            p.gazeX = -0.3
            p.gazeY = 0.4
            p.mouthW = 7
            p.mouthCurve = -0.6
            p.mouthSkew = -2.2
            p.hatTilt = 24
            p.hatDX = 5
            p.hatDY = 3
            p.lx = 30
            p.ly = 85
            p.rx = 70
            p.ry = 85
            p.smudge = 1
            p.smoke = 1
        case .resting:
            p.tilt = -2.5
            p.lidL = 0.78
            p.lidR = 0.78
            p.gazeX = 0.6
            p.gazeY = 0.6
            p.mouthW = 7
            p.mouthCurve = 1.3
            p.mouthSkew = 0.8
            p.hatTilt = -4
            p.lx = 44
            p.ly = 80
            p.rx = 77
            p.ry = 79
            p.cup = 1
            p.steam = 1
        }
        return p
    }
}
