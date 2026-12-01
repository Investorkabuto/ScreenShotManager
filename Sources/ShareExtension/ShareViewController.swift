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
    @State private var selectedCategory: String = CategoryPreset.defaultCategory.name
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

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CategoryPreset.defaults) { cat in
                            let selected = selectedCategory == cat.name
                            Button {
                                selectedCategory = cat.name
                            } label: {
                                Text("\(cat.icon) \(cat.name)")
                                    .font(.caption.weight(selected ? .bold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(selected ? Color.accentColor : Color(.secondarySystemBackground), in: Capsule())
                                    .foregroundStyle(selected ? .white : .primary)
                            }
                        }
                    }
                }

                TextField("ひとことメモ（音声入力キーボードも使えます）", text: $memoText, axis: .vertical)
                    .lineLimit(3...5)
                    .padding(10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                Spacer()

                Button {
                    saveAndFinish()
                } label: {
                    Text(isSaving ? "保存中…" : "タイムラインに保存")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 16))
                        .foregroundStyle(.white)
                }
                .disabled(sharedImage == nil || isSaving)
            }
            .padding()
            .navigationTitle("ScreenShotManager")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル", action: onCancel)
                }
            }
        }
    }

    private func saveAndFinish() {
        guard let sharedImage else { return }
        isSaving = true
        do {
            let saved = try AppGroupStorage.shared.saveIsolatedImage(sharedImage)
            let container = try AppGroupStorage.makeSharedModelContainer()
            let context = ModelContext(container)
            let item = LogItem(
                capturedAt: Date(),
                sourceType: .shareExtension,
                imageFileName: saved.imageFileName,
                thumbnailFileName: saved.thumbnailFileName,
                compressedByteSize: saved.compressedByteSize,
                originalByteSize: saved.originalByteSize,
                voiceMemoText: memoText.trimmingCharacters(in: .whitespacesAndNewlines),
                categoryName: selectedCategory,
                actionStatus: actionStatus
            )
            context.insert(item)
            try context.save()
            onFinish()
        } catch {
            isSaving = false
        }
    }
}
