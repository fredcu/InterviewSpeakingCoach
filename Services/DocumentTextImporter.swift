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
        return try String(contentsOf: url, encoding: .utf8)
    }

    enum ImportError: LocalizedError {
        case cannotReadPDF
        var errorDescription: String? { "无法提取 PDF 文字（扫描件可能需要 OCR）。" }
    }
}
