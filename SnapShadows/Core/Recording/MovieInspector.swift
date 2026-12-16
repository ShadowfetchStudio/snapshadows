@preconcurrency import AVFoundation

/// A successful stream stop alone says nothing about whether the movie is ready to read.
enum MovieInspector {
    static func inspect(_ url: URL, expected: PixelSize, expectsAudio: Bool) async throws -> MovieInfo {
        let asset = AVURLAsset(url: url)
        guard try await asset.load(.isPlayable) else { throw CaptureIssue.invalidMovie }
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0,
              let video = try await asset.loadTracks(withMediaType: .video).first else {
            throw CaptureIssue.invalidMovie
        }
        let size = try await video.load(.naturalSize)
        let pixels = try PixelSize(points: size, scale: 1)
        let descriptions = try await video.load(.formatDescriptions)
        guard pixels == expected, descriptions.contains(where: {
            CMFormatDescriptionGetMediaSubType($0) == kCMVideoCodecType_H264
        }) else { throw CaptureIssue.invalidMovie }
        let fps = try await video.load(.nominalFrameRate)
        let audioCount = try await asset.loadTracks(withMediaType: .audio).count
        if expectsAudio && audioCount == 0 { throw CaptureIssue.missingAudio }
        if !expectsAudio && audioCount > 0 { throw CaptureIssue.unexpectedAudio }

        // Decode a real frame. Metadata alone can survive a truncated video payload.
        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 320, height: 320)
        let frame = try await generator.image(at: .zero).image
        guard frame.width > 0, frame.height > 0 else { throw CaptureIssue.invalidMovie }
        return MovieInfo(pixels: pixels, duration: duration, audioTracks: audioCount, nominalFPS: fps)
    }

    /// Validates an interrupted `.partial.mov` when the original target size is no longer known.
    /// Requires a playable H.264 video track, positive duration, and a decodable first frame.
    static func inspectPlayable(_ url: URL) async throws -> MovieInfo {
        let asset = AVURLAsset(url: url)
        guard try await asset.load(.isPlayable) else { throw CaptureIssue.invalidMovie }
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0,
              let video = try await asset.loadTracks(withMediaType: .video).first else {
            throw CaptureIssue.invalidMovie
        }
        let size = try await video.load(.naturalSize)
        let pixels = try PixelSize(points: size, scale: 1)
        let descriptions = try await video.load(.formatDescriptions)
        guard descriptions.contains(where: {
            CMFormatDescriptionGetMediaSubType($0) == kCMVideoCodecType_H264
        }) else { throw CaptureIssue.invalidMovie }
        let fps = try await video.load(.nominalFrameRate)
        let audioCount = try await asset.loadTracks(withMediaType: .audio).count

        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 320, height: 320)
        let frame = try await generator.image(at: .zero).image
        guard frame.width > 0, frame.height > 0 else { throw CaptureIssue.invalidMovie }
        return MovieInfo(pixels: pixels, duration: duration, audioTracks: audioCount, nominalFPS: fps)
    }
}
