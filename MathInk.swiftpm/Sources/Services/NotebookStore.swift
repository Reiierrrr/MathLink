import Foundation
#if canImport(Combine)
import Combine
extension NotebookStore: ObservableObject {}
#endif

@MainActor
final class NotebookStore {
    #if canImport(Combine)
    @Published private(set) var notebooks: [Notebook] = []
    @Published var storageMessage: String?
    @Published private(set) var loaded = false
    #else
    // The command-line tests can run the same persistence logic on Linux.
    private(set) var notebooks: [Notebook] = []
    var storageMessage: String?
    private(set) var loaded = false
    #endif
    private var fileURL: URL?
    private var pendingSave: Task<Void, Never>?
    private var canSave = true
    private var dirty = false
    private var backedUpSession = false

    private func storageURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("MathInk", isDirectory: true)
            .appendingPathComponent("notebooks-v1.json")
    }

    // The first screen is read-only until the user changes a notebook.
    func loadIfNeeded(from customURL: URL? = nil) {
        guard !loaded else { return }
        defer { loaded = true }
        fileURL = customURL ?? storageURL()
        guard let url = fileURL else {
            canSave = false
            storageMessage = "Local storage is unavailable. Changes are temporary. Export your work before closing."
            return
        }
        do {
            let data = try Data(contentsOf: url)
            notebooks = try JSONDecoder().decode([Notebook].self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            if recover(url) { return }
            notebooks = [Notebook(title: "Algebra practice", level: .igcse, topic: "Equations",
                                  pages: [NotebookPage(title: "Page 1")])]
        } catch {
            if recover(url) { return }
            canSave = false
            storageMessage = "Couldn’t open your saved work. The original is untouched. New work is temporary. Export before closing."
        }
    }

    private func recover(_ url: URL) -> Bool {
        for ext in ["backup","older"] {
            guard let data = try? Data(contentsOf:url.appendingPathExtension(ext)),
                  let books = try? JSONDecoder().decode([Notebook].self,from:data) else { continue }
            notebooks = books
            // Preserve the broken database for inspection before allowing edits.
            do {
                if FileManager.default.fileExists(atPath:url.path) {
                    try FileManager.default.copyItem(at:url,to:url.appendingPathExtension("damaged-"+UUID().uuidString))
                }
                backedUpSession = true
                storageMessage = "Recovered a previous save. Check for recent changes before editing."
            } catch {
                canSave = false
                storageMessage = "Recovered a read-only backup. Export your work before closing."
            }
            return true
        }
        return false
    }

    func notebook(_ id: UUID) -> Notebook? { notebooks.first { $0.id == id } }

    @discardableResult
    func create(title: String, level: CourseLevel, topic: String) -> UUID {
        let book = Notebook(title: clean(title, fallback: "Untitled notebook"), level: level,
                            topic: clean(topic, fallback: "General mathematics"),
                            pages: [NotebookPage(title: "Page 1")])
        notebooks.insert(book, at: 0)
        commit()
        return book.id
    }

    func rename(_ id: UUID, title: String, level: CourseLevel, topic: String) {
        guard let i = notebooks.firstIndex(where: { $0.id == id }) else { return }
        notebooks[i].title = clean(title, fallback: "Untitled notebook")
        notebooks[i].level = level
        notebooks[i].topic = clean(topic, fallback: "General mathematics")
        notebooks[i].modifiedAt = Date()
        commit()
    }

    func delete(_ id: UUID) {
        notebooks.removeAll { $0.id == id }
        commit()
    }

    @discardableResult
    func addPage(to id: UUID) -> UUID? {
        guard let i = notebooks.firstIndex(where: { $0.id == id }) else { return nil }
        let titles = Set(notebooks[i].pages.map(\.title))
        var number = notebooks[i].pages.count + 1
        while titles.contains("Page \(number)") { number += 1 }
        let page = NotebookPage(title: "Page \(number)",
                                paper: notebooks[i].pages.last?.paper ?? .grid)
        notebooks[i].pages.append(page)
        notebooks[i].modifiedAt = Date()
        commit()
        return page.id
    }

    func appendImportedPages(_ pages: [NotebookPage], to id: UUID) -> UUID? {
        guard let i = notebooks.firstIndex(where: { $0.id == id }), !pages.isEmpty else { return nil }
        notebooks[i].pages.append(contentsOf: pages)
        notebooks[i].modifiedAt = Date(); commit(); return pages.first?.id
    }

    func extendPage(_ pageID: UUID, in id: UUID) {
        guard let i = notebooks.firstIndex(where: { $0.id == id }), let j = notebooks[i].pages.firstIndex(where: { $0.id == pageID }) else { return }
        guard notebooks[i].pages[j].pdfBackground == nil else { return }
        let size = notebooks[i].pages[j].sheetSize ?? SheetGeometry.standard
        notebooks[i].pages[j].sheetSize = CGSize(width: size.width, height: size.height + 1250)
        notebooks[i].modifiedAt = Date(); commit()
    }

    func growPage(_ pageID: UUID, in id: UUID, to size: CGSize) {
        guard let i = notebooks.firstIndex(where: { $0.id == id }), let j = notebooks[i].pages.firstIndex(where: { $0.id == pageID }), size.height.isFinite, size.width.isFinite else { return }
        let old = notebooks[i].pages[j].sheetSize ?? SheetGeometry.standard
        guard size.height > old.height, size.width >= 900, notebooks[i].pages[j].pdfBackground == nil else { return }
        notebooks[i].pages[j].sheetSize = size
        notebooks[i].modifiedAt = Date(); commit()
    }

    func renamePage(_ pageID: UUID, in bookID: UUID, title: String) {
        guard let i = notebooks.firstIndex(where: { $0.id == bookID }),
              let j = notebooks[i].pages.firstIndex(where: { $0.id == pageID }) else { return }
        let name = clean(title, fallback: notebooks[i].pages[j].title)
        notebooks[i].pages[j].title = name
        notebooks[i].modifiedAt = Date()
        commit()
    }

    func duplicatePage(_ pageID: UUID, in bookID: UUID) -> UUID? {
        guard let i = notebooks.firstIndex(where: { $0.id == bookID }),
              let j = notebooks[i].pages.firstIndex(where: { $0.id == pageID }) else { return nil }
        let old = notebooks[i].pages[j]
        let copy = NotebookPage(title: old.title + " copy", paper: old.paper, drawing: old.drawing, transcript: old.transcript, mathNotes: old.mathNotes, sheetSize: old.sheetSize, pdfBackground: old.pdfBackground, pdfOriginal: old.pdfOriginal)
        notebooks[i].pages.insert(copy, at: j + 1)
        notebooks[i].modifiedAt = Date()
        commit()
        return copy.id
    }

    func deletePage(_ pageID: UUID, in notebookID: UUID) {
        guard let i = notebooks.firstIndex(where: { $0.id == notebookID }),
              notebooks[i].pages.count > 1 else { return }
        notebooks[i].pages.removeAll { $0.id == pageID }
        notebooks[i].modifiedAt = Date()
        commit()
    }

    func updatePaper(_ paper: PaperStyle, pageID: UUID, notebookID: UUID) {
        guard let i = notebooks.firstIndex(where: { $0.id == notebookID }),
              let p = notebooks[i].pages.firstIndex(where: { $0.id == pageID }) else { return }
        notebooks[i].pages[p].paper = paper
        notebooks[i].modifiedAt = Date()
        commit()
    }

    func insertNote(_ note: MathNote, pageID: UUID, notebookID: UUID, transcript: String? = nil) {
        guard let i = notebooks.firstIndex(where: { $0.id == notebookID }),
              let j = notebooks[i].pages.firstIndex(where: { $0.id == pageID }) else { return }
        var notes = notebooks[i].pages[j].mathNotes ?? []
        notes.removeAll { old in
            if old.graph16 != nil || note.graph16 != nil { return old.id == note.id }
            if let anchor = note.placement, let existing = old.placement {
                return existing.source == anchor.source
            }
            if old.autoRevision != nil || note.autoRevision != nil {
                return note.autoRevision != nil && note.autoRevision == old.autoRevision
            }
            return old.placement == nil && note.placement == nil && old.problem == note.problem
                && old.value == note.value && old.explanation == note.explanation
        }
        notes.insert(note, at: 0)
        notebooks[i].pages[j].mathNotes = notes
        if let transcript { notebooks[i].pages[j].transcript = transcript }
        notebooks[i].modifiedAt = Date()
        commit()
    }

    func invalidateAutomaticNotes(keeping revisions: Set<String>, pageID: UUID, notebookID: UUID) {
        guard let i = notebooks.firstIndex(where: { $0.id == notebookID }),
              let j = notebooks[i].pages.firstIndex(where: { $0.id == pageID }),
              let old = notebooks[i].pages[j].mathNotes else { return }
        let retained = old.filter { note in
            guard let key = note.autoRevision else { return true }
            return revisions.contains(key)
        }
        guard retained.count != old.count else { return }
        notebooks[i].pages[j].mathNotes = retained
        commit()
    }

    func removeNote(_ noteID: UUID, pageID: UUID, notebookID: UUID) {
        guard let i = notebooks.firstIndex(where: { $0.id == notebookID }),
              let j = notebooks[i].pages.firstIndex(where: { $0.id == pageID }) else { return }
        var notes = notebooks[i].pages[j].mathNotes ?? []
        notes.removeAll { $0.id == noteID }
        notebooks[i].pages[j].mathNotes = notes
        notebooks[i].modifiedAt = Date()
        commit()
    }

    func saveTranscript(_ text: String, pageID: UUID, notebookID: UUID) {
        guard let i = notebooks.firstIndex(where: { $0.id == notebookID }),
              let j = notebooks[i].pages.firstIndex(where: { $0.id == pageID }) else { return }
        let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
        notebooks[i].pages[j].transcript = note.isEmpty ? nil : note
        notebooks[i].modifiedAt = Date()
        commit()
    }

    func updateDrawing(_ data: Data, pageID: UUID, notebookID: UUID, sheetSize: CGSize? = nil) {
        guard let i = notebooks.firstIndex(where: { $0.id == notebookID }),
              let p = notebooks[i].pages.firstIndex(where: { $0.id == pageID }),
              notebooks[i].pages[p].drawing != data else { return }
        if notebooks[i].pages[p].sheetSize == nil { notebooks[i].pages[p].sheetSize = sheetSize }
        notebooks[i].pages[p].drawing = data
        notebooks[i].modifiedAt = Date()
        dirty = true
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    private func commit() {
        dirty = true
        saveNow()
    }

    func saveNow() {
        pendingSave?.cancel()
        pendingSave = nil
        guard loaded, dirty, canSave, let fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(notebooks)
            if !backedUpSession, FileManager.default.fileExists(atPath:fileURL.path) {
                let previous = try Data(contentsOf:fileURL)
                _ = try JSONDecoder().decode([Notebook].self, from:previous)
                let backup = fileURL.appendingPathExtension("backup")
                if let last = try? Data(contentsOf:backup),
                   (try? JSONDecoder().decode([Notebook].self,from:last)) != nil {
                    try last.write(to:fileURL.appendingPathExtension("older"),options:.atomic)
                }
                try previous.write(to:backup,options:.atomic)
                backedUpSession = true
            }
            try data.write(to: fileURL, options: .atomic)
            dirty = false
            storageMessage = nil
        } catch {
            storageMessage = "Saving failed. Edit to retry or export a PDF before closing."
        }
    }

    private func clean(_ text: String, fallback: String) -> String {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? fallback : String(value.prefix(100))
    }
}
