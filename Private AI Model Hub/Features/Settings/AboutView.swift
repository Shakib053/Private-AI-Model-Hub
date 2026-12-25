import SwiftUI

struct AboutView: View {
    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 40))
                        .frame(width: 80, height: 80)
                        .foregroundStyle(.white)
                        .background(AppPalette.hero, in: RoundedRectangle(cornerRadius: 20))

                    Text("Private AI Model Hub")
                        .font(.title2.bold())

                    Text("An AI workspace for your iPhone and iPad.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .listRowBackground(Color.clear)
            }

            Section("About the app") {
                Text("Chat with AI, work with text and documents, and save useful results. On supported devices, Apple Foundation Models or downloaded MLX models keep your work on your device.")
                    .foregroundStyle(.secondary)
                Text("Create Image is the exception. It uses Apple’s Image Playground, which may use Apple’s servers.")
                    .foregroundStyle(.secondary)
            }

            Section("Details") {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0")
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}
