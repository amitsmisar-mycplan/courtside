import AVFoundation
import XCTest
@testable import Courtside

/// Auto-follow on hand-held, wide-court footage (decision 0043). Skipped unless
/// `COURTSIDE_WIDECOURT_EVAL` names a JSON file: `{"out": folder, "moments": [{"name", "path"}], "dumpMaps": bool}`.
/// For each moment it scans the file once and writes `<name>.json` to `out`. That file holds:
/// - the samples and the 9:16 window, at each whole second, for each analyzer variant at Medium and Wide;
/// - with `dumpMaps`, each frame's motion map (for the diagnosis).
/// The sources are only read. Nothing is written into the app or the repo; the folder is the caller's to
/// look at and delete.
final class WideCourtEvaluationTests: XCTestCase {
    private struct Config: Decodable {
        struct Moment: Decodable {
            var name: String
            var path: String
        }

        var out: String
        var moments: [Moment]
        var dumpMaps: Bool?
    }

    private struct Window: Encodable {
        var variant: String
        var zoom: String
        var keys: [[Double]]
        /// Per whole second: [time, left edge, right edge], 0...1 of the width.
        var seconds: [[Double]]
    }

    private struct Result: Encodable {
        var name: String
        var videoSize: [Double]
        var duration: Double
        var samples: [String: [MotionSample]]
        var windows: [Window]
        var grid: [Int]?
        /// Per frame: the moving pixels after lining up a pan, row by row, as hex (4 pixels a digit).
        var maps: [String]?
        var mapTimes: [Double]?
    }

    func testWideCourtFollow() async throws {
        guard let path = ProcessInfo.processInfo.environment["COURTSIDE_WIDECOURT_EVAL"] else {
            throw XCTSkip("Set TEST_RUNNER_COURTSIDE_WIDECOURT_EVAL to evaluate auto-follow on wide-court footage.")
        }
        let config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        let out = URL(fileURLWithPath: config.out, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        for moment in config.moments {
            let source = URL(fileURLWithPath: moment.path)
            let size = try await SlowMoComposer.displaySize(of: source)
            let duration = try await AVURLAsset(url: source).load(.duration).seconds
            let frames = try await MotionAnalyzer.frames(url: source)
            var samples: [String: [MotionSample]] = [:]
            var windows: [Window] = []
            for (variant, options) in Self.variants {
                let found = MotionAnalyzer.samples(frames: frames, options: options)
                samples[variant] = found
                for preset in [FramingPreset.medium, .wide] {
                    let zoom = preset.zoom(videoSize: size)
                    let keys = AutoAim.keys(from: found, zoom: zoom, videoSize: size)
                    let motion = AimPath(keys: keys).motion(zoom: zoom, videoSize: size)
                    var seconds: [[Double]] = []
                    var second = 0.0
                    while second < duration {
                        let window = motion.framing(at: second).window(videoSize: size)
                        seconds.append([second, Double(window.minX), Double(window.maxX)])
                        second += 1
                    }
                    windows.append(Window(variant: variant, zoom: preset.rawValue,
                                          keys: keys.map { [$0.time, Double($0.center.x)] }, seconds: seconds))
                }
            }
            var result = Result(name: moment.name, videoSize: [Double(size.width), Double(size.height)], duration: duration,
                                samples: samples, windows: windows)
            if config.dumpMaps == true, let first = frames.first?.frame {
                result.grid = [first.width, first.height]
                result.mapTimes = frames.dropFirst().map(\.time)
                result.maps = (1..<frames.count).map { index in
                    Self.hex(MotionAnalyzer.changes(from: frames[index - 1].frame, to: frames[index].frame))
                }
            }
            let data = try JSONEncoder().encode(result)
            try data.write(to: out.appending(path: "\(moment.name).json"))
        }
    }

    /// The analyzer variants compared (decision 0043): A is today's; C caps each separate mover at
    /// 0.3 % of the counted area (about 32 grid pixels, a far player's size), frozen before counting.
    static let variants: [(String, MotionAnalyzer.Options)] = [
        ("A", .standard),
        ("C", MotionAnalyzer.Options(moverCap: 0.003)),
    ]

    private static func hex(_ map: [Bool]) -> String {
        var text = ""
        text.reserveCapacity(map.count / 4 + 1)
        var index = 0
        while index < map.count {
            var nibble = 0
            for bit in 0..<4 where index + bit < map.count && map[index + bit] { nibble |= 1 << bit }
            text.append(String(nibble, radix: 16))
            index += 4
        }
        return text
    }
}
