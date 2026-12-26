import SwiftUI
import Vision
import UIKit
import PencilKit
import PDFKit
import UniformTypeIdentifiers

struct NotebookEditor: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var focus = false
    let notebookID: UUID
    @State private var selectedPage: UUID?
    @State private var selectedTool: DrawingTool = .pen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ink = Color(uiColor: InkColor.graphite.color)
    @State private var markerColor = Color(uiColor: InkColor.gold.color)
    @State private var opacity: Double = 1
    @State private var ruler = false
    @State private var palette = false
    @State private var reading = false
    @AppStorage("mathink.autoSolve") private var autoAnswers = true
    @AppStorage("mathlink.rowNetDisabled") private var rowNetDisabled = false
    @AppStorage("mathlink.usePreviousEquationModel") private var usePreviousEquationModel = false
    @AppStorage("mathlink.equation8Disabled") private var equation8Disabled = false
    @AppStorage("mathlink.glyph7Disabled") private var glyph7Disabled = false
    @AppStorage("mathlink.compactDisabled") private var compactDisabled = false
    @State private var receipt: AutoReceipt?
    @State private var recentScan: ScanRecord?
    @State private var writing = false
    @State private var restoreDock: Task<Void, Never>?
    @State private var pendingRecognition: Task<Void, Never>?
    @State private var checkingModel = false
    @State private var importingRowNet = false
    @State private var needsRowNet = false
    @State private var showModelReport = false
    @State private var modelReport = ""
    @State private var attempted = Set<String>()
    @State private var notesCollapsed = true
    @State private var viewingNote: MathNote?
    @State private var previousTool: DrawingTool = .eraser
    @State private var lastPen: DrawingTool = .pen
    @State private var penWidth: CGFloat = 3
    @AppStorage("mathink.finger.p11") private var fingerDrawing = false
    @AppStorage("mathlink.recognitionMode") private var recognitionMode = "Balanced"
    @State private var labSeed = ""
    @State private var transferToLab = false
    @State private var showLab = false
    @State private var showLabSheet = false
    @State private var showPages = false
    @State private var confirmDelete = false
    @State private var isRenaming = false
    @State private var pageName = ""
    @State private var sharePDF: SharePDF15?
    @State private var exported: NotebookPDF?
    @State private var showExporter = false
    @State private var exportError = false
    @AppStorage("mathlink.autoGrow15") private var autoGrow = false
    @AppStorage("mathlink.learnOnInsert15") private var learnOnInsert = false
    @AppStorage("mathlink.squeezeReview15") private var squeezeReview = false
    @AppStorage("mathlink.skipVerifier17") private var skipVerifier = true
    @AppStorage("mathlink.skipReader17") private var skipReader = false
    @AppStorage("mathlink.skipLayout15") private var skipLayout = false
    @AppStorage("mathlink.circle15") private var circle = false
    @AppStorage("mathlink.underline15") private var underline = false
    @AppStorage("mathlink.scratch15") private var scratch = false
    @State private var gesture: PendingGesture15?
    @State private var selectedInk: NotebookPage?
    @State private var calibrating = false
    @State private var importingPDF = false
    @State private var pdfImportError = false
    @StateObject private var controller = CanvasController()

    private var notebook: Notebook? { store.notebook(notebookID) }
    private var page: NotebookPage? {
        guard let book = notebook else { return nil }
        return book.pages.first(where: { $0.id == selectedPage }) ?? book.pages.first
    }

    var body: some View {
        exportScreen
        .alert(item:$gesture) { request in
            let erase = request.kind == .scratch
            return Alert(title:Text(erase ? "Erase \(request.targets.count) strokes?" : "Check the marked expression?"),
                message:Text("Keep the ink if this is part of your maths."),
                primaryButton:erase ? .destructive(Text("Erase")) { applyGesture(request) } : .default(Text("Check")) { applyGesture(request) },
                secondaryButton:.cancel(Text("Keep ink")))
        }
        .sheet(item:$sharePDF) { item in
            PDFActivity15(item:item).onDisappear { try? FileManager.default.removeItem(at:item.url) }
        }
        .sheet(isPresented: $calibrating) { Calibration15() }
        .alert("Couldn’t export PDF", isPresented: $exportError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your pages and try a different save location.")
        }
        .confirmationDialog("Delete this page?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete page", role: .destructive) {
                guard let id = page?.id else { return }
                store.deletePage(id, in: notebookID)
                selectedPage = store.notebook(notebookID)?.pages.first?.id
            }
        } message: { Text("This permanently removes the handwriting on this page.") }
    }

    private var exportScreen: some View {
        renameScreen
        .fileImporter(isPresented: $importingPDF, allowedContentTypes: [.pdf]) { result in
            guard case .success(let url) = result else { return }
            Task {
                do {
                    let pages = try await PDFImport15.pages(url)
                    selectedPage = store.appendImportedPages(pages, to: notebookID)
                } catch { pdfImportError = true }
            }
        }
        .alert("Could not import PDF", isPresented: $pdfImportError) { Button("OK", role: .cancel) {} } message: { Text("Choose a readable PDF with 1–100 pages.") }
        .fileExporter(isPresented: $showExporter, document: exported, contentType: .pdf,
                      defaultFilename: (notebook?.title ?? "MathInk").replacingOccurrences(of: "/", with: "-")) { result in
            exported = nil
            if case .failure = result { exportError = true }
        }
    }

    private var renameScreen: some View {
        editorScreen
        .alert("Rename page", isPresented: $isRenaming) {
            TextField("Page title", text: $pageName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let id = page?.id {
                    store.renamePage(id, in: notebookID, title: pageName)
                }
            }
        }
    }

    private var editorScreen: some View {
        workspaceView
        .toolbar(.hidden, for: .navigationBar)
        .alert("Recognition check", isPresented: $showModelReport) {
            Button("OK", role: .cancel) {}
        } message: { Text(modelReport) }
        .navigationBarBackButtonHidden(true)
        .onDisappear { pendingRecognition?.cancel(); store.saveNow() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { pendingRecognition?.cancel(); receipt = nil }
        }
        .fileImporter(isPresented: $importingRowNet, allowedContentTypes: [.folder]) { result in
            guard case .success(let folder) = result else { return }
            checkingModel = true
            Task<Void, Never> { @MainActor in
                if await RowNet.recover(from: folder) {
                    rowNetDisabled = false
                    needsRowNet = false
                    InkReader.clearCache()
                    recentScan = nil
                    attempted.removeAll()
                    modelReport = await PrototypeCheck.run()
                } else {
                    modelReport = "Could not load RowNet. Select the extracted folder containing MathInk.swiftpm and check free space."
                }
                checkingModel = false
                showModelReport = true
            }
        }
        .sheet(item: $viewingNote) { note in noteDetails(note) }
        .sheet(isPresented: $showLabSheet) {
            labPanel
        }
    }

    private func write(_ original: MathNote, row: InkRow?, page: NotebookPage, text: String?, automatic: Bool = false) {
        var note = original
        if let row, let canvas = controller.canvas {
            let zoom = max(0.1, canvas.zoomScale)
            var viewport = canvas.bounds
            let top = focus ? canvas.safeAreaInsets.top : canvas.topClearance
            let bottom = canvas.bottomClearance + (automatic ? 54 : 0)
            viewport.origin.y += top
            viewport.size.height = max(40, viewport.height - top - bottom)
            viewport = viewport.applying(CGAffineTransform(scaleX: 1 / zoom, y: 1 / zoom))
            let blocked = canvas.drawing.strokes.map { $0.renderBounds }
            note.placement = AnswerScript.placement(note, row: row, page: page,
                                                     obstacles: blocked, visible: viewport, sheet: canvas.sheetSize)
            if let answer = note.placement {
                let target = answer.frame.insetBy(dx: -10, dy: -12)
                if !automatic && !viewport.contains(target) {
                    var rect = target.applying(CGAffineTransform(scaleX: zoom, y: zoom))
                    rect.origin.y -= top
                    rect.size.height += top + bottom
                    canvas.scrollRectToVisible(rect, animated: !reduceMotion)
                }
            }
        }
        receipt = nil
        if automatic {
            store.insertNote(note, pageID: page.id, notebookID: notebookID)
            notesCollapsed = note.placement != nil
        } else {
            insert(note, into: page, transcript: text)
        }
    }

    // Limit the generic Task initializer to a single, explicitly typed call.
    // Each async stage checks the page again before changing any UI or ink.
    private func scheduleAnswer(_ data: Data, pageID: UUID) {
        pendingRecognition?.cancel()
        restoreDock?.cancel()
        receipt = nil
        writing = true
        restoreDock = Task<Void, Never> { @MainActor in
            await restoreWritingControls()
        }
        if data.isEmpty {
            attempted.removeAll()
            store.invalidateAutomaticNotes(keeping: [], pageID: pageID, notebookID: notebookID)
            return
        }
        // Even with automatic insertion disabled, edited ink invalidates
        // an old blue answer. Never touch manual notes in this pass.
        let hasAnswers = page?.mathNotes?.contains(where:{ $0.autoRevision != nil }) == true
        guard autoAnswers || hasAnswers else { return }
        pendingRecognition = Task<Void, Never> { @MainActor in
            await recognizeLatestAnswer(data, pageID: pageID)
        }
    }

    @MainActor
    private func restoreWritingControls() async {
        try? await Task.sleep(nanoseconds: 550_000_000)
        guard !Task.isCancelled else { return }
        writing = false
    }

    @MainActor
    private func pageForAnswer(_ id: UUID, drawing: Data) -> NotebookPage? {
        if Task.isCancelled { return nil }
        guard !reading, scenePhase == .active else { return nil }
        guard let current = page, current.id == id else { return nil }
        guard current.drawing == drawing else { return nil }
        return current
    }

    @MainActor
    private func recognizeLatestAnswer(_ data: Data, pageID: UUID) async {
        let pause: UInt64 = recognitionMode == "Precise" ? 650 : recognitionMode == "Fluid" ? 400 : 500
        try? await Task.sleep(nanoseconds: pause * 1_000_000)
        guard pageForAnswer(pageID, drawing: data) != nil else { return }
        let groupStart = ProcessInfo.processInfo.systemUptime
        guard let rows = await InkRow.load(data, automatic: true) else { return }
        let groupMS = (ProcessInfo.processInfo.systemUptime-groupStart)*1000
        guard pageForAnswer(pageID, drawing: data) != nil else { return }
        // Fingerprint each request together with the same preceding rows used
        // by the resolver. Unrelated strokes never mark the whole page dirty.
        let requests = rows.filter { $0.hasEqualsSuffix }.sorted { $0.latest > $1.latest }
        let queue = requests.map { ($0, $0.revision(in: rows)) }
        let live = Set(queue.map { $0.1 })
        store.invalidateAutomaticNotes(keeping: live, pageID: pageID, notebookID: notebookID)
        attempted.formIntersection(live)
        guard autoAnswers else { return }
        var newest: AutoReceipt?
        for (row, key) in queue {
            guard let current = pageForAnswer(pageID, drawing: data) else { return }
            if attempted.contains(key) { continue }
            let existing = (current.mathNotes ?? []).contains {
                $0.autoRevision == key || ($0.autoRevision == nil && $0.placement?.source == row.bounds)
            }
            if existing { continue }
            if newest == nil { receipt = AutoReceipt(pageID: pageID, title: "Reading ink…", noteID: nil) }
            let start = Date()
            var scan = await InkReader.contextual(row, rows: rows, useCache: true)
            guard autoAnswers, let refreshed = pageForAnswer(pageID, drawing: data) else { return }
            scan.log.insert(String(format:"Page grouping %.1f ms · pause %d ms",groupMS,Int(pause)),at:0)
            attempted.insert(key)
            if newest == nil { recentScan = ScanRecord(scan: scan, elapsed: Date().timeIntervalSince(start), latest: row.latest, revision: key) }
            finishAnswer(scan, row: row, current: refreshed, revision: key)
            if newest == nil { newest = receipt }
            else { receipt = newest }
            await Task.yield()
        }
        // Let users inspect a draft until they write, leave or choose a result.
        if receipt?.draft == nil { await clearReceipt(after: 5_000_000_000) }
    }

    @MainActor
    private func finishAnswer(_ scan: InkReading, row: InkRow, current: NotebookPage, revision: String) {
        let decision: AutoDecision = AutoDecision.evaluate(scan)
        switch decision {
        case .review(let message):
            let options = AnswerDraft.choices(for: scan, mode: recognitionMode)
            if !options.isEmpty {
                let pending = PendingAnswer(row: row, revision: revision, drawing: current.drawing, options: options)
                receipt = AutoReceipt(pageID: current.id, title: "Draft", noteID: nil, draft: pending)
                return
            }
            let preview = scan.best.split(separator: "\n").last.map(String.init) ?? ""
            let showReading = message.hasPrefix("Check ") && !message.contains("“") && !message.contains(preview) &&
                !preview.isEmpty && preview.count <= 16
            let title = recognitionMode != "Precise" && !preview.isEmpty && preview.count <= 40
                ? preview : (showReading ? preview + "  ·  " + message : message)
            receipt = AutoReceipt(pageID: current.id, title: title, noteID: nil)
        case .answer(let problem, let value):
            var note = MathNote(problem: problem, value: value)
            note.autoRevision = revision
            if let last = scan.best.split(separator: "\n").last {
                note.isolatedVariable = PageAlgebra.variable(String(last))
            }
            write(note, row: row, page: current, text: nil, automatic: true)
            let title: String = "\(problem) \(value)"
            receipt = AutoReceipt(pageID: current.id, title: title, noteID: note.id)
        }
    }

    @MainActor
    private func clearReceipt(after delay: UInt64) async {
        try? await Task.sleep(nanoseconds: delay)
        guard !Task.isCancelled else { return }
        receipt = nil
    }

    private func answerStatus(_ item: AutoReceipt, page: NotebookPage) -> some View {
        HStack(spacing: 8) {
            if let draft = item.draft {
                draftButtons(item, draft: draft)
            } else {
                receiptMessage(item, pageID: page.id)
            }
            if item.title != "Reading ink…" {
                Button(item.noteID == nil && item.draft == nil ? "Review" : "Edit") { openReview() }
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 46)
        .inkGlass(radius: 23)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func draftButtons(_ item: AutoReceipt, draft: PendingAnswer) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(draft.options.count == 1 ? "Draft · tap to insert" : "Drafts · tap one to insert")
                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(draft.options, id: \.expression) { option in
                        HStack(spacing: 0) {
                            Button {
                                acceptDraft(option, item: item)
                            } label: {
                                Text(option.display).font(.body.monospacedDigit())
                                    .padding(.leading, 14).padding(.trailing, 8).frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Insert draft " + option.display)
                            Divider().frame(height: 18)
                            digitMenu(option, item: item)
                        }
                        .background(Ink.accent.opacity(0.11), in: Capsule())
                    }
                }
            }
            .id(item.id)
        }
        .padding(.vertical, 7)
    }

    private func digitMenu(_ option: AnswerDraft, item: AutoReceipt) -> some View {
        Menu {
            ForEach(option.digitOffsets, id: \.self) { offset in
                Menu(option.marking(offset)) {
                    ForEach(0..<10, id: \.self) { digit in
                        Button(String(digit)) {
                            changeDigit(in: option, offset: offset, digit: digit, item: item)
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "pencil").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Change a digit in " + option.expression)
    }

    @MainActor
    private func changeDigit(in option: AnswerDraft, offset: Int, digit: Int, item: AutoReceipt) {
        guard receipt?.id == item.id, let previous = item.draft,
              previous.options.contains(option), let current = page, current.id == item.pageID,
              current.drawing == previous.drawing, recentScan?.revision == previous.revision else { return }
        guard let edited = option.changing(offset, to: digit) else {
            openReview()
            return
        }
        // Changing a digit updates the preview. It never confirms the result.
        pendingRecognition?.cancel()
        let others = previous.options.filter { $0 != option && $0 != edited }
        let draft = PendingAnswer(row: previous.row, revision: previous.revision,
                                  drawing: previous.drawing, options: [edited] + others)
        receipt = AutoReceipt(pageID: item.pageID, title: "Draft", noteID: nil, draft: draft)
    }

    @MainActor
    private func acceptDraft(_ option: AnswerDraft, item: AutoReceipt) {
        guard let draft = item.draft, receipt?.id == item.id,
              draft.options.contains(option), !reading, autoAnswers, scenePhase == .active,
              let current = page, current.id == item.pageID, current.drawing == draft.drawing,
              recentScan?.revision == draft.revision,
              !(current.mathNotes ?? []).contains(where: {
                  $0.autoRevision == draft.revision || $0.placement?.source == draft.row.bounds
              }) else { return }
        // Keep an accepted draft tied to its ink. Edits to the source must
        // invalidate the answer, just as they do for an automatic insertion.
        pendingRecognition?.cancel()
        var note = MathNote(problem: option.problem, value: option.value)
        note.autoRevision = draft.revision
        write(note, row: draft.row, page: current, text: nil, automatic: true)
        receipt = AutoReceipt(pageID: current.id, title: option.display, noteID: note.id)
        pendingRecognition = Task<Void, Never> { @MainActor in
            await clearReceipt(after: 5_000_000_000)
        }
    }

    @ViewBuilder
    private func receiptMessage(_ item: AutoReceipt, pageID: UUID) -> some View {
        if let id = item.noteID {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.accent)
            Text(item.title).font(.subheadline.monospacedDigit()).lineLimit(1)
            Button("Undo") { undoAnswer(id, pageID: pageID) }
        } else {
            if item.title == "Reading ink…" { ProgressView().controlSize(.small) }
            Text(item.title).font(.subheadline).lineLimit(1).minimumScaleFactor(0.75)
        }
    }

    private func undoAnswer(_ id: UUID, pageID: UUID) {
        store.removeNote(id, pageID: pageID, notebookID: notebookID)
        receipt = nil
    }

    private func openReview() {
        pendingRecognition?.cancel()
        palette = false
        receipt = nil
        reading = true
    }

    private func insert(_ note: MathNote, into page: NotebookPage, transcript: String? = nil) {
        store.insertNote(note, pageID: page.id, notebookID: notebookID, transcript: transcript)
        showLabSheet = false
        showLab = false
        palette = false
        notesCollapsed = note.placement != nil && !note.isCorrection
    }

    @ViewBuilder private var connectedLab: some View {
        if let current = page {
            MathLabView(seed: labSeed, onClose: {
                showLab = false
                showLabSheet = false
            }, onInsert: { note in insert(note, into: current) }, transcript16:current.transcript).id(current.id)
        }
    }

    private func notesBar(_ page: NotebookPage, notes: [MathNote]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { notesCollapsed.toggle() } label: {
                HStack {
                    Image(systemName: "checkmark.circle")
                    Text("Maths notes · \(notes.count)").font(.caption.weight(.semibold))
                    Spacer()
                    Image(systemName: notesCollapsed ? "chevron.down" : "chevron.up")
                }.padding(.vertical, 6).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if !notesCollapsed {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(notes) { note in
                            noteCard(note, page: page)
                        }
                    }
                }.id(notes.first?.id)
            }
        }
        .padding(.horizontal, 14).padding(.bottom, 6)
        .padding(.vertical, 6)
        .animation(motion, value: notesCollapsed)
    }

    private func noteCard(_ note: MathNote, page: NotebookPage) -> some View {
        let tint: Color = note.isCorrection ? .orange : Ink.accent
        return HStack(alignment: .top, spacing: 10) {
            Button { viewingNote = note } label: {
                VStack(alignment: .leading, spacing: 4) {
                    if let plot = note.plot(page.transcript) {
                        PlotSurface16(plot:plot).frame(height:84)
                    }
                    Text(note.plot(page.transcript)?.caption ?? note.problem).font(.caption).lineLimit(1)
                    Text(note.value).font(.headline.monospacedDigit()).foregroundStyle(tint)
                    if let why = note.explanation {
                        Text(why).font(.caption).lineLimit(2)
                    }
                }.frame(width: 208, alignment: .leading)
            }.buttonStyle(.plain)
            Menu {
                Button("View details") { viewingNote = note }
                if note.graph16 != nil {
                    Button("Duplicate graph") {
                        var copy = note; copy.id = UUID()
                        store.insertNote(copy,pageID:page.id,notebookID:notebookID)
                    }
                }
                Button("Copy answer") { UIPasteboard.general.string = note.value }
                Button("Remove from page", role: .destructive) {
                    store.removeNote(note.id, pageID: page.id, notebookID: notebookID)
                }
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
            }.accessibilityLabel("Maths note options")
        }
        .padding(10).background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
    }

    private func noteDetails(_ note: MathNote) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let plot = note.plot(page?.transcript),let current = page {
                        GraphStudio16(plot:plot,editing:true,transcript:current.transcript) { updated in
                            if let replacement = updated.note(id:note.id) {
                                store.insertNote(replacement,pageID:current.id,notebookID:notebookID)
                                viewingNote = nil
                            }
                        }
                    } else {
                    Text(note.problem).font(.system(.body, design: .monospaced))
                    if let detail = note.explanation { Text(detail) }
                    Text(note.value).font(.title.bold()).foregroundStyle(Ink.accent)
                    Button("Copy answer") { UIPasteboard.general.string = note.value }
                    }
                }.textSelection(.enabled).padding(22).frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(note.graph16 != nil ? "Graph" : note.isCorrection ? "Correction" : "Answer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { viewingNote = nil }
                }
            }
        }.presentationDetents([.medium, .large])
    }

    private var labPanel: some View {
        connectedLab.presentationDetents([.large]).presentationDragIndicator(.visible)
    }

    private var workspaceView: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 950
            if let book = notebook, let page = page {
                editorLayout(wide: wide, book: book, page: page)
            } else {
                ContentUnavailableView("Notebook unavailable", systemImage: "book.closed")
            }
        }
    }

    private func editorLayout(wide: Bool, book: Notebook, page: NotebookPage) -> some View {
        HStack(spacing: 0) {
            writingSurface(page)
                .background(Ink.paper)
                .ignoresSafeArea(.container, edges: [.top, .bottom])
                .overlay(alignment: .top) {
                    topControls(wide: wide, book: book, page: page)
                }
                .overlay(alignment: .bottom) { dock(page, book: book, wide: wide) }
                .overlay(alignment: .leading) {
                    if wide && showPages && !focus {
                        pagesSidebar(book: book, page: page)
                            .inkGlass(radius: 24)
                            .padding(.vertical, 76).padding(.leading, 12)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                }
            if wide && showLab {
                Divider()
                connectedLab.frame(width: 356)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background(Ink.paper.ignoresSafeArea())
        .animation(motion, value: showLab)
        .animation(motion, value: showPages)
        .animation(motion, value: focus)
        .onChange(of: wide) { _, isWide in
            if !isWide { showLab = false; showPages = false }
        }
    }

    private func topControls(wide: Bool, book: Notebook, page: NotebookPage) -> some View {
        VStack(spacing: 8) {
            if !focus {
                toolbar(wide: wide, book: book, page: page)
                if !notesCollapsed, let notes = page.mathNotes, !notes.isEmpty {
                    notesBar(page, notes: notes).frame(maxWidth: 720).inkGlass(radius: 22)
                }
            }
            if let message = store.storageMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.footnote).padding(12).inkGlass(radius: 18)
            }
        }
        .padding(.horizontal, 12).padding(.top, 8)
        .animation(motion, value: notesCollapsed)
    }

    private func writingSurface(_ page: NotebookPage) -> some View {
        PencilCanvas(page: page, tool: selectedTool, ink: activeColor, opacity: opacity,
                     ruler: ruler, onShortcut: shortcut, width: penWidth,
                     fingerDrawing: fingerDrawing, controller: controller, onGrow: { size in
            store.growPage(page.id, in: notebookID, to: size)
        }, onBegin: {
            pendingRecognition?.cancel()
            receipt = nil
        }) { data, size, appended in
            if appended, circle || underline || scratch, let canvas = controller.canvas, let stroke = canvas.drawing.strokes.last {
                let points = stroke.path.map { $0.location.applying(stroke.transform) }
                let boxes = canvas.drawing.strokes.dropLast().map { $0.renderBounds }
                if let (kind,ids) = Gesture15.detect(points,previous:boxes),
                   (kind == .circle && circle) || (kind == .underline && underline) || (kind == .scratch && scratch) {
                    gesture = PendingGesture15(kind:kind,targets:ids,pageID:page.id,data:data)
                }
            }
            store.updateDrawing(data, pageID: page.id, notebookID: notebookID, sheetSize: size)
            recentScan = nil
            // Same-count edits, erasing and undo can change a dependent result.
            scheduleAnswer(data, pageID: page.id)
        }
        .id(page.id)
        .accessibilityLabel("Handwriting canvas, " + page.title)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func applyGesture(_ request: PendingGesture15) {
        guard var page, page.id == request.pageID, let canvas = controller.canvas,
              canvas.drawing.dataRepresentation() == request.data else { return }
        let strokes = canvas.drawing.strokes
        let remove = request.kind == .scratch ? Set(request.targets) : Set<Int>()
        let retained = strokes.indices.dropLast().filter { !remove.contains($0) }.map { strokes[$0] }
        canvas.replaceUndoably(PKDrawing(strokes: retained))
        if request.kind != .scratch {
            page.drawing = PKDrawing(strokes:request.targets.map { strokes[$0] }).dataRepresentation()
            selectedInk = page
            openReview()
        }
    }

    private var activeColor: Color {
        get { selectedTool == .highlighter ? markerColor : ink }
    }

    private var colorBinding: Binding<Color> {
        Binding(get: { activeColor }, set: { value in
            if selectedTool == .highlighter { markerColor = value }
            else { ink = value }
        })
    }

    private var motion: Animation? {
        reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.82)
    }

    private func choose(_ tool: DrawingTool) {
        guard tool != selectedTool else { return }
        previousTool = selectedTool
        selectedTool = tool
    }

    private func shortcut(_ action: InkShortcut) {
        switch action {
        case .eraser:
            let erasing = selectedTool == .eraser || selectedTool == .pixel
            choose(erasing ? lastPen : .eraser)
        case .previous: choose(previousTool)
        case .palette: focus = false; palette.toggle()
        case .review: openReview()
        }
    }

    private var toolTray: some View {
        VStack(spacing: 9) {
            HStack {
                Text(selectedTool.label).font(.headline)
                Spacer()
                Button { ruler.toggle() } label: {
                    Label("Ruler", systemImage: "ruler")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(ruler ? Ink.accent : Color.secondary)
                }
                .accessibilityValue(ruler ? "On" : "Off")
                Button { palette = false } label: {
                    Image(systemName: "chevron.down.circle.fill").font(.title2)
                        .foregroundStyle(.secondary).frame(width: 44, height: 44)
                }.accessibilityLabel("Close tools")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(DrawingTool.allCases) { tool in toolButton(tool) }
                }
            }
            if selectedTool.isInk {
                Divider()
                swatches
                adjustments
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .inkGlass(radius: 26)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func toolButton(_ tool: DrawingTool) -> some View {
        let active = selectedTool == tool
        return Button { choose(tool) } label: {
            Image(systemName: tool.icon)
                .font(.system(size: 20, weight: .medium))
                .frame(width: 44, height: 44)
                .foregroundStyle(active ? Color.white : Color.primary)
                .background(active ? Ink.accent : Color.secondary.opacity(0.09),
                            in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tool.label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var swatches: some View {
        HStack(spacing: 3) {
            ColorPicker("Custom ink", selection: colorBinding, supportsOpacity: false)
                .labelsHidden().frame(width: 38)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(InkColor.allCases) { item in
                        let shade = Color(uiColor: item.color)
                        Button { colorBinding.wrappedValue = shade } label: {
                            Circle().fill(shade).frame(width: 23, height: 23)
                                .padding(4)
                                .overlay(Circle().stroke(activeColor == shade ? Ink.accent : Color.clear, lineWidth: 2))
                                .frame(width: 44, height: 44)
                        }.accessibilityLabel(item.rawValue + " ink")
                    }
                }
            }
        }
    }

    private var adjustments: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Width  \(penWidth, specifier: "%.1f")").font(.caption.monospacedDigit())
                Slider(value: $penWidth, in: 1...10, step: 0.5).accessibilityLabel("Ink width")
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Opacity  \(Int(opacity * 100))%").font(.caption.monospacedDigit())
                Slider(value: $opacity, in: 0.1...1, step: 0.05).accessibilityLabel("Ink opacity")
            }
            Capsule().fill(activeColor.opacity(opacity))
                .frame(width: 38, height: penWidth)
                .frame(width: 48, height: 42)
                .background(Ink.paper, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
        }
    }

    private func dock(_ page: NotebookPage, book: Notebook, wide: Bool) -> some View {
        dockSurface(page, book: book, wide: wide)
            .onChange(of: page.id) { _, _ in resetDockForPage() }
            .onChange(of: reading) { _, open in
                if open { cancelAutomaticRead() }
            }
            .onChange(of: autoAnswers) { _, enabled in
                cancelAutomaticRead()
                if enabled {
                    attempted.removeAll()
                    scheduleAnswer(page.drawing, pageID: page.id)
                }
            }
            .onDisappear { stopDock() }
            .onChange(of: selectedTool) { _, tool in
                if tool.isInk { lastPen = tool }
            }
            .sheet(isPresented: $reading, onDismiss: { finishReview(wide: wide) }) { reviewSheet(page) }
    }

    private func dockSurface(_ page: NotebookPage, book: Notebook, wide: Bool) -> some View {
        VStack(spacing: 10) {
            dockAccessory(page)
            dockButtons(page, book: book, wide: wide)
        }
        .frame(maxWidth: 544)
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .tint(Ink.accent)
        .animation(motion, value: receipt?.title)
        .animation(motion, value: palette)
        .animation(motion, value: selectedTool)
        .sensoryFeedback(.selection, trigger: selectedTool)
        .sensoryFeedback(.selection, trigger: palette)
    }

    @ViewBuilder
    private func dockAccessory(_ page: NotebookPage) -> some View {
        if palette {
            ViewThatFits(in: .vertical) {
                toolTray
                ScrollView { toolTray }.frame(maxHeight: 218)
            }
        } else if let item = receipt, item.pageID == page.id {
            answerStatus(item, page: page)
        }
    }

    private func dockButtons(_ page: NotebookPage, book: Notebook, wide: Bool) -> some View {
        let fade: Bool = writing && !palette
        let scale: CGFloat = fade && !reduceMotion ? 0.94 : 1.0
        let alpha: Double = fade ? 0.72 : 1.0
        return GlassGroup {
            HStack(spacing: 7) {
                if focus {
                    restoreControlsButton
                } else {
                    modeButtons(page, book: book, wide: wide)
                }
            }
            .frame(maxWidth: 336)
        }
        .scaleEffect(scale, anchor: .bottom)
        .opacity(alpha)
        .animation(motion, value: writing)
    }

    private var restoreControlsButton: some View {
        Button { focus = false } label: {
            headerIcon("arrow.down.right.and.arrow.up.left")
        }
        .buttonStyle(.plain)
        .inkGlass(radius: 24, interactive: true)
        .accessibilityLabel("Show notebook controls")
    }

    @ViewBuilder
    private func modeButtons(_ page: NotebookPage, book: Notebook, wide: Bool) -> some View {
        pagePicker(book: book, page: page)
            .inkGlass(radius: 28, interactive: true)
        dockItem("Write", selectedTool.icon, palette || (!showLab && !reading)) {
            palette.toggle()
        }
        dockItem("Check", "text.viewfinder", reading) { openReview() }
        dockItem("Lab", "function", wide && showLab) {
            palette = false
            if !showLab { labSeed = recentScan?.scan.approved ?? "" }
            if wide { showLab.toggle() } else { showLabSheet = true }
        }
    }

    private func finishReview(wide: Bool) {
        selectedInk = nil
        guard transferToLab else { return }
        transferToLab = false
        if wide { showLab = true } else { showLabSheet = true }
    }

    private func reviewSheet(_ page: NotebookPage) -> some View {
        HandwritingReview(page: selectedInk ?? page, recent: selectedInk == nil ? recentScan : nil, onLab: { value in
            labSeed = value
            transferToLab = true
        }, onSave: { text in
            store.saveTranscript(text, pageID: page.id, notebookID: notebookID)
        }, onInsert: { note, text, row in
            write(note, row: row, page: page, text: text)
        })
    }

    private func cancelAutomaticRead() {
        pendingRecognition?.cancel()
        receipt = nil
    }

    private func stopDock() {
        cancelAutomaticRead()
        restoreDock?.cancel()
        writing = false
    }

    private func resetDockForPage() {
        attempted.removeAll()
        stopDock()
        labSeed = ""
        transferToLab = false
        recentScan = nil
        notesCollapsed = true
        showPages = false
        palette = false
    }

    private func dockItem(_ name: String, _ symbol: String, _ active: Bool,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                Text(name).font(.caption2.weight(.semibold))
            }
            .foregroundStyle(active ? Color.white : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 49)
            .inkGlass(radius: 26, interactive: true, selected: active)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityLabel(name == "Write" ? "Write, " + selectedTool.label : name)
    }

    private func toolbar(wide: Bool, book: Notebook, page: NotebookPage) -> some View {
        GlassGroup {
            HStack(spacing: 8) {
                navigationControls(wide)
                Spacer(minLength: 0)
                titleControl(book, page)
                Spacer(minLength: 0)
                pageControls(book, page)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.primary)
        }
    }

    private func navigationControls(_ wide: Bool) -> some View {
        HStack(spacing: 0) {
            Button { dismiss() } label: { headerIcon("chevron.backward") }
                .accessibilityLabel("Back to notebooks")
            if wide {
                Button { showPages.toggle() } label: { headerIcon("sidebar.left") }
                    .accessibilityLabel("Toggle pages")
                    .foregroundStyle(showPages ? Ink.accent : Color.primary)
                Button { enterFocus() } label: { headerIcon("arrow.up.left.and.arrow.down.right") }
                    .accessibilityLabel("Focus on paper")
            }
        }
        .padding(.horizontal, 3)
        .inkGlass(radius: 25, interactive: true)
    }

    private func titleControl(_ book: Notebook, _ page: NotebookPage) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Text(book.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Image(systemName: "chevron.forward").font(.caption2).foregroundStyle(.secondary)
                Text(page.title).font(.subheadline).lineLimit(1)
            }
            Text(page.title).font(.subheadline.weight(.medium)).lineLimit(1)
            Text(pageCount(book, page)).font(.caption.monospacedDigit()).lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .inkGlass(radius: 24)
        .layoutPriority(-1)
    }

    private func pageControls(_ book: Notebook, _ page: NotebookPage) -> some View {
        HStack(spacing: 0) {
            Button { controller.undo() } label: { headerIcon("arrow.uturn.backward") }
                .accessibilityLabel("Undo stroke")
            Button { controller.redo() } label: { headerIcon("arrow.uturn.forward") }
                .accessibilityLabel("Redo stroke")
            pageOptions(book: book, page: page)
        }
        .padding(.horizontal, 3)
        .inkGlass(radius: 25, interactive: true)
    }

    private func headerIcon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 17, weight: .medium))
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }

    private func enterFocus() {
        palette = false
        showPages = false
        showLab = false
        notesCollapsed = true
        focus = true
    }

    private func pageOptions(book: Notebook, page: NotebookPage) -> some View {
        Menu {
            Button { enterFocus() } label: { Label("Focus on paper", systemImage: "arrow.up.left.and.arrow.down.right") }
            if page.pdfBackground == nil { Button { store.extendPage(page.id, in: notebookID) } label: { Label("Extend canvas downward", systemImage: "arrow.down.to.line") } }
            Button { importingPDF = true } label: { Label("Import PDF pages", systemImage: "doc.badge.plus") }
            Button { controller.canvas?.fitWidth() } label: { Label("Fit page width", systemImage: "arrow.left.and.right") }
            Divider()
            Button {
                pageName = page.title
                isRenaming = true
            } label: { Label("Rename page", systemImage: "pencil") }
            Button {
                selectedPage = store.duplicatePage(page.id, in: notebookID)
            } label: { Label("Duplicate page", systemImage: "doc.on.doc") }
            Button {
                do {
                    exported = try NotebookPDF.render(book)
                    showExporter = true
                } catch {
                    exportError = true
                }
            } label: { Label("Export notebook as PDF", systemImage: "square.and.arrow.up") }
            Button {
                do {
                    let pdf = try NotebookPDF.render(book)
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("MathLink-"+UUID().uuidString+".pdf")
                    try pdf.bytes.write(to:url,options:.atomic)
                    sharePDF = SharePDF15(url:url)
                } catch { exportError = true }
            } label: { Label("Share notebook PDF",systemImage:"square.and.arrow.up") }
            Button {
                var single = book
                single.pages = [page]
                do { exported = try NotebookPDF.render(single); showExporter = true }
                catch { exportError = true }
            } label: { Label("Export this page as PDF",systemImage:"doc") }
            Divider()
            ForEach(PaperStyle.allCases) { style in
                Button {
                    store.updatePaper(style, pageID: page.id, notebookID: notebookID)
                } label: {
                    Label(style.rawValue, systemImage: page.paper == style ? "checkmark" : style.symbol)
                }
            }
            Divider()
            if let notes = page.mathNotes, !notes.isEmpty {
                Button(notesCollapsed ? "Show maths notes" : "Hide maths notes") { notesCollapsed.toggle() }
            }
            Menu("Pencil gestures") {
                Toggle("Circle to check",isOn:$circle)
                Toggle("Underline to check",isOn:$underline)
                Toggle("Scratch to erase",isOn:$scratch)
            }
            Toggle("Pencil Pro squeeze opens Check", isOn: $squeezeReview)
            Toggle("Auto-expand paper while scrolling", isOn: $autoGrow)
            Button("My handwriting", systemImage: "pencil.and.outline") { calibrating = true }
            Toggle("Check Auto digits with Visual17",isOn:Binding(get:{ !skipVerifier },set:{ skipVerifier = !$0; InkReader.clearCache(); attempted.removeAll() }))
            Toggle("Sequence18 drafts",isOn:Binding(get:{ !skipReader },set:{ skipReader = !$0 }))
            Toggle("Experimental layout suggestions",isOn:Binding(get:{ !skipLayout },set:{ skipLayout = !$0 }))
            Toggle("Learn from confirmed insertions", isOn: $learnOnInsert)
            Toggle("Auto-solve after =", isOn: $autoAnswers)
            Toggle("Full equations", isOn: Binding(get: {
                !equation8Disabled && !glyph7Disabled && !compactDisabled
            }, set: { enabled in
                equation8Disabled = !enabled
                if enabled { glyph7Disabled = false; compactDisabled = false }
                cancelAutomaticRead()
                InkReader.clearCache()
                recentScan = nil
                attempted.removeAll()
            }))
            if !equation8Disabled && !glyph7Disabled && !compactDisabled {
                Toggle("Use previous equation model", isOn: Binding(get: {
                    usePreviousEquationModel
                }, set: { enabled in
                    cancelAutomaticRead()
                    usePreviousEquationModel = enabled
                    InkReader.clearCache()
                    recentScan = nil
                    receipt = nil
                    attempted.removeAll()
                }))
            }
            Toggle("Handwriting CNN (P7)", isOn: Binding(get: { !glyph7Disabled && !compactDisabled }, set: { enabled in
                glyph7Disabled = !enabled
                if enabled { compactDisabled = false }
                cancelAutomaticRead()
                InkReader.clearCache()
                recentScan = nil
                attempted.removeAll()
            }))
            Toggle("Stroke layout and compact model", isOn: Binding(get: { !compactDisabled }, set: { enabled in
                compactDisabled = !enabled
                cancelAutomaticRead()
                InkReader.clearCache()
                recentScan = nil
                attempted.removeAll()
            }))
            Toggle("RowNet 102M v5", isOn: Binding(get: { !rowNetDisabled }, set: { enabled in
                rowNetDisabled = !enabled
                InkReader.clearCache()
                cancelAutomaticRead()
                recentScan = nil
                attempted.removeAll()
            }))
            Button {
                checkingModel = true
                Task<Void, Never> { @MainActor in
                    modelReport = await PrototypeCheck.run()
                    needsRowNet = RowNet.shared == nil
                    checkingModel = false
                    showModelReport = true
                }
            } label: {
                Label(checkingModel ? "Checking…" : "Run recognition check", systemImage: "checkmark.circle")
            }.disabled(checkingModel)
            Button {
                modelReport = PrototypeCheck.credits
                showModelReport = true
            } label: {
                Label("Training data credits", systemImage: "info.circle")
            }.disabled(checkingModel)
            if needsRowNet {
                Button { importingRowNet = true } label: {
                    Label("Load RowNet from folder", systemImage: "folder")
                }.disabled(checkingModel)
            }
            Toggle("Show ruler", isOn: $ruler)
            Toggle("Draw with finger", isOn: $fingerDrawing)
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Delete page", systemImage: "trash")
            }.disabled(book.pages.count <= 1)
        } label: { headerIcon("ellipsis") }
        .accessibilityLabel("Page options")
    }

    private func pagePicker(book: Notebook, page: NotebookPage) -> some View {
        Menu {
            ForEach(book.pages) { item in
                Button {
                    store.saveNow()
                    selectedPage = item.id; showPages = false
                } label: {
                    Label(item.title, systemImage: item.id == page.id ? "checkmark" : "doc")
                }
            }
            Divider()
            Button { addPage() } label: { Label("Add page", systemImage: "plus") }
            Toggle("Ruler", isOn: $ruler)
            Toggle("Finger drawing", isOn: $fingerDrawing)
        } label: {
            Image(systemName: "square.on.square").frame(width: 49, height: 49)
                .font(.subheadline.weight(.medium))
        }
        .accessibilityLabel("Pages and drawing settings")
    }

    private func pageCount(_ book: Notebook, _ page: NotebookPage) -> String {
        let index: Int = book.pages.firstIndex(where: { $0.id == page.id }) ?? 0
        return "\(index + 1) / \(book.pages.count)"
    }

    private func pagesSidebar(book: Notebook, page: NotebookPage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Pages").font(.subheadline.weight(.semibold))
                Spacer()
                Button { addPage() } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add page")
            }
            .padding(.horizontal, 12).padding(.top, 16)
            ScrollView {
                VStack(spacing: 7) {
                    ForEach(book.pages) { item in
                        pageRow(item, page: page)
                    }
                }.padding(.horizontal, 7)
            }
        }
        .padding(.bottom, 8).frame(width: 192)
    }

    private func pageRow(_ item: NotebookPage, page: NotebookPage) -> some View {
        Button {
            store.saveNow(); selectedPage = item.id; showPages = false
        } label: {
            HStack(spacing: 9) {
                Image(systemName: item.paper.symbol)
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(Ink.accent)
                    .frame(width: 44, height: 44)
                    .background(Ink.paper, in: RoundedRectangle(cornerRadius: 5))
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(item.paper.rawValue).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(7)
            .background(page.id == item.id ? Ink.accent.opacity(0.12) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }

    private func addPage() {
        store.saveNow()
        if let id = store.addPage(to: notebookID) { selectedPage = id }
    }
}

private struct NotebookPDF: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }
    let bytes: Data

    init(bytes: Data) { self.bytes = bytes }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        bytes = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }

    @MainActor
    static func render(_ notebook: Notebook) throws -> NotebookPDF {
        let sheet = CGRect(x: 0, y: 0, width: 612, height: 842)
        let frame = CGRect(x: 24, y: 46, width: 564, height: 772)
        let renderer = UIGraphicsPDFRenderer(bounds: sheet)
        var failed = false
        let bytes = renderer.pdfData { pdf in
            for (index, page) in notebook.pages.enumerated() {
                autoreleasepool {
                    do {
                        try drawPage(page, index: index, title: notebook.title, pdf: pdf, frame: frame)
                    } catch { failed = true }
                }
                if failed { break }
            }
        }
        guard !failed, !bytes.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return NotebookPDF(bytes: bytes)
    }
    @MainActor
    private static func drawPage(_ page: NotebookPage, index: Int, title bookTitle: String,
                                 pdf: UIGraphicsPDFRendererContext, frame: CGRect) throws {
        let drawing: PKDrawing
        if page.drawing.isEmpty {
            drawing = PKDrawing()
        } else {
            drawing = try PKDrawing(data: page.drawing)
        }
        // Include handwriting beyond the default canvas without clipping it.
        var area = CGRect(origin: .zero, size: page.sheetSize ?? SheetGeometry.standard)
        if !drawing.strokes.isEmpty {
            area = area.union(drawing.bounds.insetBy(dx: -10, dy: -10))
        }
        let inline = (page.mathNotes ?? []).compactMap { $0.placement }
        for item in inline { area = area.union(item.frame.insetBy(dx: -8, dy: -8)) }
        let notes = (page.mathNotes ?? []).filter { $0.placement == nil || $0.isCorrection }
        guard area.height.isFinite, area.width.isFinite,area.height > 0,area.width > 0,
              area.height/1600 < CGFloat(Int.max) else { throw CocoaError(.fileReadCorruptFile) }
        let tiles = page.pdfBackground == nil ? max(1,Int(ceil(area.height/1600))) : 1
        let full = area
        for tile in 0..<tiles {
        area = CGRect(x:full.minX,y:full.minY+CGFloat(tile)*full.height/CGFloat(tiles),width:full.width,height:full.height/CGFloat(tiles))
        pdf.beginPage()
        let title = "\(index + 1)   /   \(bookTitle)   ·   \(page.title)"
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        (title as NSString).draw(in: CGRect(x: 24, y: 18, width: 564, height: 20),
                                 withAttributes: [.font: UIFont.systemFont(ofSize: 13, weight: .medium),
                                                  .foregroundColor: UIColor.darkGray,
                                                  .paragraphStyle: paragraph])
        var paperFrame = frame
        if !notes.isEmpty && tile == tiles-1 { paperFrame.size.height -= 150 }
        let scale = min(paperFrame.width / area.width, paperFrame.height / area.height)
        let cg = pdf.cgContext
        cg.saveGState()
        cg.translateBy(x: paperFrame.midX - scale * area.midX, y: paperFrame.midY - scale * area.midY)
        cg.scaleBy(x: scale, y: scale)
        cg.clip(to:area)
        PaperTexture.color(for: page.paper).setFill()
        cg.fill(area)
        if let original = page.pdfOriginal, let provider = CGDataProvider(data:original as CFData),
           let doc = CGPDFDocument(provider), let source = doc.page(at:1) {
            let box = CGRect(origin:.zero,size:page.sheetSize ?? SheetGeometry.standard)
            cg.saveGState()
            cg.translateBy(x:0,y:box.height)
            cg.scaleBy(x:1,y:-1)
            cg.concatenate(source.getDrawingTransform(.mediaBox,rect:box,rotate:0,preserveAspectRatio:true))
            cg.drawPDFPage(source)
            cg.restoreGState()
        } else if let data = page.pdfBackground, let image = UIImage(data:data) {
            image.draw(in:CGRect(origin:.zero,size:page.pdfOriginal == nil ? SheetGeometry.standard : (page.sheetSize ?? SheetGeometry.standard)))
        }
        if !drawing.strokes.isEmpty {
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                drawing.image(from: area, scale: 3 * scale).draw(in: area)
            }
        }
        AnswerScript.color.setStroke()
        for item in inline { AnswerScript.path(item).stroke() }
        cg.restoreGState()
        if !notes.isEmpty && tile == tiles-1 {
            drawNotes(notes, title: title, frame: frame, pdf: pdf, transcript:page.transcript)
        }
        }
    }

    @MainActor private static func drawNotes(_ notes: [MathNote], title: String,
                                             frame: CGRect, pdf: UIGraphicsPDFRendererContext, transcript:String?) {
        var y = frame.maxY - 140
        let textStyle = NSMutableParagraphStyle()
        textStyle.lineBreakMode = .byCharWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 12),
            .foregroundColor: UIColor.black, .paragraphStyle: textStyle
        ]
        let heading: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 13), .foregroundColor: UIColor.darkGray
        ]
        let options: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let maxSize = CGSize(width: frame.width - 24, height: 700)
        for note in notes {
            var contents = (note.plot(transcript)?.caption ?? note.problem) + "\n" + note.value
            if let explanation = note.explanation { contents += "\n" + explanation }
            let label = contents as NSString
            let bounds = label.boundingRect(with: maxSize, options: options, attributes: attributes, context: nil)
            let plot = note.plot(transcript)
            let height = ceil(bounds.height) + 24 + (plot == nil ? 0 : 250)
            if y + height > frame.maxY {
                pdf.beginPage()
                (title as NSString).draw(in: CGRect(x: frame.minX, y: 18, width: frame.width, height: 22),
                                        withAttributes: heading)
                y = frame.minY
            }
            let rect = CGRect(x: frame.minX, y: y, width: frame.width, height: height)
            let shade = note.isCorrection ? UIColor.orange : UIColor.blue
            shade.withAlphaComponent(0.07).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: 10).fill()
            label.draw(with: rect.insetBy(dx: 12, dy: 10), options: options, attributes: attributes, context: nil)
            if let plot {
                let display = PlotSurface16(plot:plot).frame(width:rect.width-24,height:240).environment(\.colorScheme,.light)
                let renderer = ImageRenderer(content:display)
                renderer.scale = 2
                renderer.uiImage?.draw(in:CGRect(x:rect.minX+12,y:rect.maxY-250,width:rect.width-24,height:240))
            }
            y += height + 8
        }
    }
}

// Keep each control on one glass surface. Adjacent capsules share a renderer.
struct GlassGroup<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    @ViewBuilder var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 5) { content }
        } else { content }
        #else
        content
        #endif
    }
}

extension View {
    @ViewBuilder func inkGlass(radius: CGFloat, interactive: Bool = false, selected: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(selected ? Ink.accent : nil).interactive(interactive), in: shape)
        } else {
            self.inkMaterial(shape, selected: selected)
        }
        #else
        self.inkMaterial(shape, selected: selected)
        #endif
    }

    private func inkMaterial(_ shape: RoundedRectangle, selected: Bool) -> some View {
        self.background(selected ? Ink.accent : Color.clear, in: shape)
            .background(.regularMaterial, in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.65).allowsHitTesting(false))
            .shadow(color: .black.opacity(0.13), radius: 10, y: 4)
    }
}

// MARK: - Local line recognition
struct InkRow {
    var strokes: [PKStroke]
    var bounds: CGRect
    var latest: Int

    static func track(_ stroke: PKStroke) -> CGRect {
        // Pen padding and brush shadows can make a tiny exponent look full-size.
        var box = CGRect.null
        for point in stroke.path {
            let p = point.location.applying(stroke.transform)
            box = box.union(CGRect(x: p.x - 0.5, y: p.y - 0.5, width: 1, height: 1))
        }
        return box.isNull ? stroke.renderBounds : box
    }

    let tracks: [CGRect]
    let fingerprint: String

    // Stable local cache key for transformed coordinates, independent of
    // drawing array offsets and zoom. No handwriting leaves this device.
    private static func fingerprintOf(_ ink: [PKStroke]) -> String {
        var hash: UInt64 = 14695981039346656037
        func add(_ value: UInt64) { hash = (hash ^ value) &* 1099511628211 }
        for stroke in ink {
            add(UInt64(stroke.path.count))
            for point in stroke.path {
                let p = point.location.applying(stroke.transform)
                add(Double((p.x * 64).rounded()).bitPattern)
                add(Double((p.y * 64).rounded()).bitPattern)
            }
        }
        return String(hash, radix: 16)
    }

    func preceding(in rows: [InkRow]) -> [InkRow] {
        Array(rows.filter { SpatialInk.nearbyDefinition($0.bounds, bounds) }.suffix(5))
    }

    func revision(in rows: [InkRow]) -> String {
        ([fingerprint] + preceding(in: rows).map { $0.fingerprint }).joined(separator: "/")
    }

    // Recognition never reads generated answers, highlights or the grid.
    static func group(_ drawing: PKDrawing) -> [InkRow] {
        var strokes: [PKStroke] = []
        var tracks: [CGRect] = []
        var originalIndices: [Int] = []
        for (index, stroke) in drawing.strokes.enumerated() {
            if stroke.renderBounds.isEmpty || stroke.ink.inkType == .marker { continue }
            strokes.append(stroke)
            tracks.append(track(stroke))
            originalIndices.append(index)
        }

        var rows: [InkRow] = []
        for cluster in SpatialInk.rows(tracks) {
            if Task.isCancelled { return [] }
            guard let last = cluster.last else { continue }
            var bounds = CGRect.null
            var rowInk: [PKStroke] = []
            var rowTracks: [CGRect] = []
            for index in cluster {
                let stroke = strokes[index]
                bounds = bounds.union(stroke.renderBounds)
                rowInk.append(stroke)
                rowTracks.append(tracks[index])
            }
            let latest: Int = cluster.map { originalIndices[$0] }.max() ?? originalIndices[last]
            let row = InkRow(strokes: rowInk, bounds: bounds, latest: latest, tracks: rowTracks, fingerprint: fingerprintOf(rowInk))
            rows.append(row)
        }
        rows.sort { left, right in left.bounds.midY < right.bounds.midY }
        return rows
    }

    static func load(_ data: Data, automatic: Bool) async -> [InkRow]? {
        let worker = Task.detached(priority: .userInitiated) { () -> [InkRow]? in
            guard !data.isEmpty, let drawing = try? PKDrawing(data: data) else { return nil }
            return group(drawing)
        }
        return await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
    }

    var equalsSuffix: Set<Int> { SpatialInk.trailingEqualsIndices(tracks) }
    var hasEqualsSuffix: Bool { !equalsSuffix.isEmpty }
    var input: [PKStroke] {
        let skip = equalsSuffix
        return strokes.indices.filter { !skip.contains($0) }.map { strokes[$0] }
    }
    var inputTracks: [CGRect] {
        let skip = equalsSuffix
        return tracks.indices.filter { !skip.contains($0) }.map { tracks[$0] }
    }
}

private enum InkReader {
    @MainActor static func snapshot(_ drawing: PKDrawing, contrast: Bool) -> Data? {
        guard !drawing.strokes.isEmpty else { return nil }
        let margin = max(8, min(28, drawing.bounds.height * 0.28))
        let rect = drawing.bounds.insetBy(dx: -margin, dy: -margin)
        guard rect.width.isFinite, rect.height.isFinite else { return nil }
        let scale = min(10, min(3000 / rect.width, 1400 / rect.height))
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = scale
        let renderer = UIGraphicsImageRenderer(size: rect.size, format: format)
        var png: Data?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            png = renderer.pngData { output in
                let box = CGRect(origin: .zero, size: rect.size)
                UIColor.white.setFill()
                output.cgContext.fill(box)
                let image = drawing.image(from: rect, scale: scale)
                if contrast {
                    image.withTintColor(.black, renderingMode: .alwaysOriginal).draw(in: box)
                } else { image.draw(in: box) }
            }
        }
        return png
    }

    nonisolated static func vision(_ png: Data) throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.003
        try VNImageRequestHandler(data: png, options: [:]).perform([request])
        var blocks: [VNRecognizedTextObservation] = request.results ?? []
        blocks.sort { lhs, rhs in lhs.boundingBox.minX < rhs.boundingBox.minX }
        var pieces: [[String]] = []
        for block in blocks {
            let strings: [String] = block.topCandidates(4).map { $0.string }
            if !strings.isEmpty { pieces.append(strings) }
        }
        guard !pieces.isEmpty else { return [] }
        var base = pieces.map { $0[0] }
        var choices = [base.joined(separator: " ")]
        for i in pieces.indices.prefix(12) {
            for alternate in pieces[i].dropFirst() {
                base[i] = alternate
                choices.append(base.joined(separator: " "))
            }
            base[i] = pieces[i][0]
        }
        return choices
    }

    @MainActor private static func sample(_ input: PKDrawing, full: Bool) async -> InkSample {
        var sample = InkSample()
        guard !Task.isCancelled, !input.strokes.isEmpty else { return sample }
        #if compiler(>=6.4)
        if #available(iOS 27.0, *),
           let language = PKStrokeRecognizer.supportedLanguages.first(where: { $0.languageCode?.identifier == "en" }) {
            let reader = PKStrokeRecognizer(preferredLanguages: [language])
            await reader.updateDrawing(input)
            if let text = await reader.recognizedText(strokeIDs: nil), !text.isEmpty {
                sample.heads.append(text)
            }
        }
        #endif
        for dark in [true, false] {
            if !dark && !full && !sample.heads.isEmpty { break }
            guard !Task.isCancelled, let png = snapshot(input, contrast: dark) else { break }
            let worker = Task.detached(priority: .userInitiated) {
                guard !Task.isCancelled else { return [String]() }
                return (try? InkReader.vision(png)) ?? []
            }
            let results = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
            guard !Task.isCancelled else { break }
            if let first = results.first { sample.heads.append(first) }
            sample.alternatives.append(contentsOf: results.dropFirst())
        }
        return sample
    }

    // Local bounded cache of raw line readings: context is attached only
    // after retrieval, and the manual Scan Again path never uses it.
    @MainActor private static var lineCache: [String: InkReading] = [:]
    @MainActor static func clearCache() { lineCache.removeAll() }
    @MainActor static func choices(_ row: InkRow, useCache: Bool = false) async -> InkReading {
        let mode = Glyph7.enabled ? (EquationNet.enabled ? "/" + EquationNet.version : "/p7") : "/p6"
        let key = row.fingerprint + (UserDefaults.standard.bool(forKey: "mathlink.rowNetDisabled") ? "/off" : "/on")
            + (UserDefaults.standard.bool(forKey: "mathlink.compactDisabled") ? "/legacy" : mode)
            + "/" + (UserDefaults.standard.string(forKey: "mathlink.recognitionMode") ?? "Balanced")
        if useCache, var cached = lineCache[key] {
            cached.log.append("Cached line · timings from first read")
            return cached
        }
        let strokes = row.input
        let boxes = row.inputTracks
        var paths: [[CGPoint]] = []
        for stroke in strokes {
            let transform = stroke.transform
            let path: [CGPoint] = stroke.path.map { $0.location.applying(transform) }
            paths.append(path)
        }
        let recognizer = InkRecognition(boxes: boxes, paths: paths, trailingEquals: row.hasEqualsSuffix)
        let result = await recognizer.read { indices in
            guard !Task.isCancelled else { return InkSample() }
            let drawing = PKDrawing(strokes: indices.map { strokes[$0] })
            return await sample(drawing, full: indices.count == strokes.count)
        }
        if useCache && !Task.isCancelled {
            if lineCache.count >= 64 { lineCache.removeAll(keepingCapacity: true) }
            lineCache[key] = result
        }
        return result
    }

    @MainActor static func contextual(_ row: InkRow, rows: [InkRow], useCache: Bool = false) async -> InkReading {
        var reading = await choices(row, useCache: useCache)
        var preceding = row.preceding(in: rows)
        if ["dx", "dx="].contains(reading.best), let upper = preceding.last,
           row.bounds.minY - upper.bounds.maxY < max(row.bounds.height, upper.bounds.height) {
            let top = await choices(upper, useCache: useCache)
            if top.approved == "dy" {
                reading.promote("dy/" + reading.best)
                preceding.removeLast()
            }
        }
        guard let request = reading.approved, !Task.isCancelled else { return reading }
        if let name = PageAlgebra.variable(request) {
            for above in preceding.reversed().prefix(4) {
                guard !Task.isCancelled else { return reading }
                // A second equation with a visible equals sign blocks any
                // attempt to fall back to an older, unrelated definition.
                guard !above.hasEqualsSuffix, !SpatialInk.equalsPairs(above.tracks).isEmpty else { continue }
                let previous = await choices(above, useCache: useCache)
                guard !Task.isCancelled else { return reading }
                reading.attachEquation(previous)
                return reading
            }
            reading.hint = "Write an equation in " + name + " above"
            return reading
        }
        let usesY = request.contains("y") && !Calculus.needsDefinition(request) &&
            !request.contains("∫") && !request.contains("d") && !request.contains("x")
        if InkBinding.request(request) || usesY {
            for above in preceding.reversed().prefix(4) {
                guard !Task.isCancelled else { return reading }
                guard !above.hasEqualsSuffix, !SpatialInk.equalsPairs(above.tracks).isEmpty else { continue }
                let previous = await choices(above, useCache: useCache)
                if let source = previous.approved {
                    if usesY, PageAlgebra.substitution(source, request) != nil {
                        reading.promote(source + "\n" + request)
                        return reading
                    }
                    if !usesY, InkBinding.value(source) != nil {
                        reading.attach(previous)
                        return reading
                    }
                }
                break
            }
            if usesY { reading.hint = "Give y a value above or finish the equation" }
            return reading
        }
        guard Calculus.needsDefinition(request) else { return reading }
        for previous in preceding.reversed() where !previous.hasEqualsSuffix {
            guard !Task.isCancelled else { return reading }
            let source = await choices(previous, useCache: useCache)
            if InkCandidates.isDefinition(source.best) || !SpatialInk.equalsPairs(previous.tracks).isEmpty {
                if request.hasPrefix("f") && !source.best.hasPrefix("f(x)=") {
                    reading.hint = "Check the definition of f(x) above"
                    return reading
                }
                reading.attach(source)
                return reading
            }
        }
        reading.hint = "Write y = … or f(x) = … above this line"
        return reading
    }
}

private struct ScanRecord {
    let scan: InkReading
    let elapsed: TimeInterval
    let latest: Int
    let revision: String
}

private struct PendingAnswer {
    let row: InkRow
    let revision: String
    let drawing: Data
    let options: [AnswerDraft]
}

private struct AutoReceipt {
    let id = UUID()
    let pageID: UUID
    let title: String
    let noteID: UUID?
    var draft: PendingAnswer? = nil
}

private struct HandwritingReview: View {
    let page: NotebookPage
    let recent: ScanRecord?
    let onLab: (String) -> Void
    let onSave: (String) -> Void
    let onInsert: (MathNote, String, InkRow?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var busy = false
    @State private var hint: String?
    @State private var unconfirmed: String?
    @FocusState private var editing: Bool
    @State private var image: UIImage?
    @State private var rows: [InkRow] = []
    @State private var selected = -1
    @State private var alternatives: [String] = []
    @State private var drafts: [Int: String] = [:]
    @State private var didStart = false
    @State private var confirmScan = false
    @State private var diagnostics = ""
    @State private var usedRecent = false
    @State private var calculus: CalculusAction = .automatic
    @State private var worksheetMode = false
    @State private var trainingExport: InkTrainingDocument?
    @State private var showTrainingExport = false
    @State private var trainingExportError = false

    @State private var advanced17 = false
    @State private var personalMessage = ""

    private var appliedAction: CalculusAction {
        CalculusAction.available(text) ? calculus : .automatic
    }

    private var answer: MathReport? {
        guard !busy, !text.isEmpty, text != unconfirmed, !text.contains("?") else { return nil }
        return worksheetMode ? Worksheet9.review(text) : InkMathReview.review(appliedAction.expression(text))
    }

    private var reviewBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                scope
                preview
                if !busy {
                    transcription
                    if let result = answer {
                        if worksheetMode { Text(result.detail).font(.body).textSelection(.enabled) }
                        else { feedback(result) }
                    }
                    actions
                    detailsPanel
                    if !personalMessage.isEmpty { Text(personalMessage).font(.caption).foregroundStyle(.secondary) }
                }
            }
            .padding(18).frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder private var detailsPanel: some View {
        if !diagnostics.isEmpty {
            DisclosureGroup("Recognition details") {
                Text(diagnostics).font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                Button("Copy details") { UIPasteboard.general.string = diagnostics }
            }.font(.footnote)
        }
    }

    var body: some View {
        NavigationStack {
            reviewBody
                .navigationTitle("Check handwriting")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { onSave(text); dismiss() }.disabled(busy || text.isEmpty || text == unconfirmed || text.contains("?"))
                    }
                }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented:$advanced17) {
            NavigationStack {
                ScrollView {
                    Advanced17(seed:text) { note in
                        advanced17 = false
                        onInsert(note,text,nil)
                        dismiss()
                    }.padding()
                }.navigationTitle("Advanced maths")
                .toolbar { Button("Close") { advanced17 = false } }
            }
        }
        .fileExporter(isPresented: $showTrainingExport, document: trainingExport, contentType: .json,
                      defaultFilename: "MathLink-labeled-ink") { result in
            trainingExport = nil
            if case .failure = result { trainingExportError = true }
        }
        .alert("Could not export sample", isPresented: $trainingExportError) {
            Button("OK", role: .cancel) {}
        }
        .task {
            guard !didStart else { return }
            didStart = true
            rows = await InkRow.load(page.drawing, automatic: false) ?? []
            if let recent, let index = rows.firstIndex(where:{ $0.latest == recent.latest && $0.revision(in:rows) == recent.revision }) {
                selected = index
            } else { selected = rows.indices.max(by: { rows[$0].latest < rows[$1].latest }) ?? -1 }
            await scan()
        }
        .confirmationDialog("Replace your edits with a fresh scan?", isPresented: $confirmScan) {
            Button("Scan again") {
                drafts[selected] = nil
                usedRecent = true
                Task { await scan() }
            }
        }
    }

    private func feedback(_ result: MathReport) -> some View {
        MathReportPanel(report: result, saveAsNote: appliedAction != .automatic) { note in
            let index = selected >= 0 ? selected : (result.issueLine ?? rows.count) - 1
            let anchor = rows.indices.contains(index) ? rows[index] : nil
            // An explicit operation on y = … belongs in a labelled note.
            // Appending its result to that definition would assert a false equality.
            if UserDefaults.standard.bool(forKey: "mathlink.learnOnInsert15"), let anchor, selected >= 0,
               !text.isEmpty, text != unconfirmed, !text.contains("?"), !text.contains("\n") {
                let ink = personalStrokes(anchor), label = text
                Task { _ = try? await InkVault.shared.learn(label, ink) }
            }
            onInsert(note, text, appliedAction == .automatic ? anchor : nil)
            dismiss()
        }
    }

    @ViewBuilder private var scope: some View {
        if !rows.isEmpty {
            HStack(spacing: 8) {
                Menu {
                    Button("All steps") { select(-1) }
                    ForEach(rows.indices, id: \.self) { i in
                        Button("Line \(i + 1)") { select(i) }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Text(selected < 0 ? "All steps" : "Line \(selected + 1) of \(rows.count)")
                        Image(systemName: "chevron.down").font(.caption.bold())
                    }.font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                }.inkGlass(radius: 22, interactive: true)
                Spacer(minLength: 2)
                direction(-1, icon: "chevron.up", label: "Previous line")
                direction(1, icon: "chevron.down", label: "Next line")
            }.disabled(busy)
        }
    }

    private func direction(_ offset: Int, icon: String, label: String) -> some View {
        Button { select(selected + offset) } label: {
            Image(systemName: icon).font(.body.weight(.medium)).frame(width: 44, height: 44)
        }.buttonStyle(.plain).inkGlass(radius: 22, interactive: true)
         .disabled(!rows.indices.contains(selected + offset)).accessibilityLabel(label)
    }

    private func select(_ index: Int) {
        guard !busy, index != selected, index == -1 || rows.indices.contains(index) else { return }
        if text != unconfirmed { drafts[selected] = text }
        else { drafts.removeValue(forKey:selected) }
        editing = false
        selected = index
        Task { await scan() }
    }

    @ViewBuilder private var preview: some View {
        if let image {
            Image(uiImage: image).resizable().scaledToFit()
                .frame(maxWidth: .infinity, minHeight: 62, maxHeight: selected < 0 ? 170 : 96)
                .padding(14).background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.gray.opacity(0.17)))
                .accessibilityLabel("Handwriting from " + page.title)
        }
        if busy { ProgressView("Reading ink…").frame(maxWidth: .infinity) }
    }

    private var transcription: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Your maths", systemImage: "pencil.line").font(.headline)
                Spacer()
                if editing { Button("Done") { editing = false } }
            }
            if let hint, text == unconfirmed || text.contains("?") || rows.isEmpty {
                Text(hint).font(.subheadline).foregroundStyle(.secondary)
            }
            if alternatives.count > 1 || (alternatives.count == 1 && alternatives.first != text) { readings }
            if selected >= 0 {
                ForEach(Correction9.options(text, alternatives: alternatives)) { option in
                    HStack {
                        Text("Symbol \(option.id + 1)").font(.caption)
                        ForEach(option.symbols, id: \.self) { symbol in
                            Button(String(symbol)) {
                                text = Correction9.replace(text, at: option.id, with: symbol)
                                unconfirmed = text
                            }.buttonStyle(.bordered)
                        }
                    }
                }
            } else {
                Toggle("Worksheet variables", isOn: $worksheetMode)
                if worksheetMode { Text("Define variables on earlier lines, then end a calculation with =. Review all readings first.").font(.caption) }
            }
            TextEditor(text: $text)
                .focused($editing).font(.system(.title3, design: .rounded).monospacedDigit())
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .scrollContentBackground(.hidden)
                .padding(9).frame(minHeight: selected < 0 ? 112 : (text.contains("\n") ? 84 : 58))
                .background(Color(uiColor: .systemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("Recognized text")
            if !worksheetMode && CalculusAction.available(text) && (text.lowercased().contains("x") || InkCandidates.isDefinition(InkCandidates.clean(text)) || calculus != .automatic) {
                CalculusControls(selection: $calculus)
            }
            if text == unconfirmed && !text.contains("?") && !text.isEmpty {
                Button("Use this reading") { unconfirmed = nil; editing = false }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(15)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private var readings: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(alternatives, id: \.self) { item in
                    Button {
                        text = item
                        unconfirmed = nil
                        editing = false
                    } label: {
                        Text(item).font(.body.monospacedDigit()).lineLimit(2)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .foregroundStyle(text == item ? Color.white : Color.primary)
                    }.buttonStyle(.plain)
                     .inkGlass(radius: 22, interactive: true, selected: text == item)
                }
            }.padding(.vertical, 3)
        }
    }

    private var actions: some View {
        HStack {
            Menu {
                Button("Scan again") { confirmScan = true }
                if let saved = page.transcript {
                    Button("Load last saved text") {
                        text = saved
                        unconfirmed = saved
                        hint = "Saved text. Check the selected line before inserting."
                    }
                }
                Button("Advanced maths") { advanced17 = true }.disabled(text.isEmpty || text == unconfirmed || text.contains("?"))
                Button("Copy plain text") { UIPasteboard.general.string = text }
                if let tex = MathExport15.latex(text) {
                    Button("Copy LaTeX") { UIPasteboard.general.string = tex }
                }
                Button("Learn confirmed row locally") {
                    guard rows.indices.contains(selected), !text.isEmpty, text != unconfirmed, !text.contains("?"), !text.contains("\n") else { return }
                    let ink = personalStrokes(rows[selected]), label = text
                    Task {
                        do {
                            let count = try await InkVault.shared.learn(label,ink)
                            personalMessage = "Saved local example (\(count)/200)."
                        } catch { personalMessage = error.localizedDescription }
                    }
                }.disabled(!rows.indices.contains(selected) || text.isEmpty || text == unconfirmed || text.contains("?"))
                Button("Export labeled row…") {
                    guard rows.indices.contains(selected), text != unconfirmed,
                          let label = text.split(whereSeparator: \.isNewline).last else { return }
                    let row = rows[selected]
                    let strokes = row.strokes.map { stroke in
                        stroke.path.map { point -> [Double] in
                            let p = point.location.applying(stroke.transform)
                            return [Double(p.x-row.bounds.minX), Double(p.y-row.bounds.minY)]
                        }
                    }
                    trainingExport = InkTrainingDocument(label: String(label), strokes: strokes)
                    showTrainingExport = true
                }.disabled(!rows.indices.contains(selected) || text.isEmpty || text == unconfirmed || text.contains("?"))
            } label: { Label("More", systemImage: "ellipsis.circle").frame(minHeight: 44) }
            Spacer()
            Button {
                editing = false
                onLab(appliedAction.expression(text))
                dismiss()
            } label: {
                Label("Open in Lab", systemImage: "function")
                    .font(.subheadline.weight(.semibold)).padding(.horizontal, 15).frame(minHeight: 44)
            }.inkGlass(radius: 22, interactive: true).disabled(text.isEmpty || text.contains("?") || text == unconfirmed || worksheetMode)
        }
    }

    private func personalStrokes(_ row: InkRow) -> [[[Double]]] {
        row.strokes.map { stroke in stroke.path.map { point in let p = point.location.applying(stroke.transform); return [Double(p.x), Double(p.y)] } }
    }

    @MainActor
    private func recognitionDetails(_ record: ScanRecord, row: InkRow) -> String {
        let scan = record.scan
        let report = InkMathReview.review(scan.best)
        let summary = report.answer ?? report.detail
        let decision = scan.hint ?? "Ready to check"
        let device = UIDevice.current
        let milliseconds = Int(record.elapsed * 1000)
        var details: [String] = []
        details.append("MathLink P17 · \(device.model) · \(device.systemName) \(device.systemVersion)")
        details.append("Line \(selected + 1) of \(rows.count) · \(milliseconds) ms")
        #if compiler(>=6.4)
        details.append("Swift 6.4 or newer · PencilKit recognition compiled in")
        #elseif compiler(>=6.2)
        details.append("Swift 6.2 or newer · Vision")
        #else
        details.append("Swift before 6.2 · Vision · Material controls")
        #endif
        details.append(contentsOf: scan.log)
        if !scan.glyphs.isEmpty {
            details.append("Layout groups · zero-based input after removing final =")
            details.append(contentsOf: scan.glyphs.map { $0.description })
        }
        if scan.reasons.count > 1 { details.append(contentsOf:scan.reasons.dropFirst().map { $0.message }) }
        details.append("Read as · \(scan.best)")
        details.append("Review · \(decision)")
        details.append("Maths · \(summary)")
        let options = alternatives.joined(separator: " | ")
        details.append("Alternatives · \(options)")
        details.append("Input boxes (x,y width×height)")
        for (index,box) in row.inputTracks.enumerated() {
            let x = Int(box.minX)
            let y = Int(box.minY)
            let w = Int(box.width)
            let h = Int(box.height)
            details.append("[\(index)] \(x),\(y)  \(w)×\(h)")
        }
        return details.joined(separator: "\n")
    }

    @MainActor private func scan() async {
        guard !busy else { return }
        busy = true
        calculus = .automatic
        worksheetMode = false
        defer { busy = false }
        hint = nil
        unconfirmed = nil
        alternatives = []
        personalMessage = ""
        diagnostics = ""
        image = nil
        text = drafts[selected] ?? ""
        guard !rows.isEmpty else {
            text = page.transcript ?? ""
            hint = "No pen strokes found. Write with a pen or type here."
            return
        }
        let subset = selected < 0 ? rows : [rows[selected]]
        let drawing = PKDrawing(strokes: subset.flatMap { $0.strokes })
        if let png = InkReader.snapshot(drawing, contrast: false) { image = UIImage(data: png) }
        guard subset.count <= 50 else { hint = "Choose a line. All steps supports up to 50 lines."; return }
        var lines: [String] = []
        for row in subset {
            guard !Task.isCancelled else { return }
            let record: ScanRecord
            if !usedRecent, subset.count == 1, let recent, recent.revision == row.revision(in: rows) {
                record = recent
            } else {
                let start = Date()
                let reading: InkReading
                if subset.count == 1 { reading = await InkReader.contextual(row, rows: rows) }
                else { reading = await InkReader.choices(row) }
                record = ScanRecord(scan: reading, elapsed: Date().timeIntervalSince(start), latest: row.latest, revision: row.revision(in: rows))
            }
            usedRecent = true
            guard !Task.isCancelled else { return }
            if subset.count == 1 {
                let personal = try? await InkVault.shared.read()
                let order = Array(record.scan.choices.prefix(8))
                let skip = UserDefaults.standard.bool(forKey:"mathlink.skipLayout15")
                var ranked:([String],String,String)
                if skip {
                    let paths = personalStrokes(row)
                    ranked = await Task.detached {
                        var choices = order
                        if let suggestion = personal?.suggest(paths) {
                            choices.removeAll { $0 == suggestion }; choices.insert(suggestion,at:0)
                            return (choices,"","Personal suggestion first. Confirm before use.")
                        }
                        return (choices,"","")
                    }.value
                } else {
                    ranked = await Layout15.review(personalStrokes(row),choices:order,model:personal)
                }
                guard !Task.isCancelled else { return }
                if !UserDefaults.standard.bool(forKey:"mathlink.skipReader17"),
                   let draft = await Sequence18.suggestion(personalStrokes(row)) {
                    ranked.1 += draft.1
                    if !ranked.0.contains(draft.0) {
                        ranked.0.insert(draft.0,at:min(1,ranked.0.count))
                    }
                }
                guard !Task.isCancelled else { return }
                alternatives = ranked.0
                personalMessage = ranked.2
                hint = record.scan.hint
                diagnostics = recognitionDetails(record, row: row) + ranked.1
            }
            let unresolved = record.scan.hint != nil && record.scan.best != "dy/dx=" && record.scan.best != "dy/dx"
            let unknown = record.scan.best.isEmpty || (unresolved && subset.count > 1)
            lines.append(unknown ? "?" : record.scan.best)
            if subset.count == 1 && record.scan.hint != nil && drafts[selected] == nil {
                unconfirmed = record.scan.best
            }
        }
        if drafts[selected] == nil {
            text = lines.joined(separator: "\n")
            if selected < 0 { unconfirmed = text }
        }
        if lines.contains("?") && hint == nil { hint = "Replace each ? with the missing expression before checking." }
    }
}

// Explicit export only. No notebook title, account, page ID or background
// data is written; raw selected strokes and the user-reviewed label only.
private struct InkTrainingDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    private struct Sample: Codable {
        let schema: String
        let label: String
        let strokes: [[[Double]]]
    }
    private let sample: Sample
    init(label: String, strokes: [[[Double]]]) {
        sample = Sample(schema:"mathlink-ink-v1", label: label, strokes: strokes)
    }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        sample = try JSONDecoder().decode(Sample.self, from:data)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        return FileWrapper(regularFileWithContents:try encoder.encode(sample))
    }
}

private extension AnswerDraft {
    var display: String {
        let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = result.hasPrefix("=") ? String(result.dropFirst()).trimmingCharacters(in: .whitespaces) : result
        return String(expression.dropLast()) + " = " + body
    }
}

private enum PDFImport15 {
    static func pages(_ url: URL) async throws -> [NotebookPage] {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let pdf = PDFDocument(url:url), !pdf.isLocked,(1...100).contains(pdf.pageCount) else { throw CocoaError(.fileReadCorruptFile) }
        return try (0..<pdf.pageCount).map { i in
            try autoreleasepool {
                guard let page = pdf.page(at:i),let bytes = page.dataRepresentation,
                      let provider = CGDataProvider(data:bytes as CFData),let cg = CGPDFDocument(provider),
                      let raw = cg.page(at:1) else { throw CocoaError(.fileReadCorruptFile) }
                let box = raw.getBoxRect(.mediaBox)
                let ratio = raw.rotationAngle % 180 == 0 ? box.height/box.width : box.width/box.height
                guard ratio.isFinite,(0.1...10).contains(ratio) else { throw CocoaError(.fileReadCorruptFile) }
                let size = CGSize(width:900,height:900*ratio)
                let k = 1800/max(size.width,size.height)
                let thumbnail = page.thumbnail(of:CGSize(width:size.width*k,height:size.height*k),for:.mediaBox)
                guard let image = thumbnail.jpegData(compressionQuality:0.91) else { throw CocoaError(.fileReadCorruptFile) }
                return NotebookPage(title:"PDF page \(i+1)",paper:.blank,sheetSize:size,pdfBackground:image,pdfOriginal:bytes)
            }
        }
    }
}

private struct PendingGesture15: Identifiable {
    let id = UUID()
    let kind: Gesture15
    let targets: [Int]
    let pageID: UUID
    let data: Data
}

private struct SharePDF15: Identifiable {
    let id = UUID()
    let url:URL
}

private struct PDFActivity15: UIViewControllerRepresentable {
    let item:SharePDF15
    func makeUIViewController(context:Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:[item.url],applicationActivities:nil)
    }
    func updateUIViewController(_ controller:UIActivityViewController,context:Context) {}
}
