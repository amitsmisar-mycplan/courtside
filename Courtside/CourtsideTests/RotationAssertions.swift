import AVFoundation
import XCTest

/// A rotated source must come out the same way up. The iPhone's encoder keeps the rotation as the track's transform;
/// the Mac's HEVC encoder writes it into the pixels (identity transform, width and height swapped, decision 0040).
/// Either displays upright; anything else would be sideways or upside down.
func assertDisplaysLikeSource(_ output: URL, source: URL, _ message: String = "",
                              file: StaticString = #filePath, line: UInt = #line) async throws {
    let (sourceSize, rotation) = try await videoGeometry(of: source)
    let (size, transform) = try await videoGeometry(of: output)
    let rotatedSize = sourceSize.applying(rotation)
    let keptAsTransform = matches(transform, rotation) && size == sourceSize
    let writtenIntoPixels = matches(transform, .identity)
        && size == CGSize(width: abs(rotatedSize.width), height: abs(rotatedSize.height))
    XCTAssertTrue(keptAsTransform || writtenIntoPixels,
                  "\(message) source \(sourceSize) \(rotation), output \(size) \(transform)", file: file, line: line)
}

private func videoGeometry(of url: URL) async throws -> (CGSize, CGAffineTransform) {
    let tracks = try await AVURLAsset(url: url).loadTracks(withMediaType: .video)
    let track = try XCTUnwrap(tracks.first)
    return (try await track.load(.naturalSize), try await track.load(.preferredTransform))
}

private func matches(_ a: CGAffineTransform, _ b: CGAffineTransform) -> Bool {
    [a.a - b.a, a.b - b.b, a.c - b.c, a.d - b.d].allSatisfy { abs($0) < 0.001 }
}
