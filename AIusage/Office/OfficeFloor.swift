import CoreGraphics
import Foundation

enum OfficeRoom: CaseIterable {
    case boss, leader, gym, dorm, hall

    var bounds: CGRect {
        switch self {
        case .boss: return CGRect(x: 6, y: 6, width: 190, height: 123)
        case .leader: return CGRect(x: 196, y: 6, width: 94, height: 123)
        case .gym: return CGRect(x: 290, y: 6, width: 128, height: 123)
        case .dorm: return CGRect(x: 6, y: 154, width: 164, height: 88)
        case .hall: return CGRect(x: 170, y: 154, width: 248, height: 88)
        }
    }

    var title: String {
        switch self {
        case .boss: return "老板办公室"
        case .leader: return "\(PetKind.claude.roleName)办公室"
        case .gym: return "健身房"
        case .dorm: return "宿舍"
        case .hall: return "大厅"
        }
    }

    var aboveCorridor: Bool { bounds.minY < OfficeFloor.corridorY }
    var wallAtDoor: CGFloat { aboveCorridor ? bounds.maxY : bounds.minY }

    var doorX: CGFloat {
        switch self {
        case .boss: return 156
        case .leader: return 254
        case .gym: return 354
        case .dorm: return 62
        case .hall: return 192
        }
    }

    var aisleY: CGFloat {
        switch self {
        case .boss, .leader, .gym: return 112
        case .dorm: return 235
        case .hall: return 235
        }
    }

    func contains(_ point: CGPoint) -> Bool {
        bounds.contains(point)
    }
}

enum OfficeGymEquipment: CaseIterable, Hashable {
    case leftTreadmill, weights, rightTreadmill

    var point: CGPoint {
        switch self {
        case .leftTreadmill: return CGPoint(x: 314, y: 84)
        case .weights: return CGPoint(x: 353, y: 84)
        case .rightTreadmill: return CGPoint(x: 392, y: 84)
        }
    }
}

enum OfficeStation: Equatable {
    case leaderDesk, leaderConversation, codexDesk, agyDesk
    case sofa(PetKind), gym(OfficeGymEquipment), bed(PetKind)
    case bossChair, bossSofa, corridor(CGFloat), hallPoint(CGPoint), inspection(PetKind), gymEntrance
    case visit(host: PetKind, visitor: PetKind), chat(PetKind?)

    var room: OfficeRoom? {
        switch self {
        case .bossChair, .bossSofa: return .boss
        case .leaderDesk, .leaderConversation: return .leader
        case .codexDesk, .agyDesk, .sofa, .hallPoint, .inspection, .chat: return .hall
        case .visit(let host, _): return OfficeFloor.desk(for: host).room
        case .gym, .gymEntrance: return .gym
        case .bed: return .dorm
        case .corridor: return nil
        }
    }

    var point: CGPoint {
        switch self {
        // Leave the space below the desk clear for Edward's overhead labels.
        case .leaderDesk: return CGPoint(x: 229, y: 74)
        case .leaderConversation: return CGPoint(x: 229, y: 124)
        case .codexDesk: return CGPoint(x: 222, y: 215)
        case .agyDesk: return CGPoint(x: 298, y: 215)
        case .sofa(let kind): return CGPoint(x: 356 + 20 * lane(for: kind), y: 213)
        case .gym(let equipment): return equipment.point
        case .bed(let kind): return CGPoint(x: 38 + 49 * lane(for: kind), y: 211)
        case .bossChair: return OfficeFloor.bossSeat
        case .bossSofa: return CGPoint(x: 153, y: 80)
        case .corridor(let x): return CGPoint(x: x, y: OfficeFloor.corridorY)
        case .hallPoint(let point): return point
        case .inspection(let kind): return CGPoint(x: kind == .codex ? 240 : 316, y: 187)
        case .gymEntrance: return CGPoint(x: 371, y: 112)
        case .visit(let host, let visitor):
            let desk = OfficeFloor.desk(for: host).point
            let first = PetKind.active.first { $0 != host }
            return CGPoint(x: desk.x + (first == visitor ? 28 : -27), y: desk.y + 10)
        case .chat(let kind):
            switch kind {
            case .claude: return CGPoint(x: 275, y: 181)
            case .codex, .cursor: return CGPoint(x: 306, y: 193)
            case .gemini: return CGPoint(x: 338, y: 181)
            case nil: return CGPoint(x: 306, y: 168)
            }
        }
    }

    private func lane(for kind: PetKind) -> CGFloat {
        switch kind {
        case .claude, .cursor: return 0
        case .codex: return 1
        case .gemini: return 2
        }
    }
}

enum OfficeFloor {
    static let size = CGSize(width: 424, height: 248)
    static let corridorY: CGFloat = 141
    static let doorWidth: CGFloat = 18
    static let bossSeat = CGPoint(x: 80, y: 77)

    static func desk(for kind: PetKind) -> OfficeStation {
        switch kind {
        case .claude: return .leaderDesk
        case .codex, .cursor: return .codexDesk
        case .gemini: return .agyDesk
        }
    }

    static func station(for kind: PetKind, activity: OfficeActivity) -> OfficeStation {
        switch activity {
        case .working, .idle, .unobserved, .awake(.phone), .awake(.visit): return desk(for: kind)
        case .phone: return .sofa(kind)
        case .exercise, .awake(.gym):
            switch kind {
            case .claude: return .gym(.leftTreadmill)
            case .codex, .cursor: return .gym(.weights)
            case .gemini: return .gym(.rightTreadmill)
            }
        case .sleeping: return .bed(kind)
        case .visiting(let host): return .visit(host: host, visitor: kind)
        case .chatting: return .chat(kind)
        }
    }

    /// Route the feet through the room aisle and each door's center.
    /// The origin can be anywhere on an existing route when a destination changes.
    static func route(from origin: CGPoint, to station: OfficeStation) -> [CGPoint] {
        let targetRoom = station.room
        let target = station.point
        let sourceRoom = OfficeRoom.allCases.first { $0.contains(origin) }
        var points = [origin]

        if let sourceRoom {
            let betweenDoorAndAisle = sourceRoom.aboveCorridor
                ? origin.y >= sourceRoom.aisleY : origin.y <= sourceRoom.aisleY
            if sourceRoom != targetRoom && origin.x == sourceRoom.doorX && betweenDoorAndAisle {
                points.append(CGPoint(x: sourceRoom.doorX, y: corridorY))
            } else {
                points += aisleAccess(from: origin, in: sourceRoom)
                if sourceRoom != targetRoom {
                    points.append(CGPoint(x: sourceRoom.doorX, y: sourceRoom.aisleY))
                    points.append(CGPoint(x: sourceRoom.doorX, y: corridorY))
                }
            }
        } else {
            points.append(CGPoint(x: origin.x, y: corridorY))
        }

        if let targetRoom {
            if sourceRoom != targetRoom {
                points.append(CGPoint(x: targetRoom.doorX, y: corridorY))
                points.append(CGPoint(x: targetRoom.doorX, y: targetRoom.aisleY))
            }
            points += aisleAccess(from: target, in: targetRoom).reversed()
        }
        points.append(target)
        return points.reduce(into: []) { route, point in
            if route.last != point { route.append(point) }
        }
    }

    private static func aisleAccess(from point: CGPoint, in room: OfficeRoom) -> [CGPoint] {
        switch room {
        case .boss where point.y <= 77 && (66...121).contains(point.x):
            let exitY = min(point.y, 74)
            return [CGPoint(x: point.x, y: exitY), CGPoint(x: 121, y: exitY), CGPoint(x: 121, y: room.aisleY)]
        case .boss where point.y <= 85 && (129...171).contains(point.x):
            return [CGPoint(x: point.x, y: 85), CGPoint(x: 171, y: 85), CGPoint(x: 171, y: room.aisleY)]
        case .hall where point.y < 200 && (216...340).contains(point.x):
            let gap: CGFloat = point.x < 268 ? 266 : 340
            return [CGPoint(x: gap, y: point.y), CGPoint(x: gap, y: room.aisleY)]
        default:
            return [CGPoint(x: point.x, y: room.aisleY)]
        }
    }
}
