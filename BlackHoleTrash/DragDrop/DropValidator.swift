import Foundation

struct DropValidator {
    func validate(_ urls: [URL]) -> Result<[URL], Error> {
        guard !urls.isEmpty else { return .failure(TrashError.unsupportedURL(URL(fileURLWithPath: ""))) }
        var accepted: [URL] = []
        for rawURL in urls {
            let url = rawURL.standardizedFileURL
            guard url.isFileURL else { return .failure(TrashError.invalidURL(url)) }
            guard FileManager.default.fileExists(atPath: url.path) else {
                return .failure(TrashError.inaccessible(url))
            }
            if let trash = FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first,
               url.path == trash.path || url.path.hasPrefix(trash.path + "/") {
                return .failure(TrashError.unsupportedURL(url))
            }
            if url.path == "/" || url.path == NSHomeDirectory() {
                return .failure(TrashError.unsupportedURL(url))
            }
            accepted.append(url)
        }
        return .success(accepted)
    }
}

