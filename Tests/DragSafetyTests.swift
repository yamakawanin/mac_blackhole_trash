import XCTest
@testable import BlackHoleTrash

final class DragSafetyTests: XCTestCase {
    func testNoFilesystemMutationBeforeAcceptedRelease() {
        for state in [DragState.detected, .hovering, .insideMagneticRange, .insideDropZone] {
            XCTAssertFalse(
                DropTransactionGate.mayMutateFilesystem(
                    state: state,
                    userReleasedMouse: false,
                    appKitAcceptedDrop: false
                )
            )
        }
        XCTAssertFalse(
            DropTransactionGate.mayMutateFilesystem(
                state: .dropAccepted,
                userReleasedMouse: true,
                appKitAcceptedDrop: false
            )
        )
        XCTAssertTrue(
            DropTransactionGate.mayMutateFilesystem(
                state: .dropAccepted,
                userReleasedMouse: true,
                appKitAcceptedDrop: true
            )
        )
    }

    func testCancelledDragCannotMutate() {
        XCTAssertFalse(
            DropTransactionGate.mayMutateFilesystem(
                state: .cancelled,
                userReleasedMouse: true,
                appKitAcceptedDrop: false
            )
        )
    }

    func testSystemPointerIsNeverControlled() {
        XCTAssertFalse(PointerSafetyPolicy.hidesSystemPointerDuringExternalDrag)
        XCTAssertFalse(PointerSafetyPolicy.movesSystemPointerDuringExternalDrag)
        XCTAssertFalse(PointerSafetyPolicy.installsGlobalEventTap)
    }
}

