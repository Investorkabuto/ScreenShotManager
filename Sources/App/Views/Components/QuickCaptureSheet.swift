import SwiftData
import SwiftUI

/// 撮影直後に表示するクイック音声メモ＋カテゴリー＋「やること / できた！」選択シート
struct QuickCaptureSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let capturedImage: UIImage
    let sourceType: LogSourceType
    let capturedAt: Date

    @State private var transcriber = VoiceTranscriber()
    @Query(sort: [SortDescriptor(\LogCategory.sortOrder), SortDescriptor(\LogCategory.createdAt)])
    private var categories: [LogCategory]
    @State private var selectedCategoryID: UUID?
    @State private var didSetDefaultCategory = false
    @State private var actionStatus: ActionStatus = .todo
    @State private var isSaving = false
    @State private var saveError: String?

    init(
        capturedImage: UIImage,
        sourceType: LogSourceType = .camera,
        capturedAt: Date = Date()
    ) {
        self.capturedImage = capturedImage
        self.sourceType = sourceType
        self.capturedAt = capturedAt
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                // プレビューカード
                HStack(spacing: 12) {
                    Image(uiImage: capturedImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 68, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 16))

                    VStack(alignment: .leading, spacing: 6) {
                        Label("写真フォルダには保存されません", systemImage: "lock.shield.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.tint)
                        Text("HEIC 高効率圧縮で自動保存します")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))

                // カテゴリー ＆ やること切替
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("カテゴリー")
                            .font(.subheadline.bold())
                        Spacer()
                        Picker("状態", selection: $actionStatus) {
                            Text("やること").tag(ActionStatus.todo)
                            Text("完了").tag(ActionStatus.done)
                        }
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }

                    CategoryChipPicker(categories: categories, selection: $selectedCategoryID)
                }

                // オンデバイス音声メモ入力
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("音声メモ（端末内文字起こし）", systemImage: "mic.fill")
                            .font(.subheadline.bold())
                        Spacer()
                        if transcriber.isRecording {
                            Text("聞き取り中…")
                                .font(.caption.bold())
                                .foregroundStyle(.red)
                        }
                    }

                    TextEditor(text: $transcriber.transcript)
                        .frame(minHeight: 88)
                        .padding(8)
                        .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 12))

                    Button {
                        Task {
                            if transcriber.isRecording {
                                transcriber.stopRecording()
                            } else {
                                await transcriber.startRecording()
                            }
                        }
                    } label: {
                        HStack {
                            Image(systemName: transcriber.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                            Text(transcriber.isRecording ? "音声入力を止める" : "声でひとことメモを残す")
                        }
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            transcriber.isRecording ? Color.red.opacity(0.15) : Color(.secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 16)
                        )
                        .foregroundStyle(transcriber.isRecording ? .red : .primary)
                    }

                    if let error = transcriber.errorMessage ?? saveError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Spacer()

                Button {
                    saveItem()
                } label: {
                    Text(isSaving ? "保存中…" : "タイムラインに保存する")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(AppTheme.onAccent)
                }
                .disabled(isSaving)
            }
            .padding()
            .navigationTitle("クイック記録")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") {
                        transcriber.stopRecording()
                        dismiss()
                    }
                }
            }
            .onDisappear {
                transcriber.stopRecording()
            }
            .onAppear {
                if !didSetDefaultCategory {
                    selectedCategoryID = categories.first?.id
                    didSetDefaultCategory = true
                }
            }
        }
    }

    private func saveItem() {
        isSaving = true
        transcriber.stopRecording()
        do {
            let saved = try AppGroupStorage.shared.saveIsolatedImage(capturedImage)
            let item = LogItem(
                capturedAt: capturedAt,
                sourceType: sourceType,
                imageFileName: saved.imageFileName,
                thumbnailFileName: saved.thumbnailFileName,
                compressedByteSize: saved.compressedByteSize,
                originalByteSize: saved.originalByteSize,
                voiceMemoText: transcriber.transcript.trimmingCharacters(in: .whitespacesAndNewlines),
                category: categories.first(where: { $0.id == selectedCategoryID }),
                actionStatus: actionStatus
            )
            modelContext.insert(item)
            try modelContext.save()
            dismiss()
        } catch {
            saveError = "保存に失敗しました: \(error.localizedDescription)"
            isSaving = false
        }
    }
}
