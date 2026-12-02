import SwiftUI

enum OfficePerson: Hashable {
    case employee(PetKind)
    case edward

    var beatOffset: Int {
        switch self {
        case .employee(.claude): return 0
        case .employee(.codex), .employee(.cursor): return 4
        case .employee(.gemini): return 8
        case .edward: return 12
        }
    }
}

@MainActor
struct OfficePeopleArt {
    enum Pose {
        case typing, resting, phone, standing, walking, running, lifting, sleeping
    }

    private struct Profile {
        let head: [String]
        let hair: UInt32
        let highlight: UInt32
        let skin: UInt32
        let shade: UInt32
        let accessory: UInt32
        let shirt: Color
        let trim: UInt32

        static let claude = Self(head: [
            "...hhhhhh.....",
            "..hddhhhhhh...",
            ".hdddhssshh...",
            ".hdhssssssh...",
            ".hhggsggssh...",
            "..lgesgesls...",
            "..lssslssl....",
            "...lssssl.....",
            "....llll......"
        ], hair: 0x552720, highlight: 0xA25436, skin: 0xF5C7AA, shade: 0xC38870,
           accessory: 0x4A2D46, shirt: PetKind.claude.accent, trim: 0xFCE0B4)

        static let codex = Self(head: [
            "...hhh.hh.....",
            "..hdhhhdhh....",
            ".hhdhhhhhhh...",
            ".hhhhssshh....",
            ".hlsssssss....",
            "..lssesesss...",
            "..lssssssl....",
            "...lsssl.l....",
            "....llll......"
        ], hair: 0x211C2B, highlight: 0x54404D, skin: 0xB87554, shade: 0x874E41,
           accessory: 0xDAEFD6, shirt: PetKind.codex.accent, trim: 0x1B735C)

        static let agy = Self(head: [
            "....hhhhh.....",
            "...hddhhhh....",
            "..hdhdshhhh...",
            ".hhdhsssshh...",
            ".jhhssssssh...",
            "hjhlssesess...",
            "hhhhlsssssl...",
            "hh...lsssl....",
            "h.....lll....."
        ], hair: 0x252239, highlight: 0x635883, skin: 0xDBA06C, shade: 0xA16A55,
           accessory: 0xC3A3EE, shirt: PetKind.gemini.accent, trim: 0xD1E9FC)

        static let edward = Self(head: [
            "....hhhhhhhh....",
            "...hddddddddh...",
            "..hddllllldddh..",
            "..hddlsssslddh..",
            "..hhlsssssslhh..",
            "...lssseseslh...",
            "...lssssslsll...",
            "...lssllllssl...",
            "....lssssssl...."
        ], hair: 0x251D31, highlight: 0x564055, skin: 0xE8A582, shade: 0x8B565A,
           accessory: 0x9AC7BC, shirt: OfficeInk.color(0x2D4056), trim: 0x6495A2)
    }

    let ink: OfficeInk
    let tick: Int

    func drawPortrait(for kind: PetKind, at point: CGPoint, working: Bool) {
        draw(.employee(kind), at: point, pose: working ? .typing : .resting)
    }

    func draw(_ person: OfficePerson, at point: CGPoint, pose: Pose, facingLeft: Bool = false) {
        let profile: Profile
        switch person {
        case .employee(.claude): profile = .claude
        case .employee(.codex), .employee(.cursor): profile = .codex
        case .employee(.gemini): profile = .agy
        case .edward: profile = .edward
        }

        let beat = tick + person.beatOffset
        var context = ink.context
        context.translateBy(x: point.x.rounded(), y: point.y.rounded())
        if facingLeft { context.scaleBy(x: -1, y: 1) }
        let pixels = OfficeInk(context: context)

        switch pose {
        case .typing:
            seated(person, profile, pixels, rise: [0, 1, 0, 0][beat % 4])
            let strikes: [(CGFloat, CGFloat)] = [(0, -1), (-1, 1), (1, 0), (-1, -1)]
            let (left, right) = strikes[beat % strikes.count]
            pixels.box(-7, -7, 3, 3, profile.trim)
            pixels.box(4, -7, 3, 3, profile.trim)
            pixels.box(-5 + left, -6, 3, 2, profile.skin)
            pixels.box(2 + right, -6, 3, 2, profile.skin)
            pixels.box(-7, -4, 14, 2, 0x222539)
            pixels.box(-5 + left, -4, 2, 1, 0xB3CCC9)
            pixels.box(2 + right, -4, 2, 1, 0xB3CCC9)
        case .resting:
            let rise: CGFloat = beat % 24 < 12 ? 0 : 1
            seated(person, profile, pixels, rise: rise)
            pixels.box(-6, -5, 2, 2, profile.skin)
            pixels.box(4, -5, 2, 2, profile.skin)
        case .phone:
            seated(person, profile, pixels, rise: 0)
            let tapping = beat % 7 < 3
            pixels.box(0, -9, 5, 7, 0x171E32)
            pixels.box(1, -8, 3, 4, tapping ? 0xADEADF : 0x679BC1)
            pixels.box(2, -4, 1, 1, 0x839BB4)
            pixels.box(-2, -5, 2, 2, profile.skin)
            pixels.box(tapping ? 3 : 5, -5, 2, 2, profile.skin)
        case .standing:
            upright(person, profile, pixels, beat: 0, walking: false)
        case .walking, .running:
            if pose == .running {
                for index in 0..<4 {
                    pixels.box(-5, CGFloat((beat + index * 3) % 12), 10, 1, 0x50647B)
                }
            }
            upright(person, profile, pixels, beat: beat, walking: true)
        case .lifting:
            lift(person, profile, pixels, beat: beat)
        case .sleeping:
            torso(person, profile, pixels, top: -12)
            pixels.box(-6, -8, 2, 5, profile.skin)
            pixels.box(4, -8, 2, 5, profile.skin)
            head(profile, pixels, top: -21, asleep: true)
        }
    }

    private func seated(_ person: OfficePerson, _ profile: Profile, _ pixels: OfficeInk, rise: CGFloat) {
        pixels.box(-5, -2, 10, 2, 0x27283B)
        pixels.box(-6, -1, 4, 2, 0x1A1E31)
        pixels.box(2, -1, 4, 2, 0x1A1E31)
        torso(person, profile, pixels, top: -8 - rise)
        head(profile, pixels, top: -16 - rise)
    }

    private func upright(_ person: OfficePerson, _ profile: Profile, _ pixels: OfficeInk,
                         beat: Int, walking: Bool) {
        let phase = beat % 4
        let stride: CGFloat = walking ? [-3, 0, 3, 0][phase] : 0
        let rise: CGFloat = walking && phase.isMultiple(of: 2) ? 1 : 0
        pixels.box(-7, 0, 14, 1, 0x202639)
        legs(pixels, stride: stride)
        pixels.box(-6 - stride / 3, -8 - rise, 2, 4, profile.shade)
        torso(person, profile, pixels, top: -11 - rise)
        pixels.box(4 + stride / 3, -8 - rise, 2, 4, profile.skin)
        head(profile, pixels, top: -19 - rise)
    }

    private func legs(_ pixels: OfficeInk, stride: CGFloat = 0) {
        let leftRise: CGFloat = stride > 0 ? 1 : 0
        let rightRise: CGFloat = stride < 0 ? 1 : 0
        pixels.box(-4, -5, 8, 3, 0x39425B)
        pixels.box(-4 - stride, -3 - leftRise, 3, 3, 0x39425B)
        pixels.box(1 + stride, -3 - rightRise, 3, 3, 0x49546C)
        pixels.box(-4 - stride, -1 - leftRise, 4, 1, 0x161D30)
        pixels.box(1 + stride, -1 - rightRise, 4, 1, 0x161D30)
    }

    private func lift(_ person: OfficePerson, _ profile: Profile, _ pixels: OfficeInk, beat: Int) {
        let height: CGFloat = [0, 2, 5, 8, 8, 6, 3, 0][(beat / 2) % 8]
        let barY = -6 - height
        legs(pixels)
        torso(person, profile, pixels, top: -11)
        head(profile, pixels, top: -19)
        let shoulder: CGFloat = -10
        pixels.box(-7, min(shoulder, barY), 2, abs(shoulder - barY) + 2, profile.skin)
        pixels.box(5, min(shoulder, barY), 2, abs(shoulder - barY) + 2, profile.skin)
        pixels.box(-12, barY, 24, 1, 0xC6D3DF)
        for x: CGFloat in [-12, -9, 8, 11] {
            pixels.box(x, barY - 2, 2, 5, 0x8498B4)
            pixels.box(x, barY - 2, 2, 1, 0xD3DCE9)
        }
        pixels.box(-7, barY - 1, 2, 2, profile.skin)
        pixels.box(5, barY - 1, 2, 2, profile.skin)
    }

    private func torso(_ person: OfficePerson, _ profile: Profile, _ pixels: OfficeInk, top: CGFloat) {
        pixels.box(-6, top + 1, 12, 3, profile.shirt)
        pixels.box(-4, top, 8, 7, profile.shirt)
        pixels.box(-4, top + 6, 8, 1, profile.trim)
        switch person {
        case .employee(.claude):
            pixels.box(-2, top + 1, 4, 1, profile.trim)
            pixels.box(0, top + 2, 1, 4, 0x6A3656)
            pixels.box(-1, top + 4, 2, 1, 0x6A3656)
        case .employee(.codex), .employee(.cursor):
            pixels.box(-2, top + 2, 1, 2, profile.trim)
            pixels.box(-2, top + 4, 2, 2, profile.accessory)
        case .employee(.gemini):
            pixels.box(-2, top + 2, 1, 3, profile.trim)
            pixels.box(2, top + 2, 1, 3, profile.trim)
        case .edward:
            pixels.box(-4, top + 1, 2, 4, profile.trim)
            pixels.box(2, top + 1, 2, 4, profile.trim)
        }
    }

    private func head(_ profile: Profile, _ pixels: OfficeInk, top: CGFloat, asleep: Bool = false) {
        let edge = CGFloat(profile.head[0].count / 2)
        for (y, row) in profile.head.enumerated() {
            for (x, pixel) in row.enumerated() {
                let color: UInt32
                switch pixel {
                case "h": color = profile.hair
                case "d": color = profile.highlight
                case "s": color = profile.skin
                case "l": color = profile.shade
                case "e": color = asleep ? profile.shade : 0x292132
                case "g": color = asleep ? profile.skin : profile.accessory
                case "j": color = profile.accessory
                default: continue
                }
                let px = CGFloat(x) - edge
                let py = top + CGFloat(y)
                pixels.box(px, py, 1, 1, color)
            }
            if asleep {
                for (x, pixel) in row.enumerated() where pixel == "e" {
                    pixels.box(CGFloat(x) - edge, top + CGFloat(y), 2, 1, profile.shade)
                }
            }
        }
    }
}
