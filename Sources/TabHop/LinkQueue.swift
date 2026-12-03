import Foundation

struct Link: Codable, Identifiable, Sendable {
    let id: String
    let url: URL
    let title: String

    var display: String {
        title.isEmpty ? url.host ?? url.absoluteString : title
    }
}

enum LinkQueue {
    static func parse(_ data: Data) -> [Link] {
        String(decoding: data, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .compactMap { parseLine($0) }
    }

    private static func parseLine(_ line: Substring) -> Link? {
        let fields = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
        if fields.count >= 2,
           let timestamp = Double(fields[0]), timestamp.isFinite,
           let url = webURL(fields[1]) {
            let title = fields.count == 3 ? fields[2].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            return Link(id: "\(timestamp)|\(url.absoluteString)", url: url, title: title)
        }
        guard let raw = fields.first, let url = webURL(raw) else { return nil }
        return Link(id: url.absoluteString, url: url, title: "")
    }

    static func webURL(_ input: Substring) -> URL? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.contains(where: \.isWhitespace),
              let url = URL(string: value), let host = url.host, !host.isEmpty,
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
        return url
    }
}

actor QueueFileReader {
    private struct Stamp: Equatable {
        let modified: Date?
        let bytes: Int?
        let identifier: String?
    }

    private var lastRead: Stamp?

    func read(_ path: String, evenIfUnchanged: Bool) throws -> [Link]? {
        let fm = FileManager.default
        let queue = URL(fileURLWithPath: path)
        let values: URLResourceValues
        do {
            values = try queue.resourceValues(forKeys: [
                .contentModificationDateKey, .fileSizeKey, .fileResourceIdentifierKey,
                .ubiquitousItemDownloadingStatusKey,
            ])
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            let stub = queue.deletingLastPathComponent().appendingPathComponent(".\(queue.lastPathComponent).icloud")
            if fm.fileExists(atPath: stub.path) {
                try? fm.startDownloadingUbiquitousItem(at: queue)
            }
            lastRead = nil
            return nil
        }
        if values.ubiquitousItemDownloadingStatus == .notDownloaded {
            try fm.startDownloadingUbiquitousItem(at: queue)
            return nil
        }
        let stamp = Stamp(
            modified: values.contentModificationDate,
            bytes: values.fileSize,
            identifier: values.fileResourceIdentifier.map { String(describing: $0) }
        )
        guard evenIfUnchanged || stamp != lastRead else { return nil }

        let data = try Data(contentsOf: queue)
        let links = LinkQueue.parse(data)
        lastRead = stamp
        return links
    }
}
