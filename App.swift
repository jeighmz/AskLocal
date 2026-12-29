import SwiftUI
import UniformTypeIdentifiers

@main
struct AskLocal: App {
    var body: some Scene {
        Window("Ask Local", id: "main") {
            Workspace().frame(minWidth: 760, minHeight: 500)
        }.defaultSize(width: 960, height: 650)
    }
}

@MainActor
final class StateModel: ObservableObject {
    @Published var library = Library()
    @Published var question = ""
    @Published var lastQuestion = ""
    @Published var answer = ""
    @Published var sources: [Passage] = []
    @Published var status = ""
    @Published var error = ""
    @Published var busy = false
    var job: Task<Void, Never>?

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = Library.formats.compactMap { UTType(filenameExtension: $0) }
        panel.prompt = "Use selection"
        panel.message = "Choose files or folders. All supported files in subfolders will be included."
        if panel.runModal() == .OK { load(panel.urls) }
    }

    func reset() {
        library = Library()
        question = ""
        lastQuestion = ""
        answer = ""
        sources = []
        status = ""
        error = ""
    }

    func load(_ urls: [URL], example: Bool = false) {
        reset()
        busy = true
        status = "Reading documents…"
        job = Task {
            defer { busy = false; status = "" }
            do {
                let worker = Task.detached(priority: .userInitiated) {
                    var db = Library()
                    try db.read(urls)
                    return db
                }
                var db = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                status = "Connecting to Ollama…"
                try await Ollama.ready()
                let count = db.passages.count
                for start in stride(from: 0, to: count, by: 16) {
                    try Task.checkCancellation()
                    let end = min(count, start + 16)
                    status = "Indexing passages \(start+1)–\(end) of \(count)…"
                    let vectors = try await Ollama.embed(db.passages[start..<end].map { "search_document: " + $0.text })
                    for i in start..<end { db.passages[i].vector = vectors[i-start] }
                }
                try Task.checkCancellation()
                library = db
                if example { question = "Where and when will the survey team meet?" }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }

    func ask() {
        let q = question.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !q.isEmpty, !busy, !library.files.isEmpty else { return }
        guard q.count <= 1500 else { error = "Please shorten the question to 1,500 characters."; return }
        busy = true
        error = ""
        lastQuestion = q
        question = ""
        answer = ""
        sources = []
        status = "Searching documents…"
        job = Task {
            defer { busy = false; status = "" }
            do {
                try await Ollama.ready()
                let vector = try await Ollama.embed(["search_query: " + q])[0]
                let db = library
                let matches = await Task.detached { db.search(q, vector: vector) }.value
                try Task.checkCancellation()
                sources = matches
                status = "Writing an answer…"
                let text = try await Ollama.answer(q, passages: matches)
                try Task.checkCancellation()
                answer = text
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
                question = q
            }
        }
    }
}

struct Workspace: View {
    @StateObject private var state = StateModel()
    @FocusState private var focused: Bool
    let accent = Color(red:0.04, green:0.47, blue:0.43)
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading, spacing:18) {
                Label("Ask Local",systemImage:"books.vertical.fill").font(.title2.bold()).foregroundStyle(accent)
                Button { state.choose() } label: {
                    Label(state.library.files.isEmpty ? "Choose files or folder" : "Change selection",systemImage:"folder.badge.plus")
                        .frame(maxWidth:.infinity).padding(.vertical,3)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(state.busy).keyboardShortcut("o")
                if state.library.files.isEmpty {
                    Text("PDF, Word (.docx), RTF, Markdown, TXT, CSV and TSV").foregroundStyle(.secondary).lineSpacing(3)
                    Spacer()
                } else {
                    HStack {
                        Text("Documents (\(state.library.files.count))").font(.headline)
                        Spacer()
                        Button("Clear") { state.reset() }.buttonStyle(.link).disabled(state.busy)
                    }
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:10) {
                            ForEach(state.library.files,id:\.self) { file in
                                Label(file.lastPathComponent,systemImage:"doc.text").lineLimit(2).help(file.path)
                            }
                            ForEach(state.library.warnings.indices,id:\.self) { i in
                                Text(state.library.warnings[i]).font(.caption).foregroundStyle(.orange)
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }
                }
                Divider()
                Label("On this Mac",systemImage:"laptopcomputer").font(.headline)
                Text("Llama 3.2 · 3B\nNomic Embed Text").foregroundStyle(.secondary).lineSpacing(4)
            }.padding(20).frame(width:244).background(.quaternary.opacity(0.42))
            Divider()
            VStack(alignment:.leading,spacing:16) {
                if state.lastQuestion.isEmpty {
                    Spacer()
                    VStack(spacing:15) {
                        Image(systemName: "doc.text.magnifyingglass").font(.system(size:42)).foregroundStyle(accent)
                        Text(state.library.files.isEmpty ? "Ask your documents" : "Ready for questions").font(.system(size:27, weight:.semibold, design:.rounded))
                        Text(state.library.files.isEmpty ? "Choose files or a folder to search. The index stays in memory until you clear it or quit." : "Ask a question below. Check the numbered excerpts to see where the answer comes from.")
                            .foregroundStyle(.secondary).font(.body).multilineTextAlignment(.center).lineSpacing(4).frame(maxWidth:355)
                        if state.library.files.isEmpty && !state.busy, let file = Bundle.main.url(forResource:"Example", withExtension:"txt") {
                            Button("Try a sample document") { state.load([file], example:true) }.buttonStyle(.link)
                        }
                    }.frame(maxWidth:.infinity)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(alignment:.leading,spacing:16) {
                            Text(state.lastQuestion).font(.title2.weight(.semibold)).textSelection(.enabled)
                            if !state.answer.isEmpty {
                                Text(verbatim:state.answer).font(.system(size:16)).lineSpacing(5).textSelection(.enabled)
                            }
                            if !state.sources.isEmpty {
                                Divider()
                                Text("Source excerpts").font(.headline).foregroundStyle(.secondary)
                                ForEach(state.sources.indices,id:\.self) { i in
                                    let item = state.sources[i]
                                    VStack(alignment:.leading,spacing:8) {
                                        HStack {
                                            Text("[\(i+1)]  \(item.label)").font(.headline).foregroundStyle(accent).help(item.file.path)
                                            Spacer()
                                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.file]) }.buttonStyle(.link)
                                        }
                                        Text(verbatim:item.text).lineSpacing(3).textSelection(.enabled)
                                    }.padding(14).background(.quaternary.opacity(0.45), in:RoundedRectangle(cornerRadius:12))
                                }
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(.trailing,8).padding(.top,8)
                    }.id(state.lastQuestion)
                }
                if state.busy {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text(state.status)
                        Spacer()
                        Button("Cancel") { state.job?.cancel() }
                    }
                }
                if !state.error.isEmpty { Text(state.error).foregroundStyle(.red).textSelection(.enabled) }
                HStack(spacing:10) {
                    TextField("Ask a question about your files",text:$state.question)
                        .textFieldStyle(.plain).font(.system(size:15)).focused($focused).onSubmit { state.ask() }
                    Button("Ask") { state.ask() }.controlSize(.large).buttonStyle(.borderedProminent)
                        .disabled(state.question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }.padding(12).background(.background,in:RoundedRectangle(cornerRadius:14))
                    .overlay(RoundedRectangle(cornerRadius:14).stroke(.secondary.opacity(0.25)))
                    .disabled(state.busy || state.library.files.isEmpty)
                Text("Each question starts fresh. Check important details against the excerpts.").font(.caption).foregroundStyle(.secondary)
            }.padding(26).frame(maxWidth:.infinity,maxHeight:.infinity)
        }.tint(accent).onChange(of:state.busy) { _, busy in if !busy { focused = true } }
    }
}
