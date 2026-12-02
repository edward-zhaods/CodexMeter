import Foundation

struct OfficeRandom {
    var seed: UInt64

    // SplitMix64 keeps schedules reproducible across launches.
    mutating func next(in range: ClosedRange<Int>) -> Int {
        seed &+= 0x9E3779B97F4A7C15
        var value = seed
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        value ^= value >> 31
        return range.lowerBound + Int(value % UInt64(range.count))
    }
}

enum OfficeAwakePhase: String {
    case gym, phone, visit

    static func resolve(elapsed: TimeInterval, kind: PetKind) -> Self {
        // Keep each cycle twelve minutes so reopening the window can jump straight to the current phase.
        let cycleMinutes = 12
        let cycle = TimeInterval(cycleMinutes * 60)
        let index = UInt64(exactly: floor(elapsed / cycle)) ?? 0
        let lane = UInt64(PetKind.active.firstIndex(of: kind) ?? 0)
        var random = OfficeRandom(seed: (index &* 3) &+ lane)
        let gym = random.next(in: 3...5)
        let minutesAfterGym = cycleMinutes - gym
        let phone = random.next(in: max(3, minutesAfterGym - 5)...min(5, minutesAfterGym - 3))
        let minute = elapsed.truncatingRemainder(dividingBy: cycle) / 60
        if minute < Double(gym) { return .gym }
        return minute < Double(gym + phone) ? .phone : .visit
    }
}

enum OfficeActivity: Equatable {
    case working, idle, phone, exercise, sleeping, unobserved
    case awake(OfficeAwakePhase), visiting(PetKind), chatting

    static let bedtime: TimeInterval = 2 * 3_600
    static let wakeTime: TimeInterval = bedtime + 7 * 3_600

    static func resolve(idle: TimeInterval?, kind: PetKind, phase: OfficeAwakePhase? = nil) -> Self {
        guard let idle, idle.isFinite, idle >= 0 else { return .unobserved }
        switch idle {
        case ..<180: return .working
        case ..<1_200: return .idle
        case ..<2_400: return .phone
        case ..<bedtime: return .exercise
        case ..<wakeTime: return .sleeping
        default: return .awake(phase ?? .resolve(elapsed: idle - wakeTime, kind: kind))
        }
    }

    var canChat: Bool {
        switch self {
        case .idle, .phone, .exercise, .awake, .visiting, .chatting: return true
        case .working, .sleeping, .unobserved: return false
        }
    }

    var title: String {
        switch self {
        case .working: return "工作中"
        case .idle: return "发呆"
        case .phone, .awake(.phone), .awake(.visit): return "看手机"
        case .exercise: return "健身"
        case .sleeping: return "睡觉"
        case .unobserved: return "无活动"
        case .awake(.gym): return "起床健身"
        case .visiting(let host): return "找\(host.roleName)聊天"
        case .chatting: return "闲聊中"
        }
    }
}

struct OfficeOverrides {
    static let environment = Self(ProcessInfo.processInfo.environment["AIUSAGE_OFFICE_OVERRIDE"])

    let idleTimes: [PetKind: TimeInterval]
    let awakePhases: [PetKind: OfficeAwakePhase]
    let stamina: [PetKind: Double]
    let edward: OfficeEdwardActivity?
    let forceChat: Bool

    init(_ rawValue: String?) {
        var times: [PetKind: TimeInterval] = [:]
        var phases: [PetKind: OfficeAwakePhase] = [:]
        var stamina: [PetKind: Double] = [:]
        var edward: OfficeEdwardActivity?
        var forceChat = false
        for entry in (rawValue ?? "").split(separator: ",") {
            let pair = entry.split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
            guard pair.count == 2 else { continue }
            switch pair[0] {
            case "codex_stamina", "agy_stamina":
                if let percent = Double(pair[1]), (0...100).contains(percent) {
                    stamina[pair[0] == "codex_stamina" ? .codex : .gemini] = percent
                }
                continue
            case "edward":
                if let activity = OfficeEdwardActivity(rawValue: pair[1]) { edward = activity }
                continue
            case "chat":
                forceChat = pair[1] == "on"
                continue
            default: break
            }

            guard let kind = PetKind.active.first(where: { $0.meterProvider.rawValue.lowercased() == pair[0] })
            else { continue }

            let value = pair[1]
            if value == "working" {
                times[kind] = 0
                phases[kind] = nil
                continue
            }
            let parts = value.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
            let duration = parts[0]
            guard let amount = Double(duration.dropLast()), amount >= 0 else { continue }
            let multiplier: TimeInterval
            switch duration.last {
            case "m": multiplier = 60
            case "h": multiplier = 3_600
            default: continue
            }
            let seconds = amount * multiplier
            guard seconds.isFinite else { continue }
            let phase = parts.count == 2 ? OfficeAwakePhase(rawValue: String(parts[1])) : nil
            guard parts.count == 1 || phase != nil else { continue }
            times[kind] = seconds
            phases[kind] = phase
        }
        idleTimes = times
        awakePhases = phases
        self.stamina = stamina
        self.edward = edward
        self.forceChat = forceChat
    }
}

struct OfficeEmployee {
    let kind: PetKind
    let idle: TimeInterval?
    let stamina: Double?
    var activity: OfficeActivity

    var name: String { kind.roleName }
    var station: OfficeStation { OfficeFloor.station(for: kind, activity: activity) }

    var status: String {
        if stamina?.rounded() == 0 { return "没体力了，睡觉中" }
        let elapsed: TimeInterval
        switch activity {
        case .idle, .phone, .exercise: elapsed = idle ?? 0
        case .sleeping: elapsed = (idle ?? OfficeActivity.bedtime) - OfficeActivity.bedtime
        default: return activity.title
        }
        let minutes = Int(elapsed / 60)
        guard minutes >= 60 else { return "\(activity.title) \(minutes) 分钟" }
        let remainder = minutes % 60
        let hours = "\(minutes / 60) 小时"
        return "\(activity.title) \(hours)\(remainder > 0 ? " \(remainder) 分钟" : "")"
    }
}

struct OfficeChat: Equatable {
    let start: Date
    let edwardMayJoin: Bool

    static func resolve(at date: Date, eligibleCount: Int, forced: Bool) -> Self? {
        guard eligibleCount >= 2 else { return nil }
        // A 12.5-minute slot with up to 2.5 minutes of jitter gives 10–15 minutes between starts.
        let slotLength: TimeInterval = 750
        let slot = floor(date.timeIntervalSinceReferenceDate / slotLength)
        var random = OfficeRandom(seed: UInt64(bitPattern: Int64(exactly: slot) ?? 0) ^ 0x0FF1_CE)
        let offset = forced ? 0 : TimeInterval(random.next(in: 0...150))
        let start = Date(timeIntervalSinceReferenceDate: slot * slotLength + offset)
        let duration = TimeInterval(random.next(in: 120...180))
        let elapsed = date.timeIntervalSince(start)
        guard forced || (elapsed >= 0 && elapsed < duration) else { return nil }
        return Self(start: start, edwardMayJoin: forced || random.next(in: 0...2) == 0)
    }
}

struct OfficeRoster {
    let employees: [OfficeEmployee]
    let chat: OfficeChat?

    init(snapshot: PetActivitySnapshot, moods: [PetKind: PetMood], overrides: OfficeOverrides,
         stamina: [PetKind: Double] = [:], now: Date) {
        let base = PetKind.active.map { kind in
            let latest = moods[kind] == .offline ? nil : snapshot.latest(for: kind)
            let idle = overrides.idleTimes[kind] ?? latest.map { max(0, now.timeIntervalSince($0)) }
            let remaining = kind == .claude ? nil : overrides.stamina[kind] ?? stamina[kind]
            return OfficeEmployee(
                kind: kind, idle: idle, stamina: remaining,
                activity: remaining?.rounded() == 0
                    ? .sleeping
                    : .resolve(idle: idle, kind: kind, phase: overrides.awakePhases[kind])
            )
        }
        let eligible = Set(base.filter { employee in
            guard employee.activity.canChat else { return false }
            if case .awake = employee.activity, overrides.awakePhases[employee.kind] != nil {
                return overrides.forceChat
            }
            return true
        }.map(\.kind))
        let chat = OfficeChat.resolve(at: now, eligibleCount: eligible.count,
                                      forced: overrides.forceChat)
        let worker = base.first { $0.activity == .working }?.kind
        self.chat = chat
        employees = base.map { employee in
            var employee = employee
            if chat != nil, eligible.contains(employee.kind) {
                employee.activity = .chatting
            } else if employee.activity == .awake(.visit), let worker {
                employee.activity = .visiting(worker)
            }
            return employee
        }
    }

    var destinations: [OfficeStation] { employees.map(\.station) }

    var collaborators: Set<PetKind> {
        let working = employees.filter { $0.activity == .working }.map(\.kind)
        return working.contains(.claude) && working.count > 1 ? Set(working) : []
    }
}
