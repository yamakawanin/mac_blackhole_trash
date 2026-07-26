import Foundation

protocol TrashFileOperating: Sendable {
    func trashItem(at sourceURL: URL) throws -> URL?
}

struct SystemTrashFileOperator: TrashFileOperating {
    func trashItem(at sourceURL: URL) throws -> URL? {
        var resulting: NSURL?
        try FileManager.default.trashItem(
            at: sourceURL,
            resultingItemURL: &resulting
        )
        return resulting as URL?
    }
}

actor TrashManager {
    private let fileManager = FileManager.default
    private let fileOperator: any TrashFileOperating

    init(fileOperator: any TrashFileOperating = SystemTrashFileOperator()) {
        self.fileOperator = fileOperator
    }

    func statistics() async -> TrashStatistics {
        await Task.detached(priority: .utility) {
            guard let trash = FileManager.default.urls(
                for: .trashDirectory,
                in: .userDomainMask
            ).first else { return .empty }
            return TrashStatisticsScanner.scan(directory: trash)
        }.value
    }

    func moveToTrash(_ urls: [URL]) async -> [URL: Result<URL?, Error>] {
        var results: [URL: Result<URL?, Error>] = [:]
        for url in urls {
            do {
                results[url] = .success(try fileOperator.trashItem(at: url))
            } catch {
                results[url] = .failure(error)
            }
        }
        return results
    }

    func emptyTrash() async throws {
        let trashURLs = fileManager.urls(for: .trashDirectory, in: .userDomainMask)
        guard let trash = trashURLs.first else { throw TrashError.trashDirectoryUnavailable }
        let children = try fileManager.contentsOfDirectory(
            at: trash,
            includingPropertiesForKeys: nil,
            options: []
        )
        var failures: [String] = []
        for child in children {
            do { try fileManager.removeItem(at: child) }
            catch { failures.append("\(child.lastPathComponent): \(error.localizedDescription)") }
        }
        if !failures.isEmpty { throw TrashError.partialFailure(failures) }
    }
}

enum TrashStatisticsScanner {
    static func scan(
        directory: URL,
        fileManager fm: FileManager = .default
    ) -> TrashStatistics {
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey,
            .fileSizeKey, .totalFileAllocatedSizeKey, .contentModificationDateKey
        ]
        let topLevel = (try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: []
        )) ?? []
        let count = topLevel.count
        var bytes: Int64 = 0
        var allocated: Int64 = 0
        var modified: Date?

        func accumulate(_ url: URL, enumerator: FileManager.DirectoryEnumerator?) {
            guard let values = try? url.resourceValues(forKeys: keys) else { return }
            if values.isSymbolicLink == true { enumerator?.skipDescendants() }
            if values.isRegularFile == true || values.isSymbolicLink == true {
                bytes += Int64(values.fileSize ?? 0)
                allocated += Int64(values.totalFileAllocatedSize ?? 0)
            }
            if let date = values.contentModificationDate,
               modified == nil || date > modified! { modified = date }
        }

        for root in topLevel {
            if Task.isCancelled { break }
            accumulate(root, enumerator: nil)
            guard let values = try? root.resourceValues(forKeys: keys),
                  values.isDirectory == true,
                  values.isSymbolicLink != true,
                  let enumerator = fm.enumerator(
                    at: root,
                    includingPropertiesForKeys: Array(keys),
                    options: [],
                    errorHandler: { _, _ in true }
                  )
            else { continue }
            while let child = enumerator.nextObject() as? URL {
                if Task.isCancelled { break }
                accumulate(child, enumerator: enumerator)
            }
        }
        return TrashStatistics(
            itemCount: count,
            totalBytes: bytes,
            allocatedBytes: allocated,
            lastModification: modified
        )
    }
}
