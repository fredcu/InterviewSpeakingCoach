import Foundation

/// Download, selection and error state for the on-device models page. Created once at the app
/// entry and injected through the environment, so leaving the page or switching tabs never
/// interrupts a download.
@MainActor
final class OnDeviceModels: ObservableObject {
    @Published private(set) var downloadedIDs: Set<String> = []
    @Published private(set) var downloadingID: String?
    @Published private(set) var progress: Double = 0
    @Published private(set) var errors: [String: String] = [:]
    @Published private(set) var storageBlocked: Set<String> = []

    let store: OnDeviceStore
    private let settings: AppSettings
    private let logURL: URL
    private var downloadTask: Task<Void, Never>?

    /// Frees the weights of a model that is about to be deleted; set by the app entry.
    var releaseWeights: (@Sendable (String) async -> Void)?

    init(settings: AppSettings,
         store: OnDeviceStore = OnDeviceStore(),
         logURL: URL = OnDeviceLog.defaultFileURL()) {
        self.settings = settings
        self.store = store
        self.logURL = logURL
    }

    var selectedID: String { settings.onDeviceModelID }

    var selectedModel: OnDeviceModel? {
        OnDeviceCatalog.model(id: settings.onDeviceModelID)
    }

    var isDownloading: Bool { downloadingID != nil }

    func isSelected(_ model: OnDeviceModel) -> Bool { settings.onDeviceModelID == model.id }

    func error(for model: OnDeviceModel) -> String? { errors[model.id] }

    func progress(for model: OnDeviceModel) -> Double {
        downloadingID == model.id ? progress : 0
    }

    func isStorageBlocked(_ model: OnDeviceModel) -> Bool { storageBlocked.contains(model.id) }

    /// Launch: read `.complete` markers and drop a selection whose folder or catalog entry is gone.
    func load() async {
        downloadedIDs = Set(await store.downloadedModelIDs())
        refreshStorage()
        let selected = settings.onDeviceModelID
        guard !selected.isEmpty else { return }
        if OnDeviceCatalog.model(id: selected) == nil || !downloadedIDs.contains(selected) {
            settings.onDeviceModelID = ""
        }
    }

    func refreshStorage() {
        let available = OnDeviceDisk.availableCapacity(
            for: OnDeviceDisk.volumeDirectory(for: store.modelsDirectory))
        storageBlocked = Set(OnDeviceCatalog.all.filter { model in
            !downloadedIDs.contains(model.id)
                && !OnDeviceDisk.hasEnoughStorage(
                    available: available,
                    required: OnDeviceDisk.requiredBytes(forDownloadBytes: model.downloadBytes))
        }.map(\.id))
    }

    // MARK: - Actions

    func select(_ model: OnDeviceModel) {
        settings.onDeviceModelID = model.id
    }

    /// Only one download runs at a time; asking for a second one is ignored.
    func download(_ model: OnDeviceModel) {
        guard downloadTask == nil else { return }
        errors[model.id] = nil
        downloadingID = model.id
        progress = 0
        OnDeviceScreenAwake.begin()
        downloadTask = Task { [weak self] in
            await self?.runDownload(model)
        }
    }

    func cancelDownload() {
        downloadTask?.cancel()
    }

    /// A failed delete keeps the row where it is: the files are still on disk, so pretending the
    /// model is gone would only hide the problem until the next launch.
    func delete(_ model: OnDeviceModel) {
        Task {
            await releaseWeights?(model.id)
            do {
                let bytes = try await store.delete(model)
                downloadedIDs.remove(model.id)
                errors[model.id] = nil
                if settings.onDeviceModelID == model.id {
                    settings.onDeviceModelID = ""
                }
                OnDeviceLog.delete(model: model, bytes: bytes, error: nil, to: logURL)
                refreshStorage()
            } catch {
                errors[model.id] = error.localizedDescription
                OnDeviceLog.delete(model: model, bytes: nil,
                                   error: error.localizedDescription, to: logURL)
            }
        }
    }

    // MARK: - Internals

    private func runDownload(_ model: OnDeviceModel) async {
        do {
            let report = try await store.download(model) { [weak self] bytes in
                Task { @MainActor in
                    guard let self, self.downloadingID == model.id else { return }
                    self.progress = min(1, Double(bytes) / Double(max(model.downloadBytes, 1)))
                }
            }
            OnDeviceLog.download(model: model, report: report, error: nil, to: logURL)
            downloadedIDs.insert(model.id)
            // First finished download becomes the selection; an existing pick is left alone.
            if settings.onDeviceModelID.isEmpty {
                settings.onDeviceModelID = model.id
            }
            endDownload()
            refreshStorage()
        } catch {
            let cancelled = error is CancellationError || (error as? URLError)?.code == .cancelled
            OnDeviceLog.download(model: model,
                                 report: nil,
                                 error: cancelled ? L("已取消下载") : error.localizedDescription,
                                 to: logURL)
            if !cancelled {
                errors[model.id] = error.localizedDescription
                refreshStorage()
            }
            endDownload()
        }
    }

    private func endDownload() {
        downloadTask = nil
        downloadingID = nil
        progress = 0
        OnDeviceScreenAwake.end()
    }

}
