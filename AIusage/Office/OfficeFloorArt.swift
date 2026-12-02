import SwiftUI

struct OfficeInk {
    var context: GraphicsContext

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rgb: UInt32) {
        box(x, y, w, h, Self.color(rgb))
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) {
        context.fill(
            Path(CGRect(x: x, y: y, width: w, height: h)),
            with: .color(color), style: FillStyle(antialiased: false)
        )
    }

    func label(_ value: String, x: CGFloat, y: CGFloat, size: CGFloat, color: Color,
               anchor: UnitPoint = .center) {
        let text = Text(value).font(.system(size: size, weight: .semibold, design: .monospaced))
            .foregroundStyle(color)
        context.draw(text, at: CGPoint(x: x, y: y), anchor: anchor)
    }

    static func color(_ rgb: UInt32) -> Color {
        Color(red: Double(rgb >> 16) / 255,
              green: Double((rgb >> 8) & 255) / 255,
              blue: Double(rgb & 255) / 255)
    }
}

@MainActor
enum OfficeFloorArt {
    private static let wall: UInt32 = 0x111525
    private static let trim: UInt32 = 0x636788
    private static let shadow: UInt32 = 0x171A2C

    static let image: CGImage? = {
        let renderer = ImageRenderer(content: Canvas(opaque: true) { context, _ in
            draw(OfficeInk(context: context))
        }
        .frame(width: OfficeFloor.size.width, height: OfficeFloor.size.height))
        renderer.scale = 1
        return renderer.cgImage
    }()

    static func draw(_ ink: OfficeInk) {
        ink.box(0, 0, 424, 248, 0x111321)
        ink.box(4, 4, 416, 240, 0x41455E)
        ink.box(6, 128, 412, 28, 0x2A3247)
        ink.box(7, 134, 410, 15, 0x303D54)
        ink.box(8, 134, 408, 1, 0x3D4C64)
        ink.box(8, 148, 408, 1, 0x202B40)
        for x in stride(from: 15, to: 414, by: 16) {
            ink.box(CGFloat(x), 141, 5, 1, 0x4F6076)
        }
        for room in OfficeRoom.allCases {
            drawRoom(room, ink)
        }
        drawFurniture(ink)
    }

    private static func drawRoom(_ room: OfficeRoom, _ ink: OfficeInk) {
        let rect = room.bounds
        let (x, y, w, h) = (rect.minX, rect.minY, rect.width, rect.height)
        let base: UInt32
        let seam: UInt32
        switch room {
        case .boss: (base, seam) = (0x3B3047, 0x493B53)
        case .leader: (base, seam) = (0x393344, 0x483E50)
        case .gym: (base, seam) = (0x253C43, 0x2E4750)
        case .dorm: (base, seam) = (0x322E48, 0x403956)
        case .hall: (base, seam) = (0x28364B, 0x32425A)
        }
        ink.box(x, y, w, h, base)
        for row in 0..<Int((h - 6) / 7) {
            let py = y + 6 + CGFloat(row * 7)
            ink.box(x + 2, py, w - 4, 1, seam)
            let offset = row.isMultiple(of: 2) ? 8 : 20
            for col in stride(from: offset, to: Int(w) - 4, by: 24) {
                ink.box(x + CGFloat(col), py, 1, 6, seam)
            }
        }

        ink.box(x, y, 3, h, wall)
        ink.box(x + w - 3, y, 3, h, wall)
        ink.box(x + 2, y + 2, 1, h - 4, trim)
        let closedY = room.aboveCorridor ? y : y + h - 3
        ink.box(x, closedY, w, 3, wall)
        ink.box(x + 1, closedY + 1, w - 2, 1, trim)

        let door = room.doorX
        let half = OfficeFloor.doorWidth / 2
        let openY = room.aboveCorridor ? y + h - 3 : y
        ink.box(x, openY, door - half - x, 3, wall)
        ink.box(door + half, openY, x + w - door - half, 3, wall)
        ink.box(x + 1, openY + 1, door - half - x - 1, 1, trim)
        ink.box(door + half, openY + 1, x + w - door - half - 1, 1, trim)
        ink.box(door - half, openY, OfficeFloor.doorWidth, 3, 0x64536E)
        ink.box(door - half, openY + 1, OfficeFloor.doorWidth, 1, 0xAE8B87)
        ink.box(door - half - 1, openY - 1, 2, 5, 0x99809A)
        ink.box(door + half - 1, openY - 1, 2, 5, 0x99809A)
    }

    private static func drawFurniture(_ ink: OfficeInk) {
        window(ink, x: 55, y: 8, width: 65)
        window(ink, x: 238, y: 8, width: 39)
        window(ink, x: 356, y: 8, width: 46)

        rug(ink, x: 38, y: 46, w: 85, h: 66, base: 0x543B59, edge: 0x825771)
        rug(ink, x: 207, y: 52, w: 69, h: 46, base: 0x4E3A48, edge: 0x76535D)
        rug(ink, x: 343, y: 191, w: 69, h: 38, base: 0x3E3660, edge: 0x615481)
        rug(ink, x: 300, y: 51, w: 106, h: 53, base: 0x223239, edge: 0x40606A)

        bossFurniture(ink)
        desk(ink, at: OfficeStation.leaderDesk.point, wood: 0xA17458)
        desk(ink, at: OfficeStation.codexDesk.point, wood: 0x567B84)
        desk(ink, at: OfficeStation.agyDesk.point, wood: 0x657A9D)
        sofa(ink, x: 345, y: 198, w: 62, base: 0x765C9D, light: 0xAA8EC7)
        plant(ink, x: 408, y: 164)
        plant(ink, x: 278, y: 108)
        plant(ink, x: 16, y: 166)

        for equipment in OfficeGymEquipment.allCases {
            if equipment == .weights {
                weights(ink, at: equipment.point)
            } else {
                treadmill(ink, at: equipment.point)
            }
        }
        for kind in PetKind.active {
            bed(ink, at: OfficeStation.bed(kind).point, kind: kind)
        }
    }

    private static func window(_ ink: OfficeInk, x: CGFloat, y: CGFloat, width: CGFloat) {
        ink.box(x, y, width, 11, shadow)
        ink.box(x + 2, y + 1, width - 4, 7, 0x497395)
        ink.box(x + 3, y + 1, width - 6, 2, 0x84BED2)
        for dx in stride(from: 9, to: Int(width - 4), by: 12) {
            ink.box(x + CGFloat(dx), y + 1, 2, 7, 0x263D60)
            ink.box(x + CGFloat(dx + 3), y + 5, 5, 1, 0x69A1BB)
        }
        ink.box(x - 1, y + 9, width + 2, 2, 0x777894)
    }

    private static func rug(_ ink: OfficeInk, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                            base: UInt32, edge: UInt32) {
        ink.box(x, y, w, h, edge)
        ink.box(x + 2, y + 2, w - 4, h - 4, base)
        ink.box(x + 5, y + 5, w - 10, 1, edge)
        ink.box(x + 5, y + h - 6, w - 10, 1, edge)
        for dx in [x + 5, x + w - 7] {
            ink.box(dx, y + 5, 2, h - 10, edge)
        }
    }

    private static func bossFurniture(_ ink: OfficeInk) {
        let seat = OfficeFloor.bossSeat
        ink.box(seat.x - 13, seat.y - 23, 26, 29, shadow)
        ink.box(seat.x - 11, seat.y - 22, 22, 24, 0x65476C)
        ink.box(seat.x - 9, seat.y - 22, 18, 3, 0xA3758D)
        ink.box(seat.x - 14, seat.y - 11, 4, 13, 0x8A607E)
        ink.box(seat.x + 10, seat.y - 11, 4, 13, 0x8A607E)
        ink.box(seat.x - 33, seat.y + 1, 69, 21, shadow)
        ink.box(seat.x - 34, seat.y, 68, 16, 0x97614C)
        ink.box(seat.x - 33, seat.y, 66, 2, 0xD4A476)
        ink.box(seat.x - 24, seat.y + 4, 46, 8, 0x513747)
        ink.box(seat.x - 27, seat.y + 5, 10, 4, 0xCEB798)
        ink.box(seat.x - 26, seat.y + 6, 7, 1, 0x987A69)
        ink.box(seat.x + 25, seat.y + 4, 5, 5, 0xE5B775)
        ink.box(seat.x - 33, seat.y + 15, 66, 4, 0x603E42)
        plant(ink, x: 24, y: 46)
        plant(ink, x: 174, y: 43)
        sofa(ink, x: 129, y: 63, w: 48, base: 0x7B5366, light: 0xAC7886)
        ink.box(140, 89, 25, 12, shadow)
        ink.box(138, 88, 25, 8, 0x9A654F)
        ink.box(139, 88, 23, 1, 0xCB8D6C)
        ink.box(151, 90, 7, 3, 0x5C4B72)
    }

    static func screen(at desk: CGPoint) -> CGRect {
        CGRect(x: desk.x + 9, y: desk.y - 15, width: 22, height: 12)
    }

    private static func desk(_ ink: OfficeInk, at p: CGPoint, wood: UInt32) {
        ink.box(p.x - 10, p.y - 9, 19, 15, shadow)
        ink.box(p.x - 8, p.y - 8, 15, 11, 0x4A4D6A)
        ink.box(p.x - 9, p.y + 1, 17, 3, 0x535975)
        ink.box(p.x - 24, p.y - 15, 62, 16, shadow)
        ink.box(p.x - 24, p.y - 15, 61, 11, wood)
        ink.box(p.x - 23, p.y - 15, 59, 1, 0xABB1B0)
        ink.box(p.x - 23, p.y - 5, 59, 3, 0x3B4156)
        ink.box(p.x - 21, p.y - 12, 5, 5, 0xDBAA71)
        ink.box(p.x + 16, p.y - 8, 8, 3, 0x768AA6)
        let screen = screen(at: p)
        ink.box(screen.minX, screen.minY - 4, screen.width, screen.height - 1, 0x889EB4)
        ink.box(screen.minX + 1, screen.minY - 3, screen.width - 2, screen.height - 3, 0x16243A)
        ink.box(screen.minX + 3, screen.minY + 3, 5, 1, 0x3D596F)
        ink.box(p.x - 7, p.y - 7, 15, 2, 0x2E3649)
    }

    private static func sofa(_ ink: OfficeInk, x: CGFloat, y: CGFloat, w: CGFloat,
                             base: UInt32, light: UInt32) {
        ink.box(x, y + 3, w, 21, shadow)
        ink.box(x + 2, y, w - 4, 19, base)
        ink.box(x + 3, y, w - 6, 2, light)
        ink.box(x + 3, y + 8, w - 6, 8, light)
        for dx in [x + 2, x + w / 3, x + w * 2 / 3, x + w - 3] {
            ink.box(dx.rounded(), y + 8, 1, 10, base)
        }
        ink.box(x, y + 6, 4, 12, base)
        ink.box(x + w - 4, y + 6, 4, 12, base)
        ink.box(x + 3, y + 19, w - 6, 2, 0x443450)
        ink.box(x + 5, y + 21, 3, 2, 0xAB8278)
        ink.box(x + w - 8, y + 21, 3, 2, 0xAB8278)
    }

    private static func plant(_ ink: OfficeInk, x: CGFloat, y: CGFloat) {
        ink.box(x - 6, y + 3, 13, 10, shadow)
        ink.box(x - 4, y + 3, 8, 9, 0x9D615A)
        ink.box(x - 5, y + 3, 10, 2, 0xC9836B)
        ink.box(x - 1, y - 9, 2, 14, 0x6BA77C)
        ink.box(x - 6, y - 6, 5, 5, 0x46846E)
        ink.box(x + 1, y - 10, 5, 6, 0x5FA282)
        ink.box(x + 2, y - 2, 5, 4, 0x478A75)
        ink.box(x - 4, y - 9, 3, 3, 0x84BE88)
    }

    private static func treadmill(_ ink: OfficeInk, at p: CGPoint) {
        ink.box(p.x - 11, p.y - 15, 22, 31, shadow)
        ink.box(p.x - 9, p.y - 13, 18, 26, 0x748A9F)
        ink.box(p.x - 6, p.y - 11, 12, 22, 0x323C51)
        ink.box(p.x - 11, p.y - 16, 22, 5, 0x536B85)
        ink.box(p.x - 7, p.y - 15, 14, 2, 0x6ECBB8)
        ink.box(p.x - 9, p.y + 11, 18, 2, 0x52687E)
    }

    private static func weights(_ ink: OfficeInk, at p: CGPoint) {
        ink.box(p.x - 14, p.y - 14, 28, 7, shadow)
        ink.box(p.x - 13, p.y - 14, 26, 3, 0x6C829C)
        for dx: CGFloat in [-9, 0, 9] {
            ink.box(p.x + dx - 4, p.y - 16, 8, 2, 0xB7BDCA)
            ink.box(p.x + dx - 3, p.y - 18, 2, 6, 0x8394B2)
            ink.box(p.x + dx + 1, p.y - 18, 2, 6, 0x8394B2)
        }
        ink.box(p.x - 5, p.y - 5, 10, 19, 0x52617A)
        ink.box(p.x - 4, p.y - 5, 8, 17, 0x6C7195)
        ink.box(p.x - 8, p.y + 13, 16, 2, 0x8192A6)
    }

    private static func bed(_ ink: OfficeInk, at p: CGPoint, kind: PetKind) {
        ink.box(p.x - 16, p.y - 24, 32, 43, shadow)
        ink.box(p.x - 15, p.y - 24, 30, 41, 0x75668B)
        ink.box(p.x - 13, p.y - 21, 26, 35, 0x9E91AA)
        ink.box(p.x - 11, p.y - 19, 22, 9, 0xD2CBDA)
        ink.box(p.x - 10, p.y - 19, 20, 2, 0xF0E7E4)
        blanket(ink, at: p, kind: kind)
        ink.box(p.x - 15, p.y + 15, 30, 3, 0x5A4A70)
    }

    static func blanket(_ ink: OfficeInk, at p: CGPoint, kind: PetKind) {
        let fabric: UInt32
        let edge: UInt32
        switch kind {
        case .claude: (fabric, edge) = (0xA06467, 0xD18F85)
        case .codex: (fabric, edge) = (0x4A807C, 0x7EB8A1)
        case .gemini, .cursor: (fabric, edge) = (0x526F9F, 0x83A3D1)
        }
        ink.box(p.x - 13, p.y - 3, 26, 17, fabric)
        ink.box(p.x - 13, p.y - 3, 26, 3, edge)
        ink.box(p.x - 11, p.y + 9, 22, 1, edge)
        ink.box(p.x - 11, p.y + 11, 22, 1, edge)
    }
}
