import SwiftUI
import UIKit

/// Renders model output. Equatable so finished text is not parsed again while
/// another message streams, and only the changing block is laid out again.
struct MarkdownText: View, Equatable {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(MarkdownParser.blocks(in: text).enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block).equatable()
            }
        }
        .textSelection(.enabled)
    }
}

private struct MarkdownBlockView: View, Equatable {
    let block: MarkdownBlock

    var body: some View {
        switch block {
        case .heading(let level, let text):
            Text(MarkdownParser.inline(text))
                .font(level == 1 ? .title2.bold() : level == 2 ? .title3.bold() : .headline)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            Text(MarkdownParser.inline(text))
        case .listItem(let indent, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(marker)
                    .foregroundStyle(AppPalette.accent)
                    .monospacedDigit()
                Text(MarkdownParser.inline(text))
            }
            .padding(.leading, CGFloat(min(indent, 4)) * 16)
            .accessibilityElement(children: .combine)
        case .quote(let text):
            Text(MarkdownParser.inline(text))
                .foregroundStyle(.secondary)
                .padding(.leading, 12)
                .overlay(alignment: .leading) {
                    Capsule().fill(AppPalette.accent.opacity(0.5)).frame(width: 3)
                }
        case .code(let language, let text):
            MarkdownCodeBlock(language: language, code: text)
        case .table(let rows):
            MarkdownTable(rows: rows)
        case .divider:
            Divider()
        }
    }
}

private struct MarkdownCodeBlock: View {
    let language: String
    let code: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: language)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = code }
                    .font(.caption)
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Copy code")
            }
            .padding(.leading, 12)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(verbatim: code)
                    .font(.footnote.monospaced())
                    .fixedSize(horizontal: true, vertical: true)
                    .padding([.horizontal, .bottom], 12)
            }
        }
        .background(AppPalette.background, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct MarkdownTable: View {
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 8) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            Text(MarkdownParser.inline(cell))
                                .font(index == 0 ? .subheadline.bold() : .subheadline)
                                .frame(maxWidth: 220, alignment: .leading)
                        }
                    }
                    if index == 0 { Divider() }
                }
            }
            .padding(12)
        }
        .background(AppPalette.background, in: RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    ScrollView {
        MarkdownText(text: """
        ## Sleep tips
        A **short** list with `code`:
        1. Keep a schedule
           every day
        2. Dim the lights
          - One hour before bed

        | Habit | Effect |
        |---|---|
        | Walk | Calm |

        ```swift
        print("still streaming")
        """)
        .padding()
    }
}
