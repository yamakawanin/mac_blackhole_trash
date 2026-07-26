import Foundation

enum DragState: String, Sendable {
    case idle
    case detected
    case hovering
    case insideMagneticRange
    case insideDropZone
    case dropAccepted
    case movingToTrash
    case consuming
    case completed
    case cancelled
    case failed
}

