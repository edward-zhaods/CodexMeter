import SwiftUI

struct CompanyOfficeView: View {
    @ObservedObject var appState: AppState
    let taskProgress: TaskProgressStore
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
        let overrides = OfficeOverrides.environment
        let roster = OfficeRoster(
            snapshot: appState.petActivity,
            moods: appState.petMoods,
            overrides: overrides,
            now: date
        )
        let reservedGym = reservedGym(for: roster, at: date)
        var schedule = edwardRoutine ?? OfficeEdwardRoutine(at: date, override: overrides.edward, reservedGym: reservedGym)
        let advanced = schedule.advance(at: date, reservedGym: reservedGym, chat: roster.chat)
        let nextSchedule = schedule
        return OfficeScene(
            roster: roster, tasks: taskProgress.tasks, date: date, walks: walks,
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
            let origin = employee.activity == .working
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

struct OfficeScene: View {
    private static let statusHeight: CGFloat = 48
    private static let spacing: CGFloat = 8
    static let statusAreaHeight = statusHeight + spacing

    let roster: OfficeRoster
    let tasks: [TaskProgress]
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
        let collaborators = roster.collaborators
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

                var occupants: [(OfficeEmployee?, OfficeWalkPose)] = roster.employees.map { ($0, pose(for: $0)) }
                let settled = Dictionary(uniqueKeysWithValues: occupants.compactMap { employee, pose in
                    employee.flatMap { pose.walking ? nil : ($0.kind, pose.point) }
                })
                let visits = roster.employees.compactMap { employee -> (visitor: PetKind, host: PetKind)? in
                    guard case .visiting(let host) = employee.activity,
                          settled[employee.kind] != nil, settled[host] != nil else { return nil }
                    return (employee.kind, host)
                }
                occupants.append((nil, edward.motion))
                occupants.sort { $0.1.point.y < $1.1.point.y }
                for (employee, pose) in occupants {
                    guard let employee else {
                        actors.drawEdward(edward)
                        continue
                    }
                    if employee.activity == .working && !pose.walking {
                        actors.drawWorkScreen(at: pose.point, beat: tick + OfficePerson.employee(employee.kind).beatOffset)
                    }
                    actors.draw(employee, at: pose.point, walking: pose.walking, facingLeft: pose.facingLeft)
                }
                for (employee, pose) in occupants {
                    guard let employee else {
                        let seatedWorkers = occupants.compactMap { employee, pose -> PetKind? in
                            guard let employee, !pose.walking,
                                  employee.activity == .working || employee.activity == .idle else { return nil }
                            return employee.kind
                        }
                        actors.drawEdwardName(edward, seatedWorkers: seatedWorkers)
                        continue
                    }
                    actors.drawName(employee, at: pose.point, walking: pose.walking,
                                    collaborating: collaborators.contains(employee.kind)
                                        && !visits.contains { $0.host == employee.kind })
                }
                for (agent, kind): (TaskProgress.Agent, PetKind) in [(.codex, .codex), (.agy, .gemini)] {
                    if let task = tasks.first(where: { $0.agent == agent && $0.status.isActive }) {
                        actors.drawTask(task, at: OfficeFloor.desk(for: kind).point, accent: kind.accent)
                    }
                }
                let exchange = max(0, Int(date.timeIntervalSinceReferenceDate / 4)) % 3
                for (index, visit) in visits.enumerated() {
                    guard let visitor = settled[visit.visitor], let host = settled[visit.host] else { continue }
                    let openings = ["在忙啥", "进度咋样", "加油"]
                    let replies = ["快好了", "正在收尾", "谢谢"]
                    actors.drawConversation(openings[(exchange + index) % openings.count], at: visitor,
                                            accent: visit.visitor.accent)
                    if index == visits.firstIndex(where: { $0.host == visit.host }) {
                        actors.drawConversation(replies[exchange], at: host, accent: visit.host.accent)
                    }
                }
                drawGroupConversation(with: actors, settled: settled)
            }
        }
        .frame(width: size.width * scale, height: size.height * scale)
        .overlay(Rectangle().strokeBorder(OfficeInk.color(0x333B51), lineWidth: 1))
        .accessibilityLabel("像素办公室，Edward\(edward.action.title)")
    }

    private func pose(for employee: OfficeEmployee) -> OfficeWalkPose {
        guard employee.activity != .working, let walk = walks[employee.kind],
              !reduceMotion || isAtGym(employee) else {
            return OfficeWalkPose(point: employee.station.point)
        }
        var pose = walk.pose(at: date)
        pose.walking = pose.walking || walk.destination != employee.station
        return pose
    }

    private func isAtGym(_ employee: OfficeEmployee) -> Bool {
        if case .gym = employee.station { return true }
        return false
    }

    private func drawGroupConversation(with actors: OfficeActors, settled: [PetKind: CGPoint]) {
        guard let chat = roster.chat else { return }
        let edwardIsChatting = if case .chatting = edward.action { true } else { false }
        var speakers = roster.employees.compactMap { employee -> (CGPoint, Color, CGSize)? in
            guard employee.activity == .chatting, let point = settled[employee.kind] else { return nil }
            let offset = edwardIsChatting && employee.kind == .codex ? CGSize(width: 35, height: -14) : .zero
            return (point, employee.kind.accent, offset)
        }
        guard speakers.count >= 2 else { return }
        if edwardIsChatting {
            speakers.append((edward.motion.point, OfficeInk.color(0xF7C78F), .zero))
        }
        let lines = ["歇会儿", "喝杯水", "练得咋样", "回头聊", "好主意", "哈哈"]
        let turn = max(0, Int(date.timeIntervalSince(chat.start) / 3))
        let (point, accent, offset) = speakers[turn % speakers.count]
        actors.drawConversation(lines[turn % lines.count], at: point, accent: accent, offset: offset)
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
        return HStack(spacing: 6) {
            Rectangle()
                .fill(employee.kind.accent)
                .frame(width: 5, height: 5)
                .accessibilityHidden(true)
            Text("\(role)\(employee.status)")
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
