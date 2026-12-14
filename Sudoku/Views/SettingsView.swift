import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Gameplay") {
                    Toggle("Highlight Mistakes", isOn: $settings.highlightMistakes)
                    Toggle("Auto-Prune Draft Notes", isOn: $settings.autoPruneNotes)
                    Toggle("3-Mistake Limit", isOn: $settings.threeMistakeLimit)
                }

                Section("Feedback") {
                    Toggle("Haptics", isOn: $settings.hapticsEnabled)
                    Toggle("Sound Effects", isOn: $settings.soundEnabled)
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Tips")
                            .font(.subheadline.weight(.semibold))
                        Text("Long-press any number key to lock it for fast multi-cell entry. On iPad with a keyboard, use arrow keys, 1–9, D for Draft, H for Hint, and ⌘Z to Undo.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
