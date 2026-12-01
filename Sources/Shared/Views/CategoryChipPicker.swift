import SwiftUI

/// 記録を保存するときのカテゴリー選択（横スクロールのチップ）
/// 本体アプリ（撮影直後のシート）と Share Extension の両方で使う。
struct CategoryChipPicker: View {
    let categories: [LogCategory]
    @Binding var selection: UUID?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories) { category in
                    chip(id: category.id, name: category.name, icon: category.iconName)
                }
                chip(id: nil, name: "未分類", icon: CategoryIcon.uncategorized)
            }
        }
    }

    private func chip(id: UUID?, name: String, icon: String) -> some View {
        let isSelected = selection == id
        return Button {
            selection = id
        } label: {
            Label(name, systemImage: icon)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .padding(.horizontal, 12)
                .frame(height: 32)
                .foregroundStyle(isSelected ? AppTheme.onAccent : Color.primary)
                .background(isSelected ? AppTheme.accent : AppTheme.card, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
