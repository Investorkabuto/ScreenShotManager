import SwiftUI

/// アクションボタン設定が「3択メニューを表示（2案）」のときに表示される選択シート
struct ActionButtonMenuSheet: View {
    @Environment(\.dismiss) private var dismiss

    let capturedScreenshot: UIImage?
    let onSelectScreenshotVoice: (UIImage) -> Void
    let onSelectQuickCamera: () -> Void
    let onSelectVoiceOnly: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("どの方法で記録しますか？")
                    .font(.headline)
                    .padding(.top, 8)

                if let capturedScreenshot {
                    menuButton(
                        systemImage: "camera.viewfinder",
                        title: "このスクショに音声メモをつける",
                        subtitle: "写真フォルダを汚さずタイムラインへ保存"
                    ) {
                        dismiss()
                        onSelectScreenshotVoice(capturedScreenshot)
                    }
                }

                menuButton(
                    systemImage: "camera.fill",
                    title: "カメラでメモ写真を撮る",
                    subtitle: "カフェ・看板・レシートをカメラロール非保存で撮影"
                ) {
                    dismiss()
                    onSelectQuickCamera()
                }

                menuButton(
                    systemImage: "mic.fill",
                    title: "声だけでメモを残す",
                    subtitle: "思いついたアイデアを録音＆文字起こしで記録"
                ) {
                    dismiss()
                    onSelectVoiceOnly()
                }

                Spacer()
            }
            .padding(20)
            .background(AppTheme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func menuButton(
        systemImage: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.accentSoft, in: RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
        }
    }
}
