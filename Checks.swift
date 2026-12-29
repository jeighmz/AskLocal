import AppKit
import PDFKit

@main struct Checks {
    static func main() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        let nested = dir.appendingPathComponent("nested",isDirectory:true)
        try fm.createDirectory(at:nested,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:dir) }
        let sample = nested.appendingPathComponent("test.md")
        try "Juniper Pier opens at sunrise".write(to: sample,atomically:true,encoding:.utf8)
        try "Unrelated".write(to:dir.appendingPathComponent(".hidden.txt"),atomically:true,encoding:.utf8)
        try fm.createSymbolicLink(at:dir.appendingPathComponent("link.md"),withDestinationURL:sample)
        let note = NSAttributedString(string:"Handbook for river guides")
        for (ext,format) in [("rtf",NSAttributedString.DocumentType.rtf),("docx",.officeOpenXML)] {
            let data = try note.data(from:NSRange(location:0,length:note.length),documentAttributes:[.documentType:format])
            try data.write(to:dir.appendingPathComponent("test." + ext))
        }
        var rect = CGRect(x:0,y:0,width:500,height:500)
        let pdf = CGContext(dir.appendingPathComponent("report.pdf") as CFURL,mediaBox:&rect,nil)!
        pdf.beginPDFPage(nil)
        pdf.endPDFPage()
        pdf.beginPDFPage(nil)
        pdf.textPosition = CGPoint(x:50,y:200)
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string:"Orchid harvest")),pdf)
        pdf.endPDFPage()
        pdf.closePDF()
        var db = Library()
        try db.read([dir,sample])
        precondition(db.files.count == 4 && db.passages.count == 4 && db.warnings.count == 1)
        precondition(db.passages.contains { $0.page == 2 && $0.text.contains("Orchid") })
        precondition(db.search("Where is Juniper Pier?",vector:[]).first?.file == sample)
        let parts = Library.split(String(repeating:"a",count:3000) + "END")
        precondition(parts.count == 3 && parts.last!.hasSuffix("END"))
        // Handcrafted vectors keep this ranking test independent of model downloads.
        var library = Library()
        library.passages = (0..<10).map { _ in
            Passage(file:sample, page:nil, text:"An unrelated sentence", vector:[0,1])
        }
        library.passages.append(Passage(file:sample, page:nil, text:"The launch is at dawn",vector:[1,0]))
        let results = library.search("When do we begin?",vector:[1,0])
        precondition(results.count == 5 && results[0].text == "The launch is at dawn")
        let query = "Project Z41"
        library.passages.append(Passage(file:sample,page:nil,text:"Project Z41",vector:[0.9,0.44]))
        precondition(library.search(query, vector:[1,0])[0].text == query)
        precondition(Library.split("  \n   ").isEmpty)
        print("File, chunking, and search checks passed.")
    }
}
