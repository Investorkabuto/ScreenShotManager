import AVFoundation
import Foundation
import Observation
import Speech

/// 撮影直後のオンデバイス音声文字起こしサービス（完全ローカル・API課金ゼロ）
/// Note: iOS 26+ SDK では SpeechAnalyzer / SpeechTranscriber へ拡張しやすい構成
@MainActor
@Observable
public final class VoiceTranscriber {
    public var transcript: String = ""
    public var isRecording: Bool = false
    public var errorMessage: String?

    /// true にすると、文字起こしと同時に録音を App Group の Audio フォルダへ保存する
    public var recordsAudio: Bool = false
    /// 保存した録音のファイル名（録音していなければ nil）
    public private(set) var recordedAudioFileName: String?
    /// 録音の長さ（秒）
    public private(set) var recordedDuration: TimeInterval = 0
    private var audioFile: AVAudioFile?

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    public init() {}

    /// マイク・音声認識の権限をリクエスト
    public func requestAuthorization() async -> Bool {
        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else {
            errorMessage = "音声認識の権限が許可されていません。設定アプリから許可してください。"
            return false
        }

        let audioGranted = await AVAudioApplication.requestRecordPermission()
        if !audioGranted {
            errorMessage = "マイクの使用が許可されていません。設定アプリから許可してください。"
        }
        return audioGranted
    }

    /// オンデバイス音声文字起こしを開始
    public func startRecording() async {
        guard !isRecording else { return }
        errorMessage = nil

        let authorized = await requestAuthorization()
        guard authorized else { return }

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            errorMessage = "現在、音声認識を利用できません。"
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            // 端末内（オンデバイス）処理を優先
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }
            recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)

            // 録り直したときは前の録音を消して、新しいファイルに書き込む
            if recordsAudio {
                discardRecordedAudio()
                let fileName = "\(UUID().uuidString).m4a"
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: recordingFormat.sampleRate,
                    AVNumberOfChannelsKey: recordingFormat.channelCount,
                    AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
                ]
                audioFile = try AVAudioFile(
                    forWriting: AppGroupStorage.shared.audioURL(named: fileName),
                    settings: settings,
                    commonFormat: recordingFormat.commonFormat,
                    interleaved: recordingFormat.isInterleaved
                )
                recordedAudioFileName = fileName
                recordedDuration = 0
            }
            let file = audioFile

            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
                request.append(buffer)
                try? file?.write(from: buffer)
            }

            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                    }
                    if error != nil || (result?.isFinal ?? false) {
                        self.stopRecording()
                    }
                }
            }
        } catch {
            errorMessage = "録音の開始に失敗しました: \(error.localizedDescription)"
            stopRecording()
        }
    }

    /// 録音・文字起こしを停止
    public func stopRecording() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        if let file = audioFile {
            let sampleRate = file.processingFormat.sampleRate
            recordedDuration = sampleRate > 0 ? Double(file.length) / sampleRate : 0
            audioFile = nil   // 解放するとファイルが閉じられる
        }
        isRecording = false
    }

    /// 保存しなかった録音を削除する（シートをキャンセルしたときなど）
    public func discardRecordedAudio() {
        audioFile = nil
        AppGroupStorage.shared.deleteAudio(named: recordedAudioFileName)
        recordedAudioFileName = nil
        recordedDuration = 0
    }

    /// 保存した記録に録音を引き渡したあと、削除対象から外す
    public func releaseRecordedAudio() {
        recordedAudioFileName = nil
        recordedDuration = 0
    }
}
