import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import UIKit

enum WorkspaceAction: String, Hashable, CaseIterable {
    case summarize, rewrite, extract, understandImage, analyzeDocument

    var title: String {
        switch self {
        case .summarize: String(localized: "Summarize")
        case .rewrite: String(localized: "Rewrite")
        case .extract: String(localized: "Extract")
        case .understandImage: String(localized: "Read Image Text")
        case .analyzeDocument: String(localized: "Analyze Document")
        }
    }

    var symbol: String {
        switch self {
        case .summarize: "text.alignleft"
        case .rewrite: "pencil.line"
        case .extract: "checklist"
        case .understandImage: "photo"
        case .analyzeDocument: "doc.text"
        }
    }

    var subtitle: LocalizedStringKey {
        switch self {
        case .summarize: "Turn long text into a clear, short summary, privately on your iPhone."
        case .rewrite: "Make your text clearer, shorter, more professional, or in a different style."
        case .extract: "Turn your text into structured information with AI."
        case .understandImage: "Extract and understand text from images, screenshots, and photos using local AI models."
        case .analyzeDocument: "Find key points and answers in your documents, privately on your iPhone."
        }
    }
}

enum WorkspaceSourceKind: String, Hashable {
    case text, image, document
}

private enum ExtractionCategory: String, CaseIterable {
    case names = "Names"
    case dates = "Dates and deadlines"
    case amounts = "Amounts"
    case actionItems = "Action items"
    case keyPoints = "Key points"

    var instruction: String {
        switch self {
        case .names: "List the people named in the source. Copy each name as written."
        case .dates: "Copy dates, times, and relative deadlines as written. Say what each one is for."
        case .amounts: "Copy each amount with its currency or unit. Say what each amount refers to."
        case .actionItems: "List the tasks and next steps. Include who is responsible and when each task is due if the source says."
        case .keyPoints: "List the main facts and decisions in short bullets."
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .names: "Names"
        case .dates: "Dates and deadlines"
        case .amounts: "Amounts"
        case .actionItems: "Action items"
        case .keyPoints: "Key points"
        }
    }
}

private struct RewriteOptionsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var tone: String
    @Binding var detail: String

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Tone").font(.headline)
                LazyVGrid(columns: columns, spacing: 10) {
                    option("Professional", subtitle: "Polished and clear", symbol: "briefcase", selection: $tone)
                    option("Friendly", subtitle: "Warm and approachable", symbol: "face.smiling", selection: $tone)
                    option("Direct", subtitle: "Straight to the point", symbol: "arrow.right", selection: $tone)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Length").font(.headline)
                LazyVGrid(columns: columns, spacing: 10) {
                    option("Short", subtitle: "Key points only", symbol: "text.alignleft", selection: $detail)
                    option("Detailed", subtitle: "Full rewrite", symbol: "text.book.closed", selection: $detail)
                }
            }
        }
    }

    private func option(
        _ value: String,
        subtitle: LocalizedStringKey,
        symbol: String,
        selection: Binding<String>
    ) -> some View {
        let isSelected = selection.wrappedValue == value
        return Button { selection.wrappedValue = value } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(AppPalette.accent)
                Spacer(minLength: 8)
                Text(LocalizedStringKey(value)).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
            .padding(14)
            .background(
                isSelected
                    ? AppPalette.accent.opacity(colorScheme == .dark ? 0.25 : 0.12)
                    : (colorScheme == .dark ? AppPalette.background : Color.clear),
                in: RoundedRectangle(cornerRadius: 16)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isSelected ? AppPalette.accent : AppPalette.border)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct WorkspaceInput: Hashable, Identifiable {
    let id = UUID()
    let action: WorkspaceAction
    let kind: WorkspaceSourceKind
    let title: String
    let text: String
}

@Model
final class SavedTaskResult {
    @Attribute(.unique) var id: UUID
    var title: String
    var actionRawValue: String
    var kindRawValue: String
    var sourceText: String
    var resultText: String
    var createdAt: Date

    init(title: String, action: WorkspaceAction, kind: WorkspaceSourceKind, sourceText: String, resultText: String) {
        id = UUID()
        self.title = title
        actionRawValue = action.rawValue
        kindRawValue = kind.rawValue
        self.sourceText = sourceText
        self.resultText = resultText
        createdAt = .now
    }

    /// Pasted text and photos have no name of their own, so their results are named after how
    /// the source starts.
    var displayTitle: String {
        let unnamed = [
            "", String(localized: "Text"), String(localized: "Camera photo"), String(localized: "Selected image")
        ]
        guard unnamed.contains(title) else { return title }
        let start = sourceText.drop { !$0.isLetter && !$0.isNumber }
            .prefix { !$0.isNewline }
            .trimmingCharacters(in: CharacterSet(charactersIn: " \t*_`#"))
        return start.isEmpty ? String(localized: "Text") : start.truncated(to: 60)
    }
}

struct TaskWorkspaceView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext
    let input: WorkspaceInput
    @State private var hasLoadedInput = false
    @State private var text = ""
    @State private var sourceTitle = ""
    @State private var sourceKind: WorkspaceSourceKind = .text
    @State private var question = ""
    @State private var tone = "Professional"
    @State private var detail = "Short"
    @State private var extractionCategories = Set(ExtractionCategory.allCases)
    @State private var result = ""
    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var progress = WorkspaceProgress.working
    @State private var isImporting = false
    @State private var showsFileImporter = false
    @State private var showsSource = false
    @State private var showsModelSetup = false
    @State private var continueAfterModelSetup = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var imagePreview: UIImage?
    @State private var showsCamera = false
    @State private var task: Task<Void, Never>?
    @State private var documentImportTask: Task<Void, Never>?
    @State private var imageImportTask: Task<Void, Never>?
    @State private var savedID: UUID?
    @State private var summarySource: WorkspaceSourceKind = .text

    var body: some View {
        Group {
            if input.action == .summarize && result.isEmpty && !isWorking {
                summarizeView
            } else if input.action == .extract && result.isEmpty && !isWorking {
                extractView
            } else if input.action == .rewrite && result.isEmpty && !isWorking {
                rewriteView
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        workspaceHeader
                        if !result.isEmpty {
                            resultSection
                        } else if isWorking {
                            workingSection
                        } else {
                            inputSection
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: 650, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(input.action.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .mainTabBar()
        .background(AppPalette.background)
        .tint(AppPalette.accent)
        .onAppear {
            // Also runs when the user comes back from another tab, which must keep their edits.
            if !hasLoadedInput {
                hasLoadedInput = true
                text = input.text
                sourceTitle = input.title
                sourceKind = input.kind
                summarySource = input.kind
            }
        }
        .onDisappear {
            stopRun()
            documentImportTask?.cancel()
            imageImportTask?.cancel()
            isImporting = false
        }
        .sheet(isPresented: $showsCamera) {
            CameraPicker { image in
                guard let data = image.jpegData(compressionQuality: 0.9) else { return }
                importImage(data, title: String(localized: "Camera photo"))
            }
        }
        .fileImporter(isPresented: $showsFileImporter, allowedContentTypes: [.pdf, .plainText, .init(filenameExtension: "md") ?? .plainText]) { selection in
            guard case .success(let url) = selection else { return }
            documentImportTask?.cancel()
            isImporting = true
            documentImportTask = Task {
                do {
                    let imported = try await HomeContentExtractor.document(from: url, limit: WorkspaceRunner.longTextLimit)
                    try Task.checkCancellation()
                    text = imported
                    sourceTitle = url.lastPathComponent
                    sourceKind = .document
                    errorMessage = nil
                } catch {
                    guard !Task.isCancelled else { return }
                    errorMessage = error.localizedDescription
                }
                guard !Task.isCancelled else { return }
                isImporting = false
            }
        }
        .onChange(of: selectedPhoto) { _, photo in
            guard let photo else { return }
            Task {
                do {
                    guard let data = try await photo.loadTransferable(type: Data.self) else { throw HomeImportError.noText }
                    guard selectedPhoto == photo else { return }
                    importImage(data, title: String(localized: "Selected image"))
                } catch {
                    guard selectedPhoto == photo else { return }
                    errorMessage = error.localizedDescription
                }
                selectedPhoto = nil
            }
        }
        .sheet(isPresented: $showsSource) {
            NavigationStack {
                ScrollView { Text(text).frame(maxWidth: .infinity, alignment: .leading).padding() }
                    .navigationTitle(sourceTitle.isEmpty ? String(localized: "Source") : sourceTitle)
                    .toolbar { Button("Done") { showsSource = false } }
            }
        }
        #if !targetEnvironment(simulator)
        .sheet(isPresented: $showsModelSetup, onDismiss: {
            guard continueAfterModelSetup else { return }
            continueAfterModelSetup = false
            if appState.hasUsableDefaultModel { run() }
        }, content: {
            ModelSetupView()
                .environment(appState)
        })
        #endif
    }
}

private extension TaskWorkspaceView {
    private var extractView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                workspaceHeader

                VStack(alignment: .leading, spacing: 8) {
                    sourceTextHeading
                    sourceTextEditor(placeholder: "Paste text to extract key information...", accessibilityLabel: "Text to extract")
                        .frame(height: 210)
                    wordCount
                }

                extractionOptions

                Button(action: run) {
                    Label("Extract", systemImage: "sparkles")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .appPrimaryButton()
                .disabled(!canRun)

                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                #if !targetEnvironment(simulator)
                if !appState.hasUsableDefaultModel {
                    Button("Choose a model") { showsModelSetup = true }
                }
                #endif
            }
            .padding(20)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Extract")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var extractionOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What to extract")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(ExtractionCategory.allCases, id: \.self) { category in
                    if category != ExtractionCategory.allCases.first {
                        Divider().padding(.horizontal, 14)
                    }

                    let isSelected = extractionCategories.contains(category)
                    Button {
                        if isSelected {
                            extractionCategories.remove(category)
                        } else {
                            extractionCategories.insert(category)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Text(category.title)
                                .foregroundStyle(.primary)
                            Spacer(minLength: 0)
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(isSelected ? AppPalette.accent : Color.secondary)
                                .contentTransition(.symbolEffect(.replace))
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .frame(minHeight: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .appCard(cornerRadius: 16)
        }
    }

    private var summarizeView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                workspaceHeader

                Picker("Source type", selection: Binding(
                    get: { summarySource },
                    set: changeSummarySource
                )) {
                    Text("Text").tag(WorkspaceSourceKind.text)
                    Text("Document").tag(WorkspaceSourceKind.document)
                    Text("Image").tag(WorkspaceSourceKind.image)
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(summarySource == .text ? "SOURCE TEXT" : summarySource == .document ? "DOCUMENT" : "IMAGE")
                            .font(.caption2.weight(.bold))
                            .tracking(1)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if summarySource == .text {
                            Button {
                                if let pasted = UIPasteboard.general.string { text = pasted }
                            } label: {
                                Label("Paste", systemImage: "doc.on.clipboard")
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(AppPalette.accent)
                        }
                    }
                    if summarySource == .text {
                        sourceTextEditor(placeholder: "Paste text to summarize...", accessibilityLabel: "Text to summarize")
                            .frame(height: 210)
                    } else if summarySource == .document {
                        documentPicker
                    } else {
                        sourceImagePicker
                            .padding(16)
                            .appCard(cornerRadius: 16)
                    }
                    wordCount
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Summary length").font(.headline)
                    HStack(spacing: 10) {
                        lengthCard("Short", title: "Short", subtitle: "Key points only", symbol: "text.alignleft")
                        lengthCard("Detailed", title: "Detailed", subtitle: "Full summary", symbol: "text.book.closed")
                    }
                }

                Button(action: run) {
                    Label("Generate summary", systemImage: "sparkles")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .appPrimaryButton()
                .disabled(!canRun)

                if isImporting { ProgressView("Reading content…") }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                #if !targetEnvironment(simulator)
                if !appState.hasUsableDefaultModel {
                    Button("Choose a model") { showsModelSetup = true }
                }
                #endif
            }
            .padding(20)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Summarize")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var rewriteView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                workspaceHeader

                VStack(alignment: .leading, spacing: 8) {
                    sourceTextHeading
                    sourceTextEditor(placeholder: "Paste text to rewrite...", accessibilityLabel: "Text to rewrite")
                        .frame(height: 210)
                    wordCount
                }

                RewriteOptionsView(tone: $tone, detail: $detail)

                Button(action: run) {
                    Label("Rewrite", systemImage: "sparkles")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .appPrimaryButton()
                .disabled(!canRun)

                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                #if !targetEnvironment(simulator)
                if !appState.hasUsableDefaultModel {
                    Button("Choose a model") { showsModelSetup = true }
                }
                #endif
            }
            .padding(20)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Rewrite")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var canRun: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isTooLong && !isImporting && appState.hasUsableDefaultModel
            && (input.action != .extract || !extractionCategories.isEmpty)
    }

    private var isTooLong: Bool { text.count > WorkspaceRunner.longTextLimit }

    private var sourceTextHeading: some View {
        HStack {
            Text("SOURCE TEXT")
                .font(.caption2.weight(.bold))
                .tracking(1)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                if let pasted = UIPasteboard.general.string { text = pasted }
            } label: {
                Label("Paste", systemImage: "doc.on.clipboard")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(.bordered)
            .tint(AppPalette.accent)
        }
    }

    private var wordCount: some View {
        Group {
            if isTooLong {
                Text("Shorten the text to \(WorkspaceRunner.longTextLimit.formatted()) characters.").foregroundStyle(.red)
            } else {
                Text("\(text.split(whereSeparator: \.isWhitespace).count.formatted()) words").foregroundStyle(.secondary)
            }
        }
        .font(.caption)
    }

    private var workspaceHeader: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: input.action.symbol)
                .font(.title2)
                .foregroundStyle(AppPalette.accent)
                .frame(width: 52, height: 52)
                .background(AppPalette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 4) {
                Text(input.action.title)
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(input.action.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .appCard()
    }

    private func sourceTextEditor(placeholder: LocalizedStringKey, accessibilityLabel: LocalizedStringKey) -> some View {
        ZStack {
            if text.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "doc.text")
                        .font(.title2.weight(.medium))
                        .foregroundStyle(AppPalette.accent.opacity(0.7))
                    Text(placeholder)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            TextEditor(text: $text)
                .padding(12)
                .scrollContentBackground(.hidden)
                .accessibilityLabel(accessibilityLabel)
        }
        .background(AppPalette.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(AppPalette.border)
                .allowsHitTesting(false)
        }
    }

    private func changeSummarySource(_ kind: WorkspaceSourceKind) {
        guard kind != summarySource else { return }
        documentImportTask?.cancel()
        imageImportTask?.cancel()
        selectedPhoto = nil
        imagePreview = nil
        isImporting = false
        errorMessage = nil
        summarySource = kind
        text = ""
        sourceTitle = ""
        sourceKind = kind
    }

    private var documentPicker: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !text.isEmpty {
                Label(sourceTitle, systemImage: "doc.text").lineLimit(1)
                Button("View source") { showsSource = true }
            }
            Button("Choose document", systemImage: "doc.badge.plus") { showsFileImporter = true }
                .appPrimaryButton()
        }
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .center)
        .padding(16)
        .appCard(cornerRadius: 16)
    }

    private var sourceImagePicker: some View {
        VStack(spacing: 16) {
            if let imagePreview {
                Image(uiImage: imagePreview)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("Selected image preview")
                if !text.isEmpty {
                    Label("\(text.count) characters found", systemImage: "checkmark")
                        .font(.caption).foregroundStyle(.green)
                }
            } else if text.isEmpty {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 42))
                    .foregroundStyle(AppPalette.accent)
                    .frame(width: 88, height: 88)
                    .background(AppPalette.accent.opacity(0.1), in: Circle())
                VStack(spacing: 4) {
                    Text("Add an image").font(.title3.bold())
                    Text("Choose from Photos or capture with Camera.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "text.viewfinder")
                        .font(.title2)
                        .foregroundStyle(AppPalette.accent)
                        .frame(width: 56, height: 56)
                        .background(AppPalette.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sourceTitle).font(.headline).lineLimit(1)
                        Label("\(text.count) characters found", systemImage: "checkmark")
                            .font(.caption).foregroundStyle(.green)
                    }
                    Spacer(minLength: 0)
                }
            }
            HStack(spacing: 10) {
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label(imagePreview == nil ? String(localized: "Choose Photo") : String(localized: "Replace"), systemImage: imagePreview == nil ? "photo" : "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .appPrimaryButton()
                if imagePreview == nil {
                    Button {
                        showsCamera = true
                    } label: {
                        Label("Take Photo", systemImage: "camera")
                            .frame(maxWidth: .infinity)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.bordered)
                    .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                } else {
                    Button(role: .destructive) {
                        imageImportTask?.cancel()
                        text = ""
                        sourceTitle = ""
                        sourceKind = .image
                        imagePreview = nil
                        errorMessage = nil
                        isImporting = false
                    } label: {
                        Label("Remove", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.bordered)
                }
            }
            if !text.isEmpty {
                Button("View extracted text") { showsSource = true }
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, text.isEmpty ? 20 : 0)
    }

    private func lengthCard(_ value: String, title: LocalizedStringKey, subtitle: LocalizedStringKey, symbol: String) -> some View {
        Button { detail = value } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).foregroundStyle(AppPalette.accent)
                Spacer(minLength: 8)
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
            .padding(14)
            .background(
                detail == value
                    ? AppPalette.accent.opacity(colorScheme == .dark ? 0.25 : 0.12)
                    : (colorScheme == .dark ? AppPalette.background : Color.clear),
                in: RoundedRectangle(cornerRadius: 16)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(
                        detail == value
                            ? AppPalette.accent
                            : AppPalette.border
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            #if !targetEnvironment(simulator)
            if !appState.foundationModelAvailable && appState.downloadedModels.isEmpty {
                Label("Set up on-device AI to use this tool", systemImage: "cpu")
                Button("Choose a model") {
                    continueAfterModelSetup = true
                    showsModelSetup = true
                }
                    .appPrimaryButton()
            }
            #endif
            if input.action != .analyzeDocument && input.action != .understandImage && sourceKind != .text && !text.isEmpty {
                Label(sourceTitle, systemImage: sourceKind == .document ? "doc.text" : "text.viewfinder")
                Button("View source") { showsSource = true }
            }
            if input.action == .analyzeDocument {
                documentPicker
            }
            if input.action == .understandImage {
                imageChooser
            }
            VStack(alignment: .leading, spacing: 8) {
                sourceTextHeading
                sourceTextEditor(placeholder: "Paste or import source text...", accessibilityLabel: "Source text")
                    .frame(height: 210)
                wordCount
            }

            if input.action == .understandImage {
                Text("Reads visible text. Photo scene descriptions are not available yet.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if input.action == .analyzeDocument {
                TextField("Optional question about the document", text: $question)
                    .padding(14)
                    .appCard(cornerRadius: 16)
            }
            if input.action == .rewrite {
                Picker("Tone", selection: $tone) {
                    Text("Professional").tag("Professional")
                    Text("Friendly").tag("Friendly")
                    Text("Direct").tag("Direct")
                }
            }
            if input.action == .summarize || input.action == .rewrite {
                Picker("Length", selection: $detail) {
                    Text("Short").tag("Short")
                    Text("Detailed").tag("Detailed")
                }
            }
            if isImporting { ProgressView("Reading content…") }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
                Button("Try again") { self.errorMessage = nil }
                #if !targetEnvironment(simulator)
                if !appState.foundationModelAvailable {
                    Button("Choose another model") { showsModelSetup = true }
                }
                #endif
            }
            Button(action: run) {
                Label(input.action.title, systemImage: "sparkles")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .appPrimaryButton()
            .disabled(!canRun)
        }
    }

    private var imageChooser: some View {
        sourceImagePicker
            .padding(16)
            .appCard(cornerRadius: 16)
    }

    private func importImage(_ data: Data, title: String) {
        imageImportTask?.cancel()
        imagePreview = UIImage(data: data)
        text = ""
        sourceTitle = title
        sourceKind = .image
        errorMessage = nil
        isImporting = true
        imageImportTask = Task {
            do {
                let recognized = try await HomeContentExtractor.image(from: data)
                try Task.checkCancellation()
                text = recognized
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
            guard !Task.isCancelled else { return }
            isImporting = false
        }
    }

    private var workingSection: some View {
        VStack(spacing: 20) {
            ProgressView(progress.title)
            Button("Stop", action: stopRun)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var resultSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Result ready", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            MarkdownText(text: result)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .appCard(cornerRadius: 16)
            Button("View source") { showsSource = true }
            HStack {
                Button(savedID == nil ? String(localized: "Save") : String(localized: "Saved"), systemImage: savedID == nil ? "bookmark" : "checkmark") { save() }
                    .disabled(savedID != nil)
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = result }
                ShareLink(item: result) { Label("Share", systemImage: "square.and.arrow.up") }
            }
            if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            Button("Edit original content") { result = ""; savedID = nil }
            Text("AI can miss details. Check the source before using important information.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func run() {
        let source = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty, input.action != .extract || !extractionCategories.isEmpty else { return }
        errorMessage = nil
        progress = .working
        setWorking(true)
        task = Task { @MainActor in
            do {
                let runner = try await WorkspaceRunner.current(for: appState)
                let answer = if input.action == .summarize || input.action == .analyzeDocument {
                    try await runner.answer(about: source, goal: notesGoal, prompt: prompt(for:)) { progress = $0 }
                } else {
                    try await runner.answer(to: prompt(for: source))
                }
                try Task.checkCancellation()
                result = answer
            } catch {
                // The input stays available when generation is stopped, and a new run may have started.
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
            setWorking(false)
        }
    }

    private func stopRun() {
        task?.cancel()
        setWorking(false)
    }

    private func setWorking(_ working: Bool) {
        isWorking = working
        // A long document takes a while, and a locked screen would interrupt it.
        UIApplication.shared.isIdleTimerDisabled = working
    }

    private var notesGoal: String {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard input.action == .analyzeDocument, !question.isEmpty else { return "summarize the document" }
        return "answer this question: \(question)"
    }

    private func prompt(for source: String) -> String {
        let instruction: String
        switch input.action {
        case .summarize:
            instruction = "Summarize the essential points. "
                + (detail == "Short" ? "Write at most 6 short bullets and nothing else." : "Write a full summary in at most 15 bullets grouped under short headings.")
        case .rewrite: instruction = "Rewrite clearly, preserving meaning. Tone: \(tone). Length: \(detail)."
        case .extract:
            let categories = ExtractionCategory.allCases
                .filter { extractionCategories.contains($0) }
                .map { "- \($0.rawValue): \($0.instruction)" }
                .joined(separator: "\n")
            return """
                Read the source below and extract the actual details for the requested categories.
                Keep names, dates, amounts, and units as written. Use only information in the source.

                SOURCE:
                \(source)
                END OF SOURCE

                Requested categories:
                \(categories)

                Use the requested headings in order. Under each heading, list the matching details.
                If there are no matches for a category, write "None found" for that category.
                """
        case .understandImage: instruction = "Explain the visible text recognized in this image. Do not claim to see the image itself."
        case .analyzeDocument:
            instruction = question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Summarize this document. Quote short supporting passages from the supplied text."
                : "Answer this question using only the supplied document: \(question). Quote short supporting passages. If the answer is absent, say so."
        }
        return "\(instruction)\n\nSOURCE:\n\(source)"
    }

    private func save() {
        guard savedID == nil else { return }
        let item = SavedTaskResult(title: sourceTitle, action: input.action, kind: sourceKind, sourceText: text, resultText: result)
        modelContext.insert(item)
        do {
            try modelContext.save()
            savedID = item.id
        } catch {
            modelContext.delete(item)
            errorMessage = String(localized: "Couldn’t save this result: \(error.localizedDescription)")
        }
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
