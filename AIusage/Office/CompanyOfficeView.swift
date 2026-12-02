import SwiftUI

struct CompanyOfficeView: View {
    @ObservedObject var appState: AppState
    let width: CGFloat
    @Binding var edwardRoutine: OfficeEdwardRoutine?
    @Binding var walks: [PetKind: OfficeWalk]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                scene(at: timeline.date)
            }
        } else {
            TimelineView(.animation(minimumInterval: 0.1)) { timeline in
                scene(at: timeline.date)
            }
        }
    }

    private func scene(at date: Date) -> some View {
        let stamina = PetKind.active.reduce(into: [PetKind: Double]()) { values, kind in
            values[kind] = appState.officeStamina(for: kind, at: date)
        }
        let overrides = OfficeOverrides.environment
        let roster = OfficeRoster(
            snapshot: appState.petActivity,
            moods: appState.petMoods,
            overrides: overrides,
            stamina: stamina,
            now: date
        )
        let reservedGym = reservedGym(for: roster, at: date)
        let leaderAtDesk = roster.employees.contains { employee in
            guard employee.kind == .claude, employee.station == .leaderDesk else { return false }
            let motion = employee.pose(at: date, walk: walks[.claude], reduceMotion: reduceMotion)
            return !motion.walking && motion.point == employee.station.point
        }
        var schedule = edwardRoutine ?? OfficeEdwardRoutine(
            at: date, override: overrides.edward, reservedGym: reservedGym, leaderAtDesk: leaderAtDesk
        )
        let advanced = schedule.advance(at: date, reservedGym: reservedGym, chat: roster.chat, leaderAtDesk: leaderAtDesk)
        let nextSchedule = schedule
        return OfficeScene(
            roster: roster, date: date, walks: walks,
            edward: schedule.pose(at: date), reduceMotion: reduceMotion, width: width
        )
        .onChange(of: roster.destinations, initial: true) {
            updateWalks(roster, edward: nextSchedule.pose(at: date), at: date)
        }
        .onChange(of: date, initial: true) {
            if edwardRoutine == nil || advanced { edwardRoutine = nextSchedule }
        }
    }

    private func reservedGym(for roster: OfficeRoster, at date: Date) -> Set<OfficeGymEquipment> {
        var reserved = Set(roster.destinations.compactMap { station -> OfficeGymEquipment? in
            if case .gym(let equipment) = station { return equipment }
            return nil
        })
        if !reduceMotion {
            let positions = walks.values.map { $0.pose(at: date).point }
            // Keep a departing employee's equipment reserved until they have stepped clear.
            for equipment in OfficeGymEquipment.allCases where positions.contains(where: {
                hypot($0.x - equipment.point.x, $0.y - equipment.point.y) < 12
            }) {
                reserved.insert(equipment)
            }
        }
        return reserved
    }

    private func updateWalks(_ roster: OfficeRoster, edward: OfficeEdwardPose, at date: Date) {
        for employee in roster.employees {
            let walk = walks[employee.kind]
            let destination = employee.station
            guard walk?.destination != destination else { continue }
            let origin = employee.activity == .working && walk?.destination != .bed(employee.kind)
                ? OfficeWalkPose(point: destination.point)
                : walk?.pose(at: date) ?? OfficeWalkPose(point: destination.point)
            var departure = date
            if case .gym(let equipment) = destination,
               hypot(edward.motion.point.x - equipment.point.x, edward.motion.point.y - equipment.point.y) < 12 {
                departure = date.addingTimeInterval(0.4)
            }
            walks[employee.kind] = OfficeWalk(from: origin, to: destination, at: departure)
        }
    }
}

private extension OfficeEmployee {
    func pose(at date: Date, walk: OfficeWalk?, reduceMotion: Bool) -> OfficeWalkPose {
        let destination = station
        let animate = switch destination {
        case .gym: true
        default: !reduceMotion
        }
        guard let walk, animate else { return OfficeWalkPose(point: destination.point) }
        if activity == .working, walk.destination != destination, walk.destination != .bed(kind) {
            return OfficeWalkPose(point: destination.point)
        }
        var pose = walk.pose(at: date)
        pose.walking = pose.walking || walk.destination != destination
        return pose
    }
}

struct OfficeScene: View {
    private static let statusHeight: CGFloat = 48
    private static let spacing: CGFloat = 8
    static let statusAreaHeight = statusHeight + spacing

    let roster: OfficeRoster
    let date: Date
    var walks: [PetKind: OfficeWalk] = [:]
    let edward: OfficeEdwardPose
    var reduceMotion = false
    let width: CGFloat

    var body: some View {
        VStack(spacing: Self.spacing) {
            stage(scale: width / OfficeFloor.size.width)
            statusBar
        }
        .frame(width: width)
    }

    private func stage(scale: CGFloat) -> some View {
        let size = OfficeFloor.size
        let tick = reduceMotion ? 0 : max(0, Int(date.timeIntervalSinceReferenceDate * 10))
        return ZStack {
            if let floor = OfficeFloorArt.image {
                Image(decorative: floor, scale: 1)
                    .resizable()
                    .interpolation(.none)
            }
            Canvas { context, _ in
                var scaled = context
                scaled.scaleBy(x: scale, y: scale)
                let ink = OfficeInk(context: scaled)
                if OfficeFloorArt.image == nil { OfficeFloorArt.draw(ink) }
                drawRoomLabels(ink)
                let actors = OfficeActors(ink: ink, tick: tick)

                let occupants = roster.employees.map { employee in
                    (employee, employee.pose(at: date, walk: walks[employee.kind], reduceMotion: reduceMotion))
                }
                let settled = Set(occupants.compactMap { employee, pose in pose.walking ? nil : employee.kind })
                let cast = occupants.map { OfficeActor($0.0, motion: $0.1) } + [OfficeActor(edward)]
                actors.draw(cast, speech: speechLines(settled: settled, tick: tick))
            }
        }
        .frame(width: size.width * scale, height: size.height * scale)
        .overlay(Rectangle().strokeBorder(OfficeInk.color(0x333B51), lineWidth: 1))
        .accessibilityLabel("像素办公室，Edward\(edward.action.title)")
    }

    private func speechLines(settled: Set<PetKind>, tick: Int) -> [OfficePerson: (text: String, accent: Color)] {
        var lines: [OfficePerson: (text: String, accent: Color)] = [:]
        let collaborationAccent = OfficeInk.color(0xF8D67B)
        for kind in roster.collaborators.intersection(settled) {
            let title = kind == .claude ? "协作中" : "与\(PetKind.claude.roleName)协作"
            lines[.employee(kind)] = (title, collaborationAccent)
        }

        let exchange = max(0, Int(date.timeIntervalSinceReferenceDate / 4)) % 3
        let openings = ["在忙啥", "进度咋样", "加油"]
        let replies = ["快好了", "正在收尾", "谢谢"]
        let visits = roster.employees.compactMap { employee -> (visitor: PetKind, host: PetKind)? in
            guard case .visiting(let host) = employee.activity,
                  settled.contains(employee.kind), settled.contains(host) else { return nil }
            return (employee.kind, host)
        }
        for (index, visit) in visits.enumerated() {
            lines[.employee(visit.visitor)] = (openings[(exchange + index) % openings.count], visit.visitor.accent)
            lines[.employee(visit.host)] = (replies[exchange], visit.host.accent)
        }

        let edwardAccent = OfficeInk.color(0xF7C78F)
        if case .inspecting(let worker) = edward.action, settled.contains(worker), tick % 34 < 24,
           roster.employees.contains(where: { $0.kind == worker && ($0.activity == .working || $0.activity == .idle) }) {
            lines[.edward] = (worker == .codex ? "加油" : "干得不错", edwardAccent)
        }

        if let chat = roster.chat {
            var speakers = roster.employees.compactMap { employee -> (OfficePerson, Color)? in
                guard employee.activity == .chatting, settled.contains(employee.kind) else { return nil }
                return (.employee(employee.kind), employee.kind.accent)
            }
            if speakers.count >= 2 {
                if case .chatting = edward.action {
                    speakers.append((.edward, edwardAccent))
                }
                let dialogue = ["歇会儿", "喝杯水", "练得咋样", "回头聊", "好主意", "哈哈"]
                let turn = max(0, Int(date.timeIntervalSince(chat.start) / 3))
                let (person, accent) = speakers[turn % speakers.count]
                lines[person] = (dialogue[turn % dialogue.count], accent)
            }
        }
        if edward.action == .talkingToLeader {
            lines[.edward] = ("谈话中", edwardAccent)
            lines[.employee(.claude)] = ("谈话中", PetKind.claude.accent)
        }
        return lines
    }

    private func drawRoomLabels(_ ink: OfficeInk) {
        for room in OfficeRoom.allCases {
            let x: CGFloat
            let accent: UInt32
            switch room {
            case .boss: (x, accent) = (room.bounds.minX + 9, 0xD6A58F)
            case .leader: (x, accent) = (room.bounds.minX + 9, 0xDD9D82)
            case .gym: (x, accent) = (room.bounds.minX + 9, 0x8EC7AC)
            case .dorm: (x, accent) = (room.bounds.minX + 24, 0xBEA6D1)
            case .hall: (x, accent) = (room.bounds.maxX - 64, 0x8EBDD3)
            }
            let y = room.bounds.minY + 16
            ink.box(x, y - 3, 2, 6, accent)
            ink.label(room.title, x: x + 5, y: y, size: 8, color: OfficeInk.color(accent), anchor: .leading)
        }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            ForEach(roster.employees, id: \.kind) { employee in
                status(for: employee)
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(MeterTheme.ink)
        .monospacedDigit()
        .padding(.horizontal, 12)
        .frame(height: Self.statusHeight)
        .background(OfficeInk.color(0x1B2033))
        .overlay(Rectangle().strokeBorder(OfficeInk.color(0x333B51), lineWidth: 1))
    }

    private func status(for employee: OfficeEmployee) -> some View {
        let role = Text(employee.name + "：").foregroundStyle(employee.kind.accent)
        let status = employee.kind == .claude && edward.action == .talkingToLeader
            ? employee.status + " · 谈话中" : employee.status
        return HStack(spacing: 6) {
            Rectangle()
                .fill(employee.kind.accent)
                .frame(width: 5, height: 5)
                .accessibilityHidden(true)
            Text("\(role)\(status)")
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
