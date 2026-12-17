import AppKit
import CoreMedia
@preconcurrency import ScreenCaptureKit

/// A filter and its exact geometry stay together until the stream has stopped.
struct ResolvedTarget {
    let filter: SCContentFilter
    let sourceRect: CGRect?
    let pixels: PixelSize
    let displayID: CGDirectDisplayID?
    let windowID: CGWindowID?
    /// The app always leaves its own sounds out. Only the audio harness, whose filter holds
    /// nothing but its own window and test tone, records the current process.
    var excludesOwnAudio = true

    init(filter: SCContentFilter, region: DisplayRegion? = nil, displayID: CGDirectDisplayID? = nil) throws {
        let scale = CGFloat(filter.pointPixelScale)
        if let region {
            guard let displayID, region.matches(id: displayID, size: filter.contentRect.size, scale: scale)
            else { throw CaptureIssue.targetLost }
            pixels = region.pixels
        } else {
            pixels = try PixelSize(points: filter.contentRect.size, scale: scale)
        }
        self.filter = filter
        self.sourceRect = region?.sourceRect
        self.displayID = displayID
        if #available(macOS 15.2, *), displayID == nil {
            self.windowID = filter.includedWindows.first?.windowID
        } else {
            self.windowID = nil
        }
    }

    /// A target with known geometry, for tests that replace the recorder and the screenshot engine.
    init(filter: SCContentFilter, pixels: PixelSize, sourceRect: CGRect? = nil,
         displayID: CGDirectDisplayID? = nil, windowID: CGWindowID? = nil) {
        self.filter = filter
        self.sourceRect = sourceRect
        self.pixels = pixels
        self.displayID = displayID
        self.windowID = windowID
    }

    func configuration(video: RecordingOptions? = nil) throws -> SCStreamConfiguration {
        let output = try video.map { try pixels.fitted(to: $0.preset) } ?? pixels
        let config = SCStreamConfiguration()
        config.width = output.width
        config.height = output.height
        config.showsCursor = video?.cursor ?? false
        config.scalesToFit = true
        config.preservesAspectRatio = true
        config.ignoreShadowsSingleWindow = true
        config.captureResolution = .best
        if let sourceRect { config.sourceRect = sourceRect }
        if let video {
            config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(video.frameRate.rawValue))
            config.queueDepth = video.frameRate.queueDepth
            config.showMouseClicks = video.cursor && video.showClicks
            config.capturesAudio = video.systemAudio
            config.captureMicrophone = video.microphone
            config.excludesCurrentProcessAudio = excludesOwnAudio
            config.streamName = "SnapShadows"
        }
        return config
    }
}

extension FrameRate {
    /// Surfaces held by ScreenCaptureKit. More headroom at 60 fps lets the encoder fall
    /// briefly behind without the stream dropping frames; Apple allows up to 8.
    var queueDepth: Int { self == .sixty ? 8 : 5 }
}

@MainActor
protocol ScreenshotCapturing {
    func capture(_ target: ResolvedTarget) async throws -> CGImage
}

struct ScreenshotEngine: ScreenshotCapturing {
    func capture(_ target: ResolvedTarget) async throws -> CGImage {
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: target.filter, configuration: target.configuration()
        )
        guard image.width == target.pixels.width, image.height == target.pixels.height else {
            throw CaptureIssue.targetLost
        }
        return image
    }
}

@MainActor
protocol TargetSelecting: AnyObject {
    func select(_ request: CaptureRequest) async throws -> ResolvedTarget
    func cancel()
    func cleanUp()
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

extension CaptureIssue {
    /// ScreenCaptureKit describes some failures in system terms ("declined TCCs"). Use the app's
    /// own wording where it gives the person a next step. Everything else passes through.
    static func explaining(_ error: Error) -> Error {
        let system = error as NSError
        // SCRecordingOutput's writer failed (RPRecordingErrorFailedToProcessFirstSample): the save
        // drive was disconnected or filled up. Its own text blames "the first sample buffer".
        if system.domain == "com.apple.ReplayKit.RPRecordingErrorDomain", system.code == -5822 {
            return CaptureIssue.movieNotWritten
        }
        guard system.domain == SCStreamErrorDomain else { return error }
        switch system.code {
        case SCStreamError.Code.userDeclined.rawValue: return CaptureIssue.screenPermission
        case SCStreamError.Code.systemStoppedStream.rawValue: return CaptureIssue.systemStopped
        // SCStreamError.Code.insufficientStorage, macOS 27 and later. replayd sends it when the
        // startup disk is purging space, even if the save folder's volume has plenty.
        case -3822: return CaptureIssue.lowSystemStorage
        default: return error
        }
    }
}
