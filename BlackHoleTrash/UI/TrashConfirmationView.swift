import SwiftUI

struct TrashConfirmationView: View {
    let statistics: TrashStatistics

    var body: some View {
        VStack {
            Text("Empty Trash?").font(.headline)
            Text("\(statistics.itemCount) item(s), \(statistics.formattedSize)")
            Text("Permanent deletion normally cannot be undone.")
                .foregroundStyle(.secondary)
        }
    }
}

