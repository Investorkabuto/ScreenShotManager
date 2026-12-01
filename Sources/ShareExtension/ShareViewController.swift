import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// OS標準スクショの共有シートから、アプリを切り替えずに隔離保存＋音声メモ入力を行う Share Extension
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        loadSharedImage { [weak self] image in
            guard let self else { return }
            Task { @MainActor in
                self.presentSwiftUIHost(with: image)
            }
        }
    }

    @MainActor
    private func presentSwiftUIHost(with image: UIImage?) {
        let rootView = ShareExtensionView(
            sharedImage: image,
            onFinish: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil)
            },
            onCancel: { [weak self] in
                self?.extensionContext?.cancelRequest(
                    withError: NSError(domain: "ShareExtension", code: 0)
                )
            }
        )
        let hosting = UIHostingController(rootView: rootView)
        addChild(hosting)
        hosting.view.frame = view.bounds
        hosting.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hosting.view)
        hosting.didMove(toParent: self)
    }

    private func loadSharedImage(completion: @escaping (UIImage?) -> Void) {
        guard let item = extensionContext?.inputItems.first as? NSExtensionItem,
              let providers = item.attachments else {
            completion(nil)
            return
        }

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil) { data, _ in
                if let url = data as? URL, let imgData = try? Data(contentsOf: url) {
                    completion(UIImage(data: imgData))
                } else if let image = data as? UIImage {
                    completion(image)
                } else if let imgData = data as? Data {
                    completion(UIImage(data: imgData))
                } else {
                    completion(nil)
                }
            }
            return
        }
        completion(nil)
    }
}

private struct ShareExtensionView: View {
    let sharedImage: UIImage?
    let onFinish: () -> Void
    let onCancel: () -> Void

    @State private var memoText: String = ""
    @State private var categories: [LogCategory] = []
    @State private var selectedCategoryID: UUID?
    @State private var context: ModelContext?
    @State private var errorMessage: String?
    @State private var actionStatus: ActionStatus = .todo
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if let sharedImage {
                    HStack(spacing: 12) {
                        Image(uiImage: sharedImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 14))

                        VStack(alignment: .leading, spacing: 4) {
                            Text("写真フォルダに保存せず隔離記録")
                                .font(.caption.bold())
                            Text("共有後、左下のプレビューで「削除」を選ぶとカメラロールに残りません。")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                CategoryChipPicker(categories: categories, selection: $selectedCategoryID)

                TextField("ひとことメモ（音声入力キーボードも使えます）", text: $memoText, axis: .vertical)
                    .lineLimit(3...5)
                    .padding(10)
                    .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 12))

                Spacer()

                Button {
                    saveAndFinish()
                } label: {
                    Text(isSaving ? "保存中…" : "タイムラインに保存")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(AppTheme.onAccent)
                }
                .disabled(sharedImage == nil || isSaving)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding()
            .navigationTitle("ScreenShotManager")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル", action: onCancel)
                }
            }
            .onAppear(perform: loadCategories)
        }
        .tint(AppTheme.accent)
    }

    private func loadCategories() {
        guard context == nil else { return }
        do {
            let container = try AppGroupStorage.makeSharedModelContainer()
            let newContext = ModelContext(container)
            CategoryStore.prepare(in: newContext)
            categories = CategoryStore.fetchAll(in: newContext)
            selectedCategoryID = categories.first?.id
            context = newContext
        } catch {
            errorMessage = "保存先を開けませんでした。"
        }
    }

    private func saveAndFinish() {
        guard let sharedImage else { return }
        isSaving = true
        do {
            guard let context else {
                isSaving = false
                errorMessage = "保存先を開けませんでした。"
                return
            }
            let saved = try AppGroupStorage.shared.saveIsolatedImage(sharedImage)
            let item = LogItem(
                capturedAt: Date(),
                sourceType: .shareExtension,
                imageFileName: saved.imageFileName,
                thumbnailFileName: saved.thumbnailFileName,
                compressedByteSize: saved.compressedByteSize,
                originalByteSize: saved.originalByteSize,
                voiceMemoText: memoText.trimmingCharacters(in: .whitespacesAndNewlines),
                category: categories.first(where: { $0.id == selectedCategoryID }),
                actionStatus: actionStatus
            )
            context.insert(item)
            try context.save()
            onFinish()
        } catch {
            isSaving = false
            errorMessage = "保存に失敗しました。"
        }
    }
}
