import Foundation
import UIKit
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple Intelligence（Foundation Models）を使ったカテゴリーの自動分類・新カテゴリーの提案
///
/// - Apple Intelligence に対応した端末（iOS 26 以降・機能オン）でだけ動く。使えない端末では `isAvailable` が false になり、
///   画面側は手動でカテゴリーを選ぶ形にする。
/// - 端末の中だけで処理し、通信は行わない。
/// - 画像は Vision の OCR で文字にしてからモデルに渡す（iOS 27 の画像入力への対応は今後の拡張）。
enum CategoryClassifier {
    /// 分類の候補として渡すカテゴリー
    struct Candidate: Sendable {
        let id: UUID
        let name: String
    }

    /// 分類したい記録の内容
    struct Input: Sendable {
        var memo: String
        var ocrText: String
        var placeName: String

        var promptText: String {
            var lines: [String] = []
            if !memo.isEmpty { lines.append("メモ: \(memo)") }
            if !placeName.isEmpty { lines.append("場所: \(placeName)") }
            if !ocrText.isEmpty { lines.append("画像内の文字: \(String(ocrText.prefix(600)))") }
            return lines.joined(separator: "\n")
        }
    }

    /// 新しいカテゴリーの提案
    struct NewCategorySuggestion: Sendable, Equatable {
        let name: String
        let iconName: String
        let itemIDs: [UUID]
    }

    /// この端末で Apple Intelligence を使えるか
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                return true
            }
        }
        #endif
        return false
    }

    // MARK: - OCR

    /// 画像内の文字を読み取る（日本語・英語）
    static func recognizeText(in image: UIImage) async -> String {
        guard let cgImage = image.cgImage else { return "" }
        return await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ja-JP", "en-US"]
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                return ""
            }
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.joined(separator: "\n")
        }.value
    }

    // MARK: - 既存カテゴリーへの分類

    /// 記録に合うカテゴリーを候補から1つ選ぶ。当てはまらない・使えない場合は nil（未分類）。
    static func classify(_ input: Input, among candidates: [Candidate]) async -> UUID? {
        let text = input.promptText
        guard !text.isEmpty, !candidates.isEmpty else { return nil }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let list = candidates.map { "- \($0.name)" }.joined(separator: "\n")
            let prompt = """
            次のスクリーンショットの記録を、候補のカテゴリーのどれか1つに分類してください。
            どれにも当てはまらない場合は「なし」と答えてください。

            候補:
            \(list)

            記録:
            \(text)
            """
            do {
                let session = LanguageModelSession(
                    instructions: "あなたはスクリーンショットの整理を手伝います。カテゴリー名は候補の表記どおりに答えます。"
                )
                let response = try await session.respond(to: prompt, generating: GeneratedCategoryChoice.self)
                let answer = response.content.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
                return candidates.first { $0.name == answer }?.id
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }

    // MARK: - 新しいカテゴリーの提案

    /// 未分類の記録から、新しく作るとよいカテゴリーを1つ提案する。
    /// 2件以上がまとまらない場合や、既存と同じ名前になった場合は nil。
    static func suggestNewCategory(
        from items: [(id: UUID, input: Input)],
        existingNames: [String]
    ) async -> NewCategorySuggestion? {
        let usable = Array(items.filter { !$0.input.promptText.isEmpty }.prefix(20))
        guard usable.count >= 2 else { return nil }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let numbered = usable.enumerated().map { index, entry in
                "[\(index + 1)]\n\(String(entry.input.promptText.prefix(300)))"
            }.joined(separator: "\n\n")
            let prompt = """
            次の記録は、まだどのカテゴリーにも入っていません。
            2件以上がまとまる新しいカテゴリーを1つ考えてください。
            すでにあるカテゴリー（\(existingNames.joined(separator: "、"))）と同じ名前は使わないでください。

            \(numbered)
            """
            do {
                let session = LanguageModelSession(
                    instructions: "あなたはスクリーンショットの整理を手伝います。カテゴリー名は短く、日本語で答えます。"
                )
                let response = try await session.respond(to: prompt, generating: GeneratedCategoryIdea.self)
                let idea = response.content
                let name = idea.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let ids = Set(idea.itemNumbers).compactMap { number -> UUID? in
                    let index = number - 1
                    return usable.indices.contains(index) ? usable[index].id : nil
                }
                guard !name.isEmpty, name.count <= 12, !existingNames.contains(name), ids.count >= 2 else {
                    return nil
                }
                return NewCategorySuggestion(
                    name: name,
                    iconName: CategoryIcon.validated(idea.iconName),
                    itemIDs: ids
                )
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
private struct GeneratedCategoryChoice {
    @Guide(description: "候補にあるカテゴリー名を表記どおりに1つ。当てはまらなければ「なし」")
    var categoryName: String
}

@available(iOS 26.0, *)
@Generable
private struct GeneratedCategoryIdea {
    @Guide(description: "新しいカテゴリーの名前。日本語で8文字以内")
    var name: String

    @Guide(description: "アイコン名。次のいずれか1つ: laptopcomputer, lightbulb, cup.and.saucer, bag, book, doc.text, airplane, heart, house, chevron.left.forwardslash.chevron.right, music.note, fork.knife, tag, calendar, pills, cart, star, person.2, gamecontroller, figure.run")
    var iconName: String

    @Guide(description: "このカテゴリーに当てはまる記録の番号（[1] なら 1）")
    var itemNumbers: [Int]
}
#endif
