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

            Section("Licenses") {
                NavigationLink("AI models") { ModelLicensesView() }
                NavigationLink("Open-source software") { AcknowledgementsView() }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

private struct ModelLicensesView: View {
    var body: some View {
        List(LocalModel.catalog) { model in
            VStack(alignment: .leading, spacing: 6) {
                Text(model.name).font(.headline)
                ModelLicenseView(model: model)
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("AI models")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct AcknowledgementsView: View {
    @State private var sections: [String] = []

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                ForEach(sections, id: \.self) { section in
                    Text(verbatim: section)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .padding(20)
            .frame(maxWidth: 650, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(AppBackground())
        .navigationTitle("Open-source software")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard let url = Bundle.main.url(forResource: "Acknowledgements", withExtension: "txt"),
                  let text = try? String(contentsOf: url, encoding: .utf8) else { return }
            sections = text.components(separatedBy: "\n========\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
    }
}
