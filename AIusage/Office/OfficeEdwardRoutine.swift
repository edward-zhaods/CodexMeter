import CoreGraphics
import Foundation

enum OfficeEdwardActivity: String {
    case phone, sofa, walk, gym, talk

    static let rotation: [Self] = [.phone, .sofa, .walk, .gym]
}

enum OfficeEdwardAction: Equatable {
    case phone, resting, walking, standing, inspecting(PetKind), exercising(OfficeGymEquipment), waitingForGym, chatting
    case talkingToLeader

    var title: String {
        switch self {
        case .phone: return "在看手机"
        case .resting: return "在沙发上休息"
        case .walking, .standing: return "在闲逛"
        case .inspecting: return "在视察工位"
        case .exercising: return "在健身"
        case .waitingForGym: return "在等健身器材"
        case .chatting: return "在闲聊"
        case .talkingToLeader: return "在和组长谈话"
        }
    }
}

struct OfficeEdwardPose {
    let motion: OfficeWalkPose
    let action: OfficeEdwardAction
}

struct OfficeEdwardRoutine {
    private struct Stop {
        let walk: OfficeWalk
        let action: OfficeEdwardAction
        var departure: Date? = nil
    }

    private struct Visit {
        let activity: OfficeEdwardActivity
        let stops: [Stop]
        let endsAt: Date?

        func stop(at date: Date) -> Stop {
            stops.first { $0.departure.map { date < $0 } ?? true } ?? stops[stops.count - 1]
        }

        func pose(at date: Date) -> OfficeEdwardPose {
            let stop = stop(at: date)
            let motion = stop.walk.pose(at: date)
            return OfficeEdwardPose(motion: motion, action: motion.walking ? .walking : stop.action)
        }
    }

    private static let corridorStops: [CGFloat] = [40, 92, 144, 215, 272, 322, 383]
    private static let hallStops: [CGPoint] = [
        CGPoint(x: 192, y: 183), CGPoint(x: 217, y: 234), CGPoint(x: 269, y: 234),
        CGPoint(x: 317, y: 234), CGPoint(x: 386, y: 234)
    ]

    private let override: OfficeEdwardActivity?
    private var random: OfficeRandom
    private var remaining: [OfficeEdwardActivity] = [.sofa, .walk, .gym]
    private var visit: Visit
    private var chatWalk: OfficeWalk?
    private var lastJoinedChat: Date?

    init(at date: Date, override: OfficeEdwardActivity?, reservedGym: Set<OfficeGymEquipment>, leaderAtDesk: Bool,
         seed: UInt64 = 0xED_0F_F1_CE) {
        self.override = override
        var random = OfficeRandom(seed: seed)
        visit = Self.makeVisit(override ?? .phone, from: nil, at: date,
                               fixed: override != nil, reservedGym: reservedGym,
                               leaderAtDesk: leaderAtDesk, random: &random)
        self.random = random
    }

    func pose(at date: Date) -> OfficeEdwardPose {
        guard let chatWalk else { return visit.pose(at: date) }
        let motion = chatWalk.pose(at: date)
        return OfficeEdwardPose(motion: motion, action: motion.walking ? .walking : .chatting)
    }

    /// Returns true when a new route or visit needs to be stored by the view.
    mutating func advance(at date: Date, reservedGym: Set<OfficeGymEquipment>, chat: OfficeChat?,
                          leaderAtDesk: Bool) -> Bool {
        if visit.activity == .talk {
            let target = visit.stops[0]
            guard leaderAtDesk != (target.action == .talkingToLeader) else { return false }
            let stop = Self.conversationStop(from: target.walk.pose(at: date), at: date, leaderAtDesk: leaderAtDesk)
            visit = Visit(activity: .talk, stops: [stop], endsAt: nil)
            return true
        }

        if let chatWalk {
            guard chat == nil else { return false }
            self.chatWalk = nil
            let target = visit.stop(at: date)
            let origin = chatWalk.pose(at: date)
            if target.action == .talkingToLeader {
                resumeRoaming(from: origin, at: date)
                return true
            }
            let stop = Self.approach(target.walk.destination, action: target.action, from: origin, at: date)
            let end = max(visit.endsAt ?? date, stop.walk.arrival.addingTimeInterval(2))
            visit = Visit(activity: .walk, stops: [stop], endsAt: end)
            return true
        }

        var changed = false
        while let deadline = visit.endsAt, date >= deadline {
            let origin = visit.pose(at: deadline).motion
            let activity = override ?? nextActivity()
            visit = Self.makeVisit(activity, from: origin, at: deadline,
                                   fixed: override != nil, reservedGym: reservedGym,
                                   leaderAtDesk: leaderAtDesk, random: &random)
            changed = true
        }

        if visit.activity == .walk {
            if visit.stop(at: date).action == .talkingToLeader {
                if leaderAtDesk { return changed }
                resumeRoaming(from: visit.pose(at: date).motion, at: date)
                return true
            }
            if let chat, chat.edwardMayJoin, lastJoinedChat != chat.start {
                chatWalk = Self.approach(.chat(nil), action: .chatting, from: visit.pose(at: date).motion, at: date).walk
                lastJoinedChat = chat.start
                return true
            }
        }

        guard visit.activity == .gym else { return changed }
        let needsEquipment: Bool
        switch visit.stops[0].action {
        case .exercising(let equipment): needsEquipment = reservedGym.contains(equipment)
        case .waitingForGym: needsEquipment = reservedGym.count < OfficeGymEquipment.allCases.count
        default: needsEquipment = false
        }
        guard needsEquipment else { return changed }

        let origin = visit.pose(at: date).motion
        let stop = Self.gymStop(from: origin, at: date, reservedGym: reservedGym, random: &random)
        visit = Visit(activity: .gym, stops: [stop], endsAt: visit.endsAt)
        return true
    }

    private mutating func nextActivity() -> OfficeEdwardActivity {
        if remaining.isEmpty { remaining = OfficeEdwardActivity.rotation }
        let choices = remaining.indices.filter { remaining[$0] != visit.activity }
        return remaining.remove(at: choices[random.next(in: 0...(choices.count - 1))])
    }

    private static func makeVisit(
        _ activity: OfficeEdwardActivity, from origin: OfficeWalkPose?, at date: Date,
        fixed: Bool, reservedGym: Set<OfficeGymEquipment>, leaderAtDesk: Bool, random: inout OfficeRandom
    ) -> Visit {
        let duration = TimeInterval(random.next(in: 30...120))
        let stop: Stop
        switch activity {
        case .phone:
            stop = approach(.bossChair, action: .phone, from: origin, at: date)
        case .sofa:
            let action: OfficeEdwardAction = random.next(in: 0...1) == 0 ? .resting : .phone
            stop = approach(.bossSofa, action: action, from: origin, at: date)
        case .gym:
            stop = gymStop(from: origin, at: date, reservedGym: reservedGym, random: &random)
        case .talk:
            stop = conversationStop(from: origin, at: date, leaderAtDesk: leaderAtDesk)
        case .walk:
            let start = origin ?? OfficeWalkPose(point: OfficeStation.corridor(72).point)
            return roam(from: start, at: date, duration: duration, leaderAtDesk: leaderAtDesk, random: &random)
        }
        let deadline = fixed ? nil : stop.walk.arrival.addingTimeInterval(duration)
        return Visit(activity: activity, stops: [stop], endsAt: deadline)
    }

    private static func conversationStop(from origin: OfficeWalkPose?, at date: Date, leaderAtDesk: Bool) -> Stop {
        let station: OfficeStation = leaderAtDesk ? .leaderConversation : .bossChair
        return approach(station, action: leaderAtDesk ? .talkingToLeader : .phone, from: origin, at: date)
    }

    private static func gymStop(
        from origin: OfficeWalkPose?, at date: Date,
        reservedGym: Set<OfficeGymEquipment>, random: inout OfficeRandom
    ) -> Stop {
        let free = OfficeGymEquipment.allCases.filter { !reservedGym.contains($0) }
        guard !free.isEmpty else {
            return approach(.gymEntrance, action: .waitingForGym, from: origin, at: date)
        }
        let equipment = free[random.next(in: 0...(free.count - 1))]
        return approach(.gym(equipment), action: .exercising(equipment), from: origin, at: date)
    }

    private mutating func resumeRoaming(from origin: OfficeWalkPose, at date: Date) {
        let remainingDuration = max(0, visit.endsAt?.timeIntervalSince(date) ?? 0)
        visit = Self.roam(from: origin, at: date, duration: remainingDuration, leaderAtDesk: false, random: &random)
    }

    private static func roam(
        from origin: OfficeWalkPose, at date: Date, duration: TimeInterval, leaderAtDesk: Bool,
        random: inout OfficeRandom
    ) -> Visit {
        let first = randomStop(corridorStops.map(OfficeStation.corridor), excluding: origin.point, random: &random)
        var stop = approach(first, action: .standing, from: origin, at: date)
        var deadline = stop.walk.arrival.addingTimeInterval(duration)
        var stops: [Stop] = []
        var mayTalk = leaderAtDesk
        var index = 0
        while true {
            let dwell: Int
            if stop.action == .talkingToLeader {
                dwell = random.next(in: 20...40)
                // Give a late conversation its full dwell before the next activity.
                deadline = max(deadline, stop.walk.arrival.addingTimeInterval(TimeInterval(dwell)))
            } else {
                dwell = random.next(in: 1...3) + (stop.walk.destination.isInspection ? 3 : 0)
            }
            let departure = min(deadline, stop.walk.arrival.addingTimeInterval(TimeInterval(dwell)))
            stop.departure = departure
            stops.append(stop)
            if departure == deadline { break }

            let point = stop.walk.destination.point
            let station: OfficeStation
            let action: OfficeEdwardAction
            switch index % 4 {
            case 0:
                station = randomStop(hallStops.map(OfficeStation.hallPoint), excluding: point, random: &random)
                action = .standing
            case 1 where random.next(in: 0...2) == 0:
                switch random.next(in: 0...(mayTalk ? 2 : 1)) {
                case 2:
                    station = .leaderConversation
                    action = .talkingToLeader
                    mayTalk = false
                case let workerIndex:
                    let worker: PetKind = workerIndex == 0 ? .codex : .gemini
                    station = .inspection(worker)
                    action = .inspecting(worker)
                }
            case 1, 2:
                station = randomStop(hallStops.map(OfficeStation.hallPoint), excluding: point, random: &random)
                action = .standing
            default:
                station = randomStop(corridorStops.map(OfficeStation.corridor), excluding: point, random: &random)
                action = .standing
            }
            let origin = stop.walk.pose(at: departure)
            let next = approach(station, action: action, from: origin, at: departure)
            if next.walk.arrival >= deadline {
                if stop.action == .talkingToLeader {
                    deadline = departure
                } else {
                    stops[stops.count - 1].departure = deadline
                }
                break
            }
            stop = next
            index += 1
        }
        return Visit(activity: .walk, stops: stops, endsAt: deadline)
    }

    private static func randomStop(
        _ stops: [OfficeStation], excluding point: CGPoint, random: inout OfficeRandom
    ) -> OfficeStation {
        let choices = stops.filter { $0.point != point }
        return choices[random.next(in: 0...(choices.count - 1))]
    }

    private static func approach(
        _ station: OfficeStation, action: OfficeEdwardAction, from origin: OfficeWalkPose?, at date: Date
    ) -> Stop {
        let walk = OfficeWalk(from: origin ?? OfficeWalkPose(point: station.point), to: station, at: date, speed: 54)
        return Stop(walk: walk, action: action)
    }
}

private extension OfficeStation {
    var isInspection: Bool {
        if case .inspection = self { return true }
        return false
    }
}
