import FoundationModels
import ImagePlayground
import OSLog
import QuickLook
import SwiftUI

/// Images the user kept from Image Playground, stored in the app's own folder.
enum CreatedImageStore {
    private static var folder: URL {
        URL.applicationSupportDirectory.appending(path: "CreatedImages", directoryHint: .isDirectory)
    }

    static func all() -> [URL] {
        let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        // Names contain the creation time, so name order is time order.
        return (files ?? []).sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Image Playground returns a temporary file, so it is copied right away.
    static func add(_ temporaryFile: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let type = temporaryFile.pathExtension.isEmpty ? "png" : temporaryFile.pathExtension
        try FileManager.default.copyItem(at: temporaryFile, to: folder.appending(path: "Image \(formatter.string(from: .now)).\(type)"))
    }

    static func delete(_ file: URL) throws {
        try FileManager.default.removeItem(at: file)
    }
}

/// Creates pictures with Apple's Image Playground. The app has no image model of its own.
@available(iOS 18.1, *)
struct CreateImageView: View {
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @State private var description = ""
    @State private var showsPlayground = false
    @State private var errorMessage: String?
    @State private var images: [URL] = []
    @State private var previewedImage: URL?
    @State private var imageToDelete: URL?

    /// False on devices that can never create images, so Home does not show a dead end.
    static var isOffered: Bool {
        if #available(iOS 26, *) {
            return SystemLanguageModel.default.availability != .unavailable(.deviceNotEligible)
        }
        return ImagePlaygroundViewController.isAvailable
    }

    private var trimmedDescription: String {
        description.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Create Image")
                        .font(.title.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Describe a picture, then choose the version you like in Apple’s Image Playground.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                TextField("For example: A fox reading under a tree", text: $description, axis: .vertical)
                    .lineLimit(3...6)
                    .padding(14)
                    .appCard(cornerRadius: 16)
                    .accessibilityLabel("Image description")

                Label(privacyNotice, systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button(action: create) {
                    Label("Create image", systemImage: "sparkles")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .appPrimaryButton()
                .disabled(trimmedDescription.isEmpty || !supportsImagePlayground)

                if !supportsImagePlayground {
                    Text("Image Playground isn’t ready on this device. Turn on Apple Intelligence in the Settings app and wait for its downloads to finish.")
                        .font(.footnote)
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                if !images.isEmpty { gallery }
            }
            .padding(20)
            .frame(maxWidth: 650, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Create Image")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .mainTabBar()
        .background(AppPalette.background)
        .tint(AppPalette.accent)
        .onAppear { images = CreatedImageStore.all() }
        .onChange(of: description) { errorMessage = nil }
        .imagePlaygroundSheet(isPresented: $showsPlayground, concept: trimmedDescription, onCompletion: keep)
        .modifier(AppleStylesOnly())
        .quickLookPreview($previewedImage, in: images)
        .alert("Delete this image?", isPresented: Binding(
            get: { imageToDelete != nil }, set: { if !$0 { imageToDelete = nil } }
        ), presenting: imageToDelete) { image in
            Button("Delete", role: .destructive) { delete(image) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This removes it from this app. Copies you saved elsewhere stay.")
        }
    }

    private var privacyNotice: LocalizedStringKey {
        if #available(iOS 27, *) {
            return "Images are not made on this device. Your description and any picture you add are sent to Apple’s Private Cloud Compute servers. This needs internet, and Apple sets a daily limit."
        }
        return "Images are made by Apple’s Image Playground, not by the model you use for chat."
    }

    private var gallery: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your images")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(Array(images.enumerated()), id: \.element) { index, image in
                    CreatedImageTile(
                        image: image,
                        name: String(localized: "Image \(images.count - index)"),
                        open: { previewedImage = image },
                        delete: { imageToDelete = image }
                    )
                }
            }
        }
    }

    private func create() {
        if case .blocked(let category) = ChatSafetyGate.evaluate(trimmedDescription) {
            errorMessage = category.refusalMessage
        } else {
            showsPlayground = true
        }
    }

    private func keep(_ temporaryFile: URL) {
        do {
            try CreatedImageStore.add(temporaryFile)
            images = CreatedImageStore.all()
        } catch {
            errorMessage = String(localized: "Couldn’t save this image: \(error.localizedDescription)")
            AppLogger.app.error("Failed to save a created image: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func delete(_ image: URL) {
        do {
            try CreatedImageStore.delete(image)
        } catch {
            errorMessage = String(localized: "Couldn’t delete this image: \(error.localizedDescription)")
        }
        images = CreatedImageStore.all()
    }
}

private struct CreatedImageTile: View {
    let image: URL
    let name: String
    let open: () -> Void
    let delete: () -> Void
    @State private var thumbnail: UIImage?

    var body: some View {
        Button(action: open) {
            AppPalette.card
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let thumbnail { Image(uiImage: thumbnail).resizable().scaledToFill() }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .overlay(alignment: .topTrailing) {
            Menu {
                ShareLink(item: image) { Label("Share", systemImage: "square.and.arrow.up") }
                Button("Delete", systemImage: "trash", role: .destructive, action: delete)
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.55))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Options for \(name)")
        }
        .task(id: image) {
            thumbnail = await UIImage(contentsOfFile: image.path)?
                .byPreparingThumbnail(ofSize: CGSize(width: 600, height: 600))
        }
    }
}

/// Keeps other companies' image services out, because they would send the description
/// outside Apple, and does not offer pictures of people from the photo library.
@available(iOS 18.1, *)
private struct AppleStylesOnly: ViewModifier {
    func body(content: Content) -> some View {
        // Xcode 26 does not have the iOS 27 `any` style.
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            content
                .imagePlaygroundGenerationStyle(.any, in: [.any, .animation, .illustration, .sketch])
                .imagePlaygroundOptions(options)
        } else {
            namedStyles(content)
        }
        #else
        namedStyles(content)
        #endif
    }

    @ViewBuilder
    private func namedStyles(_ content: Content) -> some View {
        if #available(iOS 26.4, *) {
            content
                .imagePlaygroundGenerationStyle(.animation, in: [.animation, .illustration, .sketch])
                .imagePlaygroundOptions(options)
        } else if #available(iOS 18.4, *) {
            content
                .imagePlaygroundGenerationStyle(.animation, in: [.animation, .illustration, .sketch])
                .imagePlaygroundPersonalizationPolicy(.disabled)
        } else {
            content
        }
    }

    @available(iOS 26.4, *)
    private var options: ImagePlaygroundOptions {
        var options = ImagePlaygroundOptions()
        options.personalization = .disabled
        return options
    }
}
