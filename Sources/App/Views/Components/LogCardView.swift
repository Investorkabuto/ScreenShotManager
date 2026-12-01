import SwiftData
import SwiftUI

/// タイムライン・カレンダー共通の記録カード
///
/// 左にサムネイル、右にカテゴリー・メモ・場所、下に「やること／完了」と操作ボタン。
/// タップで詳細画面（画像拡大・MapKit地図・@アカウントリンク・OCR確認）を開く。
struct LogCardView: View {
    @Bindable var item: LogItem
    @State private var showDetail = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            LogThumbnail(fileName: item.thumbnailFileName, width: 64, height: 88)
                .onTapGesture { showDetail = true }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    CategoryInlineLabel(category: item.category)
                    if let ocr = item.ocrText, !ocr.isEmpty {
                        Image(systemName: "doc.text.viewfinder")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.accent)
                    }
                }

                if let audio = item.audioFileName, !audio.isEmpty {
                    AudioPlayerControl(fileName: audio, savedDuration: item.audioDuration, style: .mini)
                        .padding(.bottom, 2)
                }

                Group {
                    if item.voiceMemoText.isEmpty {
                        Text("メモなし")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(item.voiceMemoText)
                            .font(.subheadline)
                            .foregroundStyle(item.actionStatus == .done ? .secondary : .primary)
                            .lineLimit(3)
                    }

                    if let place = item.placeName, !place.isEmpty {
                        Label(place, systemImage: "mappin.and.ellipse")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { showDetail = true }

                HStack {
                    StatusToggleButton(item: item)
                    Spacer(minLength: 8)
                    Button {
                        showDetail = true
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    LogItemActionButtons(item: item)
                }
                .padding(.top, 4)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
        .sheet(isPresented: $showDetail) {
            LogDetailView(item: item)
        }
    }
}
