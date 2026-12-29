import Foundation
import AppKit
import PDFKit

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Passage {
    let file: URL
    let page: Int?
    let text: String
    var vector: [Float] = []
    var label: String {
        file.lastPathComponent + (page.map { " · p. \($0)" } ?? "")
    }
}

struct Library {
    var files: [URL] = []
    var passages: [Passage] = []
    var warnings: [String] = []
    static let formats = Set(["md","markdown","txt","pdf","docx","rtf","csv","tsv"])
    static func split(_ text: String) -> [String] {
        var result: [String] = []
        var tail = text[...]
        while !tail.isEmpty {
            let sample = tail.prefix(1250)
            var end = sample.endIndex
            if end != tail.endIndex, let boundary = sample.suffix(300).lastIndex(where: { $0.isWhitespace }) {
                end = boundary
            }
            let chunk = tail[..<end].trimmingCharacters(in: .whitespacesAndNewlines)
            if !chunk.isEmpty { result.append(chunk) }
            if end == tail.endIndex { break }
            tail = tail[tail.index(end, offsetBy: -160)...]
        }
        return result
    }

    mutating func read(_ selection: [URL]) throws {
        var seen = Set<URL>()
        let fm = FileManager.default
        var candidates = [URL]()
        func add(_ url: URL) {
            let url = url.standardizedFileURL
            guard Self.formats.contains(url.pathExtension.lowercased()), seen.insert(url).inserted else { return }
            candidates.append(url)
        }
        for root in selection {
            if root.hasDirectoryPath {
                let walk = fm.enumerator(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey],
                    options: [.skipsHiddenFiles,.skipsPackageDescendants], errorHandler: { _,_ in true })
                while let file = walk?.nextObject() as? URL {
                    try Task.checkCancellation()
                    if (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
                        walk?.skipDescendants()
                    } else if !file.hasDirectoryPath { add(file) }
                }
            } else { add(root) }
        }
        for file in candidates.sorted(by: { $0.path < $1.path }) {
            try Task.checkCancellation()
            let start = passages.count
            do {
                let info = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .ubiquitousItemDownloadingStatusKey])
                guard info.isRegularFile == true, info.ubiquitousItemDownloadingStatus != .notDownloaded else {
                    throw Problem("File unavailable locally")
                }
                let ext = file.pathExtension.lowercased()
                guard (info.fileSize ?? 0) <= (ext == "pdf" ? 150 : 15) * 1024 * 1024 else {
                    throw Problem("File too large")
                }
                if ext == "pdf" {
                    guard let pdf = PDFDocument(url: file), !pdf.isLocked else { throw Problem("Locked or unreadable PDF") }
                    var empty = 0
                    for i in 0..<pdf.pageCount {
                        try Task.checkCancellation()
                        let chunks = autoreleasepool { Self.split(pdf.page(at: i)?.string ?? "") }
                        if chunks.isEmpty { empty += 1 }
                        passages += chunks.map { Passage(file: file, page: i + 1, text: $0) }
                    }
                    if empty > 0 { warnings.append("\(file.lastPathComponent) · \(empty) pages without text") }
                } else {
                    let content: String
                    if ext == "rtf" || ext == "docx" {
                        let kind: NSAttributedString.DocumentType = ext == "rtf" ? .rtf : .officeOpenXML
                        content = try NSAttributedString(url: file, options: [.documentType:kind], documentAttributes: nil).string
                    } else {
                        let data = try Data(contentsOf: file)
                        guard let string = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) else {
                            throw Problem("Unsupported text encoding")
                        }
                        content = string
                    }
                    passages += Self.split(content).map { Passage(file: file, page: nil, text: $0) }
                }
                if passages.count > start { files.append(file) }
                else { throw Problem("No readable text") }
            } catch is CancellationError { throw CancellationError() }
            catch { warnings.append("\(file.lastPathComponent) · \(error.localizedDescription)") }
        }
        if passages.isEmpty {
            throw Problem(warnings.first ?? "No supported documents found. Choose PDF, DOCX, RTF, Markdown, TXT, CSV or TSV files.")
        }
    }

    func search(_ query: String, vector: [Float]) -> [Passage] {
        func words(_ s: String) -> Set<String> {
            Set(s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        }
        let terms = words(query).subtracting(["what","when","where","which","does","did","why","how","and","the","for","of","to","is","in","a","an","on","are","from","was","it","i","my"])
        var scores = [(Int,Float)]()
        for (i, passage) in passages.enumerated() {
            let similarity = zip(vector,passage.vector).reduce(Float(0)) { $0 + $1.0 * $1.1 }
            let overlap = terms.intersection(words(passage.file.lastPathComponent + " " + passage.text)).count
            scores.append((i,similarity + 0.28 * Float(overlap) / Float(max(1,terms.count))))
        }
        return scores.sorted { $0.1 > $1.1 }.prefix(5).map { passages[$0.0] }
    }
}
