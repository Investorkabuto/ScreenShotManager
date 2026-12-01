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
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
                request.append(buffer)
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
        isRecording = false
    }
}
