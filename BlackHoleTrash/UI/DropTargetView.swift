import SwiftUI

struct DropTargetView: View {
    let state: DragState

    var body: some View {
        Circle()
            .strokeBorder(
                state == .insideDropZone ? Color.orange.opacity(0.35) : .clear,
                lineWidth: 2
            )
            .background(.clear)
            .accessibilityLabel("BlackHole Trash drop target")
    }
}

