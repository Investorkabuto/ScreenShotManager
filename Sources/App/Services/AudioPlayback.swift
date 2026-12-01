import AVFoundation
import Foundation
import Observation

/// 記録の録音を再生する（アプリ全体で1つだけ鳴らす）
@MainActor
@Observable
final class AudioPlaybackController {
    static let shared = AudioPlaybackController()

    private(set) var currentFileName: String?
    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    /// 再生速度（1.0 / 1.5 / 2.0）
    private(set) var rate: Float = 1.0
    private(set) var errorMessage: String?

    private var player: AVAudioPlayer?
    private var timer: Timer?

    private init() {}

    func isCurrent(_ fileName: String?) -> Bool {
        guard let fileName else { return false }
        return currentFileName == fileName
    }

    /// 再生／一時停止を切り替える。別の録音を再生中なら止めてから再生する。
    func toggle(fileName: String) {
        if currentFileName == fileName, let player {
            if player.isPlaying {
                player.pause()
                isPlaying = false
                stopTimer()
            } else {
                player.play()
                isPlaying = true
                startTimer()
            }
            return
        }
        start(fileName: fileName)
    }

    func cycleRate() {
        switch rate {
        case 1.0: rate = 1.5
        case 1.5: rate = 2.0
        default: rate = 1.0
        }
        player?.rate = rate
    }

    func stop() {
        player?.stop()
        player = nil
        currentFileName = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        stopTimer()
    }

    /// 削除する録音を再生中なら止める
    func stopIfPlaying(_ fileName: String?) {
        if isCurrent(fileName) { stop() }
    }

    private func start(fileName: String) {
        stop()
        errorMessage = nil
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
            let newPlayer = try AVAudioPlayer(contentsOf: AppGroupStorage.shared.audioURL(named: fileName))
            newPlayer.enableRate = true
            newPlayer.rate = rate
            newPlayer.prepareToPlay()
            newPlayer.play()
            player = newPlayer
            currentFileName = fileName
            duration = newPlayer.duration
            isPlaying = true
            startTimer()
        } catch {
            errorMessage = "録音を再生できませんでした"
            stop()
        }
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let player else { return }
        currentTime = player.currentTime
        if !player.isPlaying {
            // 最後まで再生した
            isPlaying = false
            currentTime = 0
            stopTimer()
        }
    }
}

/// 録音の波形（音量の大きさ）を読み込む。結果はメモリにキャッシュする。
enum AudioWaveform {
    private final class Cache: @unchecked Sendable {
        let storage = NSCache<NSString, NSArray>()
    }

    private static let cache = Cache()

    /// 0〜1 に正規化した音量を count 個返す。読めなければ空配列。
    static func samples(for fileName: String, count: Int = 48) async -> [Float] {
        let key = "\(fileName)#\(count)" as NSString
        if let cached = cache.storage.object(forKey: key) as? [Float] { return cached }
        let url = AppGroupStorage.shared.audioURL(named: fileName)
        let result = await Task.detached(priority: .utility) { () -> [Float] in
            guard let file = try? AVAudioFile(forReading: url),
                  file.length > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil,
                  let channel = buffer.floatChannelData?[0] else { return [] }
            let frames = Int(buffer.frameLength)
            let binSize = max(1, frames / count)
            var levels: [Float] = []
            levels.reserveCapacity(count)
            for bin in 0..<count {
                let start = bin * binSize
                guard start < frames else { levels.append(0); continue }
                let end = min(frames, start + binSize)
                var sum: Float = 0
                for i in start..<end { sum += channel[i] * channel[i] }
                levels.append(sqrt(sum / Float(end - start)))
            }
            let peak = levels.max() ?? 0
            return peak > 0 ? levels.map { $0 / peak } : levels
        }.value
        if !result.isEmpty {
            cache.storage.setObject(result as NSArray, forKey: key)
        }
        return result
    }
}

/// 0:42 の形式
func formatAudioTime(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds.rounded(.down)))
    return String(format: "%d:%02d", total / 60, total % 60)
}
