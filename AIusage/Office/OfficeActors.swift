import SwiftUI

@MainActor
struct OfficeActors {
    private static let nameplateHeight: CGFloat = 8
    let ink: OfficeInk
    let tick: Int

    private var people: OfficePeopleArt { OfficePeopleArt(ink: ink, tick: tick) }

    static func staminaColor(for remaining: Double, accent: Color) -> Color {
        if remaining >= 40 { return accent }
        return MeterTheme.healthColor(for: remaining >= 15 ? .warning : .danger)
    }

    func draw(_ cast: [OfficeActor], speech: [OfficePerson: (text: String, accent: Color)]) {
        for actor in cast.sorted(by: { $0.labelPriority < $1.labelPriority }) {
            drawLabels(actor, speech: speech[actor.person])
        }
        for actor in cast.sorted(by: { $0.point.y < $1.point.y }) {
            drawFigure(actor)
        }
    }

    private func drawLabels(_ actor: OfficeActor, speech: (text: String, accent: Color)?) {
        let name: Text
        if let stamina = actor.stamina {
            let number = Text("\(Int(stamina.rounded()))%")
                .foregroundStyle(Self.staminaColor(for: stamina, accent: actor.accent))
            name = Text("\(actor.name)(体力值\(number))")
        } else {
            name = Text(actor.name)
        }
        let point = namePoint(for: actor)
        nameplate(name, at: point, accent: actor.accent, minWidth: actor.minNameWidth)
        if let speech {
            bubble(speech.text, above: point, accent: speech.accent)
        }
    }

    private func drawFigure(_ actor: OfficeActor) {
        if actor.pose == .typing {
            drawWorkScreen(at: actor.point, beat: tick + actor.person.beatOffset)
        }
        people.draw(actor.person, at: actor.point, pose: actor.pose, facingLeft: actor.facingLeft)
        if actor.pose == .sleeping, case .employee(let kind) = actor.person {
            OfficeFloorArt.blanket(ink, at: actor.point, kind: kind)
            let rise = CGFloat((tick + actor.person.beatOffset) % 23 / 3)
            ink.label("Zzz", x: actor.point.x + 15, y: actor.point.y - 18 - rise,
                      size: 6, color: OfficeInk.color(0xCAD0F0))
        }
    }

    private func namePoint(for actor: OfficeActor) -> CGPoint {
        CGPoint(x: actor.point.x.rounded(), y: actor.point.y.rounded() - nameOffset(for: actor.pose))
    }

    private func nameOffset(for pose: OfficePeopleArt.Pose) -> CGFloat {
        switch pose {
        case .typing, .resting, .phone: return 22
        case .standing, .walking, .running, .lifting: return 26
        case .sleeping: return 30
        }
    }

    private func drawWorkScreen(at p: CGPoint, beat: Int) {
        let screen = OfficeFloorArt.screen(at: p)
        let width = [CGFloat(12), 7, 14, 9, 10]
        for line in 0..<4 {
            let color: UInt32 = (beat + line).isMultiple(of: 3) ? 0xF2CD83 : 0x6AE0AE
            let offset = line % 2 == 0 ? 0 : 2
            ink.box(screen.minX + 3 + CGFloat(offset), screen.minY - 2 + CGFloat(line * 2),
                    width[(line + beat) % width.count], 1, color)
        }
        for index in 0..<3 {
            let phase = (beat + index * 3) % 8
            let symbols = ["{", ">", "+", "0", "1"]
            ink.label(symbols[(beat / 2 + index) % symbols.count],
                      x: p.x + 15 + CGFloat(index * 7 + phase),
                      y: p.y - 23 - CGFloat(phase), size: 6,
                      color: OfficeInk.color(index == 1 ? 0xEACB82 : 0x8FF0C7))
        }
    }

    private func nameplate(_ title: Text, at p: CGPoint, accent: Color, minWidth: CGFloat = 24) {
        let text = ink.context.resolve(title.font(.system(size: 7, weight: .semibold, design: .monospaced))
            .foregroundStyle(accent))
        let width = max(minWidth, text.measure(in: CGSize(width: 300, height: 15)).width.rounded(.up) + 6)
        let x = labelLeft(at: p.x, width: width)
        ink.box(x, p.y - Self.nameplateHeight / 2, width, Self.nameplateHeight, 0x171B2B)
        ink.context.draw(text, at: CGPoint(x: x + width / 2, y: p.y))
    }

    private func bubble(_ title: String, above name: CGPoint, accent: Color) {
        let text = ink.context.resolve(
            Text(title).font(.system(size: 7, weight: .semibold, design: .monospaced))
                .foregroundStyle(accent)
        )
        let width = max(22, text.measure(in: CGSize(width: 300, height: 15)).width.rounded(.up) + 8)
        let bubbleHeight: CGFloat = 10
        let gap: CGFloat = 3
        let x = labelLeft(at: name.x, width: width)
        let y = name.y - Self.nameplateHeight / 2 - gap - bubbleHeight
        ink.box(x, y, width, bubbleHeight, 0x20283A)
        ink.box(x + 1, y, width - 2, 1, 0x566078)
        ink.box(name.x - 1, y + bubbleHeight, 3, 1, 0x20283A)
        ink.context.draw(text, at: CGPoint(x: x + width / 2, y: y + bubbleHeight / 2))
    }

    private func labelLeft(at center: CGFloat, width: CGFloat) -> CGFloat {
        min(max((center - width / 2).rounded(), 2), OfficeFloor.size.width - width - 2)
    }
}

struct OfficeActor {
    let person: OfficePerson
    let point: CGPoint
    let pose: OfficePeopleArt.Pose
    let facingLeft: Bool
    let stamina: Double?

    init(_ employee: OfficeEmployee, motion: OfficeWalkPose) {
        person = .employee(employee.kind)
        point = motion.point
        stamina = employee.stamina

        if motion.walking {
            pose = .walking
            facingLeft = motion.facingLeft
            return
        }

        switch employee.activity {
        case .working: pose = .typing
        case .idle, .unobserved: pose = .resting
        case .phone, .awake(.phone), .awake(.visit): pose = .phone
        case .exercise, .awake(.gym): pose = employee.station == .gym(.weights) ? .lifting : .running
        case .visiting, .chatting: pose = .standing
        case .sleeping: pose = .sleeping
        }

        switch employee.activity {
        case .visiting(let host): facingLeft = point.x > OfficeFloor.desk(for: host).point.x
        case .chatting: facingLeft = employee.kind == .gemini
        default: facingLeft = false
        }
    }

    init(_ edward: OfficeEdwardPose) {
        person = .edward
        point = edward.motion.point
        stamina = nil
        facingLeft = edward.motion.walking && edward.motion.facingLeft
        switch edward.action {
        case .phone: pose = .phone
        case .resting: pose = .resting
        case .walking: pose = .walking
        case .standing, .inspecting, .waitingForGym, .chatting, .talkingToLeader: pose = .standing
        case .exercising(let equipment): pose = equipment == .weights ? .lifting : .running
        }
    }

    var labelPriority: Int {
        switch person {
        case .employee(.gemini): return 0
        case .employee(.codex), .employee(.cursor): return 1
        case .employee(.claude): return 2
        case .edward: return 3
        }
    }

    var name: String {
        switch person {
        case .employee(let kind): return kind.roleName
        case .edward: return "Edward"
        }
    }

    var accent: Color {
        switch person {
        case .employee(let kind): return kind.accent
        case .edward: return OfficeInk.color(0xF7C78F)
        }
    }

    var minNameWidth: CGFloat { person == .edward ? 30 : 24 }
}
