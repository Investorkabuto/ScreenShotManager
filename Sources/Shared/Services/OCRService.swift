import Foundation
import UIKit
@preconcurrency import Vision

/// Vision Framework を使った完全オンデバイス OCR（日本語・英語）＆ SNSアカウント・金額抽出ヘルパー
public enum OCRService {
    /// 画像内のテキストを端末内で抽出（無料・オフライン）
    public static func recognizeText(from image: UIImage) async -> String? {
        guard let cgImage = image.cgImage else { return nil }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { req, _ in
                    guard let observations = req.results as? [VNRecognizedTextObservation] else {
                        continuation.resume(returning: nil)
                        return
                    }
                    let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                    let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(returning: joined.isEmpty ? nil : joined)
                }
                request.recognitionLanguages = ["ja-JP", "en-US"]
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    /// OCRテキストやメモから Instagram / X などの `@アカウント名` を自動抽出
    public static func extractSocialHandles(from text: String) -> [String] {
        let pattern = #"@([A-Za-z0-9._]{2,30})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: range)
        var results: [String] = []
        for match in matches {
            if let r = Range(match.range(at: 1), in: text) {
                let handle = String(text[r])
                if !results.contains(handle) {
                    results.append(handle)
                }
            }
        }
        return results
    }

    /// レシート等のテキストから合計金額らしき円表記をゆるく抽出（任意補助用）
    public static func extractApproximateYenAmount(from text: String) -> Int? {
        let pattern = #"(?:合計|計|小計|税込)?\s*[¥￥]\s*([0-9,]+)|([0-9,]+)\s*円"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: range)
        var candidates: [Int] = []
        for match in matches {
            for idx in 1...2 {
                if let r = Range(match.range(at: idx), in: text) {
                    let digits = text[r].replacingOccurrences(of: ",", with: "")
                    if let val = Int(digits), val > 0, val < 10_000_000 {
                        candidates.append(val)
                    }
                }
            }
        }
        return candidates.max()
    }
}
