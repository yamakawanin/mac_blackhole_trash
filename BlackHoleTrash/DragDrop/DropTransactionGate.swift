import Foundation

enum DropTransactionGate {
    static func mayMutateFilesystem(
        state: DragState,
        userReleasedMouse: Bool,
        appKitAcceptedDrop: Bool
    ) -> Bool {
        userReleasedMouse &&
        appKitAcceptedDrop &&
        [.dropAccepted, .movingToTrash].contains(state)
    }
}

enum PointerSafetyPolicy {
    static let hidesSystemPointerDuringExternalDrag = false
    static let movesSystemPointerDuringExternalDrag = false
    static let installsGlobalEventTap = false
}

