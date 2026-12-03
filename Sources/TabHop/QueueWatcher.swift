import AppKit
import CoreServices
import Foundation

@MainActor
final class QueueWatcher: ObservableObject {
    static let shared = QueueWatcher()

    // The Shortcuts folder uses the legacy Workflow container on macOS.
    private static let queueURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Mobile Documents/iCloud~is~workflow~my~workflows/Documents/TabHop/queue.txt")
    private static let queueDirectory = queueURL.deletingLastPathComponent()
    private static let queuePlaceholder = queueDirectory.appendingPathComponent(".queue.txt.icloud")
    private static let stateURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/TabHop/state.json")

    @Published var paused = UserDefaults.standard.bool(forKey: "QueuePaused") {
        didSet {
            UserDefaults.standard.set(paused, forKey: "QueuePaused")
            if !paused { requestScan(force: true) }
        }
    }
    @Published private(set) var recent: [Link] = []
    @Published private(set) var statusMessage: String?

    private struct DeliveryState: Codable {
        var delivered: Set<String>
        var recent: [Link]
    }

    private let reader = QueueFileReader()
    private var delivered: Set<String> = []
    private var previouslyDeliveredURLs: Set<String> = []
    private var firstRead = true
    private var retryDelivery = false
    private var fsEventStream: FSEventStreamRef?
    private var fallbackTimer: Timer?
    private var scanTask: Task<Void, Never>?
    private var scanRequested = false
    private var forceScan = false

    private init() {
        loadState()
    }

    func start() {
        guard fallbackTimer == nil else { return }
        let files = FileManager.default
        if firstRead, !files.fileExists(atPath: Self.queueURL.path),
           !files.fileExists(atPath: Self.queuePlaceholder.path) {
            // An empty inbox at setup must deliver the first link sent later.
            firstRead = false
            saveState()
        }
        installEventWatcher()
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if fsEventStream == nil { installEventWatcher() }
                requestScan(force: retryDelivery)
            }
        }
        requestScan(force: true)
    }

    func stop() {
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        scanTask?.cancel()
        if let stream = fsEventStream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            fsEventStream = nil
        }
    }

    private func installEventWatcher() {
        do {
            try FileManager.default.createDirectory(at: Self.queueDirectory, withIntermediateDirectories: true)
        } catch {
            statusMessage = "myTabs is waiting for access to the iCloud Drive queue."
            return
        }
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            { _, info, _, _, _, _ in
                guard let info else { return }
                let watcher = Unmanaged<QueueWatcher>.fromOpaque(info).takeUnretainedValue()
                Task { @MainActor in watcher.requestScan(force: true) }
            },
            &context,
            [Self.queueDirectory.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.15,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
        ) else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return
        }
        fsEventStream = stream
    }

    func checkNow() {
        if fsEventStream == nil { installEventWatcher() }
        requestScan(force: true)
    }

    private func requestScan(force: Bool) {
        guard !paused else { return }
        scanRequested = true
        forceScan = forceScan || force
        guard scanTask == nil else { return }
        scanTask = Task { [weak self] in
            await self?.scan()
        }
    }

    private func scan() async {
        defer { scanTask = nil }
        while scanRequested && !paused && !Task.isCancelled {
            scanRequested = false
            let force = forceScan
            forceScan = false
            do {
                guard let links = try await reader.read(Self.queueURL.path, evenIfUnchanged: force),
                      !paused, !Task.isCancelled else { continue }
                deliver(links)
            } catch {
                statusMessage = "Could not read the iCloud Drive queue. myTabs will retry."
            }
        }
    }

    private func deliver(_ links: [Link]) {
        statusMessage = nil
        retryDelivery = false
        let isFirstRead = firstRead
        firstRead = false
        var changed = isFirstRead || !previouslyDeliveredURLs.isEmpty
        for link in links where !delivered.contains(link.id) {
            if isFirstRead || previouslyDeliveredURLs.contains(link.url.absoluteString) {
                delivered.insert(link.id)
                continue
            }
            if NSWorkspace.shared.open(link.url) {
                delivered.insert(link.id)
                recent.insert(link, at: 0)
                if recent.count > 50 { recent.removeLast() }
                changed = true
            } else {
                retryDelivery = true
            }
        }
        previouslyDeliveredURLs.removeAll()
        if changed { saveState() }
        if retryDelivery { statusMessage = "A browser could not open a link. myTabs will retry." }
    }

    func revealQueue() {
        if FileManager.default.fileExists(atPath: Self.queueURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([Self.queueURL])
        } else {
            NSWorkspace.shared.open(Self.queueDirectory)
        }
    }

    func reopenRecent() {
        for link in recent.reversed() { NSWorkspace.shared.open(link.url) }
    }

    private func loadState() {
        guard let data = try? Data(contentsOf: Self.stateURL) else { return }
        let decoder = JSONDecoder()
        if let state = try? decoder.decode(DeliveryState.self, from: data) {
            delivered = state.delivered
            recent = state.recent
            firstRead = false
        } else if let legacy = try? decoder.decode([String].self, from: data) {
            previouslyDeliveredURLs = Set(legacy.compactMap { raw in
                raw.split(separator: "|", maxSplits: 1).first.flatMap { LinkQueue.webURL($0)?.absoluteString }
            })
            firstRead = false
        }
    }

    private func saveState() {
        do {
            try FileManager.default.createDirectory(at: Self.stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(DeliveryState(delivered: delivered, recent: recent))
            try data.write(to: Self.stateURL, options: .atomic)
        } catch {
            statusMessage = "Could not save delivered links on this Mac."
        }
    }
}
