import SwiftUI

@MainActor
struct OfficeActors {
    let ink: OfficeInk
    let tick: Int

    private var people: OfficePeopleArt { OfficePeopleArt(ink: ink, tick: tick) }

    func drawEdward(_ edward: OfficeEdwardPose) {
        let pose: OfficePeopleArt.Pose
        switch edward.action {
        case .phone: pose = .phone
        case .resting: pose = .resting
        case .walking: pose = .walking
        case .standing, .inspecting, .waitingForGym, .chatting: pose = .standing
        case .exercising(let equipment): pose = equipment == .weights ? .lifting : .running
        }
        people.draw(.edward, at: edward.motion.point, pose: pose,
                    facingLeft: edward.motion.walking && edward.motion.facingLeft)
    }

    func drawEdwardName(_ edward: OfficeEdwardPose, seatedWorkers: [PetKind]) {
        let point = CGPoint(x: edward.motion.point.x.rounded(), y: edward.motion.point.y.rounded())
        let accent = OfficeInk.color(0xF7C78F)
        nameplate("Edward", at: CGPoint(x: point.x, y: point.y - 23), accent: accent)
        if case .inspecting(let worker) = edward.action, seatedWorkers.contains(worker), tick % 34 < 24 {
            let encouragement = worker == .codex ? "加油" : "干得不错"
            bubble(encouragement, at: CGPoint(x: point.x + 23, y: point.y - 27), accent: accent)
        }
    }

    func draw(_ employee: OfficeEmployee, at point: CGPoint, walking: Bool, facingLeft: Bool) {
        let person = OfficePerson.employee(employee.kind)
        if walking {
            people.draw(person, at: point, pose: .walking, facingLeft: facingLeft)
            return
        }
        let pose: OfficePeopleArt.Pose
        switch employee.activity {
        case .working: pose = .typing
        case .idle, .unobserved: pose = .resting
        case .phone, .awake(.phone), .awake(.visit): pose = .phone
        case .exercise, .awake(.gym): pose = employee.station == .gym(.weights) ? .lifting : .running
        case .visiting(let host):
            people.draw(person, at: point, pose: .standing, facingLeft: point.x > OfficeFloor.desk(for: host).point.x)
            return
        case .chatting:
            people.draw(person, at: point, pose: .standing, facingLeft: employee.kind == .gemini)
            return
        case .sleeping: pose = .sleeping
        }
        people.draw(person, at: point, pose: pose)
        if pose == .sleeping {
            OfficeFloorArt.blanket(ink, at: point, kind: employee.kind)
            let rise = CGFloat((tick + person.beatOffset) % 23 / 3)
            ink.label("Zzz", x: point.x + 15, y: point.y - 18 - rise,
                      size: 6, color: OfficeInk.color(0xCAD0F0))
        }
    }

    func drawName(_ employee: OfficeEmployee, at point: CGPoint, walking: Bool, collaborating: Bool) {
        let p = CGPoint(x: point.x.rounded(), y: point.y.rounded())
        let height: CGFloat = !walking && employee.activity == .sleeping ? 30 : 22
        nameplate(employee.name, at: CGPoint(x: p.x, y: p.y - height), accent: employee.kind.accent)
        if collaborating {
            let title = employee.kind == .claude ? "协作中" : "与\(PetKind.claude.roleName)协作"
            bubble(title, at: CGPoint(x: p.x, y: p.y - height - 12), accent: OfficeInk.color(0xF8D67B))
        }
    }

    func drawWorkScreen(at p: CGPoint, beat: Int) {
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

    func drawTask(_ task: TaskProgress, at desk: CGPoint, accent: Color) {
        let title = task.title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let short = title.count > 5 ? "\(title.prefix(5))…" : title
        bubble("\(short) \(task.completedCount)/\(task.chunks.count)",
               at: CGPoint(x: desk.x + 8, y: desk.y - 46), accent: accent)
    }

    func drawConversation(_ title: String, at point: CGPoint, accent: Color, offset: CGSize = .zero) {
        bubble(title, at: CGPoint(x: (point.x + offset.width).rounded(),
                                  y: (point.y + offset.height).rounded() - 34), accent: accent)
    }

    private func nameplate(_ title: String, at p: CGPoint, accent: Color) {
        let width: CGFloat = title == "Edward" ? 30 : 24
        ink.box(p.x - width / 2, p.y - 4, width, 8, 0x171B2B)
        ink.label(title, x: p.x, y: p.y, size: 7, color: accent)
    }

    private func bubble(_ title: String, at p: CGPoint, accent: Color) {
        let text = ink.context.resolve(
            Text(title).font(.system(size: 7, weight: .semibold, design: .monospaced))
                .foregroundStyle(accent)
        )
        let width = max(22, text.measure(in: CGSize(width: 300, height: 15)).width.rounded(.up) + 8)
        let x = (p.x - width / 2).rounded()
        ink.box(x, p.y - 5, width, 10, 0x20283A)
        ink.box(x + 1, p.y - 5, width - 2, 1, 0x566078)
        ink.box(p.x - 1, p.y + 5, 3, 2, 0x20283A)
        ink.context.draw(text, at: p)
    }
}
