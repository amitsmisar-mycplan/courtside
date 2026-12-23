import AVFoundation
import SwiftData
import UIKit

/// Edits metadata only. Preview uses the same composition as exports; Cancel writes nothing.
@MainActor @Observable
final class PlayerHighlightSession {
    let clip: Clip
    let source: URL
    let timeline: AimTimeline
    private(set) var image: UIImage?
    private(set) var imageSize = CGSize(width: 16, height: 9)
    private(set) var duration: Double = 0
    private(set) var selectedTime: Double = 0
    private(set) var frameTime: Double = 0
    private(set) var center: CGPoint?
    var radius = 0.12
    private(set) var isLoading = false
    private(set) var isPreviewing = false
    private(set) var isBuilding = false
    var error: String?
    @ObservationIgnored let player = AVPlayer()
    @ObservationIgnored private var frameTask: Task<Void, Never>?
    @ObservationIgnored private var previewTask: Task<Void, Never>?

    init(clip: Clip, source: URL? = nil) {
        self.clip = clip
        self.source = source ?? clip.fileURL
        timeline = AimTimeline(clipStart: clip.startSeconds, slowMo: source != nil && source == clip.slowMoURL ? clip.slowMo : nil)
    }
    var choice: PlayerHighlight? {
        guard let center, image != nil, !isLoading else { return nil }
        return PlayerHighlight(time: frameTime, x: center.x, y: center.y, radius: radius)
    }
    var canSave: Bool { choice != nil && !isBuilding }
    var canRemove: Bool { clip.playerHighlightData != nil && !isBuilding }
    var timeLimit: Double { max(0, duration - 1.0 / 30) }

    func load() async {
        do {
            duration = try await AVURLAsset(url: source).load(.duration).seconds
            guard duration.isFinite && duration > 0 else { throw SlowMoError.noVideoTrack }
            let stored = clip.playerHighlight?.onFile(window: clip.window, timeline: timeline)
            selectedTime = min(max(stored?.time ?? timeline.fileTime(clip.markTime), 0), timeLimit)
            await loadFrame(at: selectedTime)
            if let stored { center = CGPoint(x: stored.x, y: stored.y); radius = stored.radius }
        } catch { self.error = error.localizedDescription }
    }
    func selectFrame(_ time: Double) {
        editFrame()
        selectedTime = min(max(time, 0), timeLimit)
        center = nil
        frameTask?.cancel()
        let target = selectedTime
        frameTask = Task { await loadFrame(at: target) }
    }
    private func loadFrame(at time: Double) async {
        isLoading = true
        image = nil
        do {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: source))
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            let result = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 60000))
            guard !Task.isCancelled, selectedTime == time else { return }
            image = UIImage(cgImage: result.image)
            imageSize = CGSize(width: result.image.width, height: result.image.height)
            frameTime = result.actualTime.seconds
            isLoading = false
        } catch {
            guard !Task.isCancelled else { return }
            isLoading = false
            self.error = error.localizedDescription
        }
    }
    func place(at location: CGPoint, size: CGSize) {
        guard !isLoading, image != nil, size.width > 0, size.height > 0 else { return }
        center = CGPoint(x: min(max(location.x / size.width, 0), 1), y: min(max(location.y / size.height, 0), 1))
    }
    func previewSize(in bounds: CGSize) -> CGSize {
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }
    func preview() {
        guard let choice, !isBuilding else { return }
        isBuilding = true
        previewTask = Task {
            do {
                let built = try await ExportComposer.build(ExportPlan(source: source, format: .original, label: nil, playerHighlight: choice))
                guard !Task.isCancelled else { return }
                let item = AVPlayerItem(asset: built.asset)
                item.videoComposition = built.videoComposition
                player.replaceCurrentItem(with: item)
                await player.seek(to: CMTime(seconds: max(0, choice.time - 1), preferredTimescale: 60000), toleranceBefore: .zero, toleranceAfter: .zero)
                guard !Task.isCancelled else { return }
                isBuilding = false
                isPreviewing = true
                player.play()
            } catch {
                guard !Task.isCancelled else { return }
                isBuilding = false
                self.error = error.localizedDescription
            }
        }
    }
    func editFrame() {
        previewTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        isPreviewing = false
        isBuilding = false
    }
    func save(in context: ModelContext, removing: Bool = false) -> Bool {
        guard removing || canSave, !isBuilding else { return false }
        let old = clip.playerHighlightData
        if removing { clip.playerHighlight = nil }
        else if var choice { choice.time = timeline.gameTime(choice.time); clip.playerHighlight = choice }
        do { try context.save(); return true }
        catch { clip.playerHighlightData = old; self.error = error.localizedDescription; return false }
    }
    func close() { frameTask?.cancel(); editFrame() }
}
