import CoreGraphics
import Foundation

struct OfficeWalkPose: Equatable {
    let point: CGPoint
    var walking = false
    var facingLeft = false
}

struct OfficeWalk {
    private struct Segment {
        let origin: CGPoint
        let end: CGPoint
        let duration: TimeInterval
        let facingLeft: Bool
    }

    let destination: OfficeStation
    let arrival: Date
    private let start: Date
    private let segments: [Segment]

    init(from origin: OfficeWalkPose, to destination: OfficeStation, at date: Date, speed: CGFloat = 104) {
        self.destination = destination
        start = date
        let route = origin.point == destination.point ? [origin.point] : OfficeFloor.route(from: origin.point, to: destination)
        var facingLeft = origin.facingLeft
        segments = zip(route, route.dropFirst()).map { point, end in
            if end.x != point.x { facingLeft = end.x < point.x }
            let duration = TimeInterval(hypot(end.x - point.x, end.y - point.y) / speed)
            return Segment(origin: point, end: end, duration: duration, facingLeft: facingLeft)
        }
        arrival = date.addingTimeInterval(segments.reduce(0) { $0 + $1.duration })
    }

    func pose(at date: Date) -> OfficeWalkPose {
        if date >= arrival {
            return OfficeWalkPose(point: destination.point, facingLeft: segments.last?.facingLeft ?? false)
        }
        var remaining = max(0, date.timeIntervalSince(start))
        for segment in segments {
            if remaining < segment.duration {
                let fraction = remaining / segment.duration
                return OfficeWalkPose(
                    point: CGPoint(x: segment.origin.x + (segment.end.x - segment.origin.x) * fraction,
                                   y: segment.origin.y + (segment.end.y - segment.origin.y) * fraction),
                    walking: true,
                    facingLeft: segment.facingLeft
                )
            }
            remaining -= segment.duration
        }
        return OfficeWalkPose(point: destination.point, facingLeft: segments.last?.facingLeft ?? false)
    }
}
