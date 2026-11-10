import Foundation
import PDFKit
import UniformTypeIdentifiers

enum DocumentTextImporter {
    static let supported: [UTType] = [.plainText, .pdf, UTType(filenameExtension: "md") ?? .plainText]

    static func read(url: URL) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        if url.pathExtension.lowercased() == "pdf" {
            guard let pdf = PDFDocument(url: url), let result = pdf.string else {
                throw ImportError.cannotReadPDF
            }
            return result
        }
        return normalizeText(try String(contentsOf: url, encoding: .utf8))
    }

    static func normalizeText(_ text: String) -> String {
        let withoutBOM = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        return withoutBOM.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    /// What a pasted or imported text should do to a field that already has content.
    enum PasteOutcome: Equatable {
        /// Nothing to do: the text is only whitespace, or identical to what is already there.
        case ignore
        /// The field is empty, so the text goes in without asking.
        case apply(String)
        /// The field has different text, so ask before replacing it.
        case confirm(String)
    }

    /// One rule for both the paste button and the file importer.
    static func pasteResult(existing: String, pasted: String) -> PasteOutcome {
        let incoming = normalizeText(pasted).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !incoming.isEmpty else { return .ignore }
        let current = normalizeText(existing).trimmingCharacters(in: .whitespacesAndNewlines)
        if current == incoming { return .ignore }
        return current.isEmpty ? .apply(incoming) : .confirm(incoming)
    }

    enum ImportError: LocalizedError {
        case cannotReadPDF
        var errorDescription: String? { L("无法提取 PDF 文字（扫描件可能需要 OCR）。") }
    }
}
