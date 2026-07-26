import Foundation
import Darwin

@MainActor
final class TrashMonitor {
    private var source: DispatchSourceFileSystemObject?
    private var fileDescriptor: Int32 = -1
    private var pendingRefresh: DispatchWorkItem?
    private let refresh: () -> Void

    init(refresh: @escaping () -> Void) { self.refresh = refresh }

    func start() {
        stop()
        guard let trash = FileManager.default.urls(
            for: .trashDirectory,
            in: .userDomainMask
        ).first else { return }
        fileDescriptor = Darwin.open(trash.path, O_EVTONLY)
        guard fileDescriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .delete, .rename, .extend, .attrib],
            queue: DispatchQueue(
                label: "dev.s13k.BlackHoleTrash.trash-monitor",
                qos: .utility
            )
        )
        source.setEventHandler { [weak self] in
            guard let self else { return }
            pendingRefresh?.cancel()
            let work = DispatchWorkItem { [weak self] in
                Task { @MainActor in self?.refresh() }
            }
            pendingRefresh = work
            DispatchQueue.global(qos: .utility).asyncAfter(
                deadline: .now() + 0.35,
                execute: work
            )
        }
        source.setCancelHandler { [fileDescriptor] in
            if fileDescriptor >= 0 { Darwin.close(fileDescriptor) }
        }
        self.source = source
        source.resume()
    }

    func stop() {
        pendingRefresh?.cancel()
        pendingRefresh = nil
        source?.cancel()
        source = nil
        fileDescriptor = -1
    }
}
