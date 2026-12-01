import SwiftData
import SwiftUI

/// 声だけでメモを残すシート（画像なしの記録）
///
/// 録音しながら端末内で文字起こしし、録音ファイルと文字起こしを一緒に保存する。
struct VoiceMemoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\LogCategory.sortOrder), SortDescriptor(\LogCategory.createdAt)])
    private var categories: [LogCategory]

    /// 保存したとき（記録の日時）
    var onSaved: (Date) -> Void = { _ in }

    @State private var transcriber = VoiceTranscriber()
    @State private var selectedCategoryID: UUID?
    @State private var didSetDefaultCategory = false
    @State private var actionStatus: ActionStatus = .todo
    @State private var didSave = false
    @State private var saveError: String?
    @State private var startedAt = Date()

    private var canSave: Bool {
        !transcriber.isRecording
            && (transcriber.recordedAudioFileName != nil
                || !transcriber.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    recorder

                    VStack(alignment: .leading, spacing: 8) {
                        Text("文字起こし（編集できます）")
                            .font(.subheadline.bold())
                        TextEditor(text: $transcriber.transcript)
                            .frame(minHeight: 120)
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(AppTheme.fill, in: RoundedRectangle(cornerRadius: 12))
                    }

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

                    if let error = transcriber.errorMessage ?? saveError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .padding()
            }
            .background(AppTheme.background)
            .navigationTitle("声でメモ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") {
                        transcriber.stopRecording()
                        transcriber.discardRecordedAudio()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .onAppear {
                transcriber.recordsAudio = true
                if !didSetDefaultCategory {
                    selectedCategoryID = categories.first?.id
                    didSetDefaultCategory = true
                }
            }
            .onDisappear {
                transcriber.stopRecording()
                if !didSave { transcriber.discardRecordedAudio() }
            }
        }
        .tint(AppTheme.accent)
    }

    private var recorder: some View {
        VStack(spacing: 14) {
            Button {
                Task {
                    if transcriber.isRecording {
                        transcriber.stopRecording()
                    } else {
                        startedAt = Date()
                        await transcriber.startRecording()
                    }
                }
            } label: {
                Image(systemName: transcriber.isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(transcriber.isRecording ? .white : AppTheme.onAccent)
                    .frame(width: 88, height: 88)
                    .background(transcriber.isRecording ? Color.red : AppTheme.accent, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(transcriber.isRecording ? "録音を止める" : "録音を始める")

            if transcriber.isRecording {
                // アプリ内の TimelineView（タイムライン画面）と区別するため SwiftUI を明記
                SwiftUI.TimelineView(.periodic(from: startedAt, by: 0.5)) { context in
                    Text("録音中 \(formatAudioTime(context.date.timeIntervalSince(startedAt)))")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.red)
                }
            } else if let audio = transcriber.recordedAudioFileName {
                AudioPlayerControl(fileName: audio, savedDuration: transcriber.recordedDuration, style: .mini)
                Text("もう一度押すと録り直します")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("ボタンを押して話してください。録音と文字起こしを一緒に保存します。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }

    private func save() {
        transcriber.stopRecording()
        AudioPlaybackController.shared.stopIfPlaying(transcriber.recordedAudioFileName)
        let item = LogItem(
            capturedAt: startedAt,
            sourceType: .voice,
            imageFileName: "",
            thumbnailFileName: "",
            voiceMemoText: transcriber.transcript.trimmingCharacters(in: .whitespacesAndNewlines),
            category: categories.first(where: { $0.id == selectedCategoryID }),
            actionStatus: actionStatus,
            audioFileName: transcriber.recordedAudioFileName,
            audioDuration: transcriber.recordedAudioFileName == nil ? nil : transcriber.recordedDuration
        )
        modelContext.insert(item)
        do {
            try modelContext.save()
            transcriber.releaseRecordedAudio()
            didSave = true
            onSaved(item.capturedAt)
            dismiss()
        } catch {
            saveError = "保存に失敗しました: \(error.localizedDescription)"
        }
    }
}
