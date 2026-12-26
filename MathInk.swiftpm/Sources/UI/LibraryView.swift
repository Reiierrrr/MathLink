import SwiftUI
import PencilKit

struct LibraryView: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var search = ""
    @State private var showLab = false
    @State private var showSettings = false
    @State private var showAI = false
    @AppStorage("mathink.finger.p11") private var fingerDrawing = false
    @AppStorage("mathlink.recognitionMode") private var recognitionMode = "Balanced"
    @State private var pendingNote: MathNote?
    @State private var showSaveNote = false
    @Namespace private var bookTransition
    @AppStorage("glass.motion") private var motion = true
    @AppStorage("glass.theme") private var theme = "System"
    private var animate: Bool { motion && !reduceMotion }
    @State private var sidebar = true
    @State private var gridMode = true
    @State private var filter: CourseLevel?
    @State private var path: [UUID] = []
    @State private var showCreate = false
    @State private var editBook: Notebook?
    @State private var deleteBook: Notebook?
    @State private var showDelete = false

    private var filtered: [Notebook] {
        var result: [Notebook] = []
        for book in store.notebooks {
            if let level = filter, book.level != level { continue }
            var fields: [String] = [book.title, book.topic, book.level.rawValue]
            for page in book.pages {
                fields.append(page.title)
                for item in page.mathNotes ?? [] {
                    fields.append(item.problem)
                    fields.append(item.value)
                }
                if let note = page.transcript { fields.append(note) }
            }
            if search.isEmpty || fields.contains(where: { $0.localizedCaseInsensitiveContains(search) }) {
                result.append(book)
            }
        }
        return result.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    var body: some View {
        NavigationStack(path: $path) {
            libraryScreen
        }
        .sheet(isPresented: $showCreate) {
            NotebookForm { title, level, topic, paper in
                let id = store.create(title: title, level: level, topic: topic)
                if let page = store.notebook(id)?.pages.first { store.updatePaper(paper, pageID: page.id, notebookID: id) }
                path = [id]
            }
        }
        .sheet(item: $editBook) { book in
            NotebookForm(existing: book) { title, level, topic, _ in
                store.rename(book.id, title: title, level: level, topic: topic)
            }
        }
        .preferredColorScheme(theme == "Dark" ? .dark : theme == "Light" ? .light : nil)
        .sheet(isPresented: $showLab, onDismiss: { if pendingNote != nil { showSaveNote = true } }) {
            MathLabView(seed: "", onClose: { showLab = false }, onInsert: { note in
                pendingNote = note; showLab = false
            }).presentationDetents([.large])
        }
        .sheet(isPresented: $showSettings) { settingsPanel }
        .sheet(isPresented: $showAI) { aiPanel }
        .sheet(isPresented: $showSaveNote, onDismiss: { pendingNote = nil }) {
            if let note = pendingNote {
            NavigationStack {
                List(store.notebooks) { book in
                    Button(book.title) {
                        if let page = book.pages.last {
                            store.insertNote(note, pageID: page.id, notebookID: book.id)
                            showSaveNote = false
                        }
                    }.disabled(book.pages.isEmpty)
                }.navigationTitle("Save to notebook")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showSaveNote = false } } }
            }
        }
        }
        .confirmationDialog("Delete notebook?", isPresented: $showDelete, titleVisibility: .visible) {
            Button("Delete notebook", role: .destructive) {
                if let book = deleteBook { store.delete(book.id) }
            }
        } message: { Text("This permanently removes the notebook and all of its pages from this device.") }
    }

    private var libraryScreen: some View {
        GeometryReader { geometry in
        HStack(spacing: 18) {
            if sidebar && geometry.size.width > 700 {
                VStack(alignment: .leading, spacing: 12) {
                    HStack { Text("MathLink").font(.title2.bold()); Spacer(); Button { sidebar = false } label: { Image(systemName: "sidebar.left") } }
                    sidebarItem("Documents", icon: "folder.fill", level: nil)
                    sidebarItem("IGCSE", icon: "book", level: .igcse)
                    sidebarItem("A-level", icon: "graduationcap", level: .aLevel)
                    Divider().padding(.vertical, 8)
                    utilityButton("Math Lab", icon: "function") { showLab = true }
                    utilityButton("Handwriting", icon: "pencil.and.scribble") { showAI = true }
                    Spacer()
                    utilityButton("Settings", icon: "gearshape") { showSettings = true }
                    Label("On-device workspace", systemImage: "lock.shield").font(.caption).foregroundStyle(.secondary)
                }.padding(18).frame(width: min(260, geometry.size.width * 0.27))
                    .inkGlass(radius: 30).padding(.leading, 16).padding(.vertical, 16)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                libraryHeader
                VStack(alignment: .leading, spacing: 7) {
                    Text("Notebooks")
                        .font(.largeTitle.bold())
                    Text("\(filtered.count) notebooks")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                searchBar
                if search.isEmpty && filter == nil, let recent = filtered.first { continueCard(recent) }
                if geometry.size.width <= 700 || !sidebar { quickTools }
                if geometry.size.width <= 700 || !sidebar { filters }
                if let message = store.storageMessage {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                booksGrid
            }
            .animation(animate ? .spring(response: 0.28, dampingFraction: 0.88) : nil, value: filter)
            .padding(.horizontal, 24)
            .padding(.vertical, 26)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        }
        }
        .background { workspaceBackground }
        .animation(animate ? .spring(response: 0.28, dampingFraction: 0.88) : nil, value: sidebar)
        .animation(animate ? .spring(response: 0.28, dampingFraction: 0.88) : nil, value: gridMode)
        .navigationBarHidden(true)
        .navigationDestination(for: UUID.self) { id in
            #if compiler(>=6.0)
            if #available(iOS 18.0, *), animate {
                NotebookEditor(notebookID: id).navigationTransition(.zoom(sourceID: id, in: bookTransition))
            } else { NotebookEditor(notebookID: id) }
            #else
            NotebookEditor(notebookID: id)
            #endif
        }
    }

    private var workspaceBackground: some View {
        Color(uiColor: .systemGroupedBackground).ignoresSafeArea().allowsHitTesting(false)
    }

    private func utilityButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 12).contentShape(Rectangle())
        }.buttonStyle(LibraryPressStyle()).inkGlass(radius: 18, interactive: true)
    }

    private var quickTools: some View {
        GlassGroup {
            HStack {
                utilityButton("Lab", icon: "function") { showLab = true }
                utilityButton("AI", icon: "pencil.and.scribble") { showAI = true }
                utilityButton("Settings", icon: "gearshape") { showSettings = true }
            }
        }
    }

    private func continueCard(_ book: Notebook) -> some View {
        Button { path.append(book.id) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Recent").font(.caption).foregroundStyle(.secondary)
                    Text(book.title).font(.title3.weight(.semibold)).lineLimit(2)
                    Label("Open notebook", systemImage: "arrow.up.right").font(.subheadline.weight(.semibold))
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary).accessibilityHidden(true)
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(LibraryPressStyle()).inkGlass(radius: 32, interactive: true)
    }

    private var settingsPanel: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label("Appearance", systemImage: "paintpalette").font(.title2.bold())
                    Picker("Theme", selection: $theme) {
                        ForEach(["System", "Light", "Dark"], id: \.self) { Text($0).tag($0) }
                    }.pickerStyle(.segmented)
                    Toggle("Interface animations", isOn: $motion)
                    Toggle("Draw with finger", isOn: $fingerDrawing)
                    Picker("Recognition", selection: $recognitionMode) {
                        ForEach(["Auto", "Balanced", "Precise", "Fluid"], id: \.self) { Text($0).tag($0) }
                    }
                    Text("Auto favors pen strokes for simple arithmetic, even when OCR disagrees about digits. Check inserted answers and tap Undo if needed. Balanced asks more often.").font(.caption).foregroundStyle(.secondary)
                    Text("System Reduce Motion always takes priority.").font(.caption).foregroundStyle(.secondary)
                    Divider()
                    Label("Local storage", systemImage: "lock.shield").font(.headline)
                    Text("Your notebooks and recognition stay on this device.").foregroundStyle(.secondary)
                }.padding(24).inkGlass(radius: 28).padding(20)
            }.background { workspaceBackground }.navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showSettings = false } } }
        }
    }

    private var aiPanel: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Label("Equation recognition", systemImage: "pencil.and.scribble").font(.title2.bold())
                    Text("MathLink reads the whole line and checks the shape of each symbol on this device.")
                    Divider()
                    Text("When a reading is uncertain").font(.headline)
                    Text("Compare the suggested equations with your writing. Tap the right draft to insert it, choose Edit to correct a symbol, or keep writing to dismiss the suggestions.")
                    Text("Choose Auto in Settings to use the new digit reader for sums, powers and stacked fractions. Balanced keeps the earlier conflict checks. Precise asks for more confirmation. Fluid starts reading sooner.").font(.footnote).foregroundStyle(.secondary)
                    Divider()
                    Label("Works offline", systemImage: "checkmark.shield")
                    Text("The new equation model is on by default. You can switch to the previous model in the notebook menu.").font(.footnote).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(24).inkGlass(radius: 28).padding(20)
            }.background { workspaceBackground }.navigationTitle("Handwriting")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showAI = false } } }
        }
    }

    private func sidebarItem(_ title: String, icon: String, level: CourseLevel?) -> some View {
        Button { filter = level } label: {
            Label(title, systemImage: icon).font(.headline).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 12).contentShape(Rectangle())
                .inkGlass(radius: 16, interactive: true, selected: filter == level)
                .foregroundStyle(filter == level ? Color.white : Color.primary)
        }.buttonStyle(LibraryPressStyle())
    }

    @ViewBuilder private var booksGrid: some View {
        if filtered.isEmpty {
            ContentUnavailableView("No notebooks", systemImage: "book.closed",
                                   description: Text(search.isEmpty ? "Create a notebook to begin." : "Try another search."))
                .frame(maxWidth: .infinity, minHeight: 220)
        } else if gridMode {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 24)], spacing: 28) {
                ForEach(filtered) { book in bookLink(book) }
                newCard
            }
        } else {
            LazyVStack(spacing: 0) {
                ForEach(filtered) { book in
                    bookLink(book)
                    if book.id != filtered.last?.id { Divider().padding(.leading, 64) }
                }
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private func bookLink(_ book: Notebook) -> some View {
        NavigationLink(value: book.id) {
            #if compiler(>=6.0)
            if #available(iOS 18.0, *), animate {
                NotebookCard(book: book, gridMode: gridMode).matchedTransitionSource(id: book.id, in: bookTransition)
            } else { NotebookCard(book: book, gridMode: gridMode) }
            #else
            NotebookCard(book: book, gridMode: gridMode)
            #endif
        }
        .buttonStyle(LibraryPressStyle())
        .contextMenu {
            Button { editBook = book } label: {
                Label("Edit notebook", systemImage: "pencil")
            }
            Button(role: .destructive) {
                deleteBook = book; showDelete = true
            } label: { Label("Delete notebook", systemImage: "trash") }
        }
    }

    private var newCard: some View {
        Button { showCreate = true } label: {
            VStack(spacing: 10) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 26, weight: .light))
                Text("New notebook").font(.subheadline.weight(.medium))
            }
            .foregroundStyle(Ink.accent)
            .frame(maxWidth: .infinity, minHeight: 190)
            .inkGlass(radius: 24, interactive: true)
        }
        .buttonStyle(LibraryPressStyle())
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassGroup {
                HStack(spacing: 8) {
                    filterChip("All notebooks", level: nil)
                    filterChip("IGCSE", level: .igcse)
                    filterChip("A-level", level: .aLevel)
                }
            }
            .padding(.vertical, 5)
        }
        .scrollClipDisabled()
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search titles and saved handwriting", text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }.accessibilityLabel("Clear search")
            }
        }
        .padding(14)
        .inkGlass(radius: 25)
    }

    private var libraryHeader: some View {
        HStack(alignment: .center) {
            HStack(spacing: 10) {
                Image(systemName: "pencil.and.outline")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 39, height: 39)
                    .inkGlass(radius: 14, selected: true)
                Text("MathLink")
                    .font(.system(size: 24, weight: .semibold, design: .default))
                    .tracking(-1)
            }
            Spacer()
            Button { sidebar.toggle() } label: { Image(systemName: "sidebar.left").frame(width: 44, height: 44) }.buttonStyle(LibraryPressStyle()).inkGlass(radius: 22, interactive: true).accessibilityLabel("Toggle sidebar")
            Button { gridMode.toggle() } label: { Image(systemName: gridMode ? "list.bullet" : "square.grid.2x2").frame(width: 44, height: 44) }.buttonStyle(LibraryPressStyle()).inkGlass(radius: 22, interactive: true).accessibilityLabel("Change notebook layout")
            Button {
                showCreate = true
            } label: {
                Image(systemName: "plus").accessibilityLabel("New notebook")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
                    .foregroundStyle(.white)
                    .inkGlass(radius: 24, interactive: true, selected: true)
            }
            .buttonStyle(LibraryPressStyle())
        }
    }

    private func filterChip(_ title: String, level: CourseLevel?) -> some View {
        Button { filter = level } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 15)
                .frame(minHeight: 44).contentShape(Rectangle())
                .foregroundStyle(filter == level ? Color.white : Color.primary)
                .inkGlass(radius: 23, interactive: true, selected: filter == level)
        }.buttonStyle(LibraryPressStyle()).accessibilityAddTraits(filter == level ? .isSelected : [])
    }
}

private struct NotebookCard: View {
    let book: Notebook
    let gridMode: Bool
    private var coverColor: Color {
        book.level == .igcse ? Color(red: 0.90, green: 0.93, blue: 0.98) : Color(red: 0.94, green: 0.91, blue: 0.97)
    }

    private var cover: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 11).fill(coverColor)
            coverGrid
            if let page = book.pages.last, !page.drawing.isEmpty,
               let drawing = try? PKDrawing(data: page.drawing), !drawing.bounds.isEmpty,
               !drawing.bounds.isInfinite {
                Image(uiImage: drawing.image(from: drawing.bounds.insetBy(dx: -12, dy: -12), scale: min(1, 180 / max(drawing.bounds.width, drawing.bounds.height))))
                    .resizable().scaledToFit().padding(12).background(.white.opacity(0.9))
            }
            Text(book.level.rawValue)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(.white.opacity(0.86), in: Capsule())
                .foregroundStyle(Ink.accent)
                .padding(11)
        }.frame(height: 112)
    }

    private var coverArt: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            for n in 0..<11 {
                let delta = CGFloat(n) * 6
                var path = Path()
                path.move(to: CGPoint(x: w * 0.20 + delta, y: h + 4))
                let end = CGPoint(x: w + 4, y: delta - 6)
                let a = CGPoint(x: w * 0.6, y: book.level == .igcse ? -60 : h - delta)
                let b = CGPoint(x: w * 0.72, y: book.level == .igcse ? h + delta : -70)
                path.addCurve(to: end, control1: a, control2: b)
                context.stroke(path, with: .color(Ink.accent.opacity(0.50)), lineWidth: 1.2)
            }
        }.clipShape(RoundedRectangle(cornerRadius: 11))
    }

    private var coverGrid: some View {
        Canvas { context, size in
            var path = Path()
            for x in stride(from: CGFloat.zero, through: size.width, by: 18) {
                path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: CGFloat.zero, through: size.height, by: 18) {
                path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(Ink.accent.opacity(0.10)), lineWidth: 0.7)
        }.clipShape(RoundedRectangle(cornerRadius: 11))
    }

    var body: some View {
        if gridMode {
            VStack(spacing: 8) {
                cover.frame(maxWidth: 145).shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                Text(book.title).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.center)
                Text(book.modifiedAt, style: .date).font(.caption).foregroundStyle(.secondary)
            }.padding(12).frame(maxWidth: .infinity).inkGlass(radius: 24, interactive: true).contentShape(Rectangle())
        } else {
        HStack(spacing: 14) {
            Image(systemName: "note.text")
                .font(.system(size: 25, weight: .medium))
                .foregroundStyle(.orange)
                .frame(width: 42, height: 48)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 5) {
                Text(book.title).font(.headline).foregroundStyle(.primary).lineLimit(1)
                Text(book.modifiedAt, style: .date).font(.subheadline).foregroundStyle(.secondary)
                Text("\(book.topic) · \(book.pages.count) pages").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(14)
        .contentShape(Rectangle())
        }
    }
}

private struct NotebookForm: View {
    @Environment(\.dismiss) private var dismiss
    let existing: Notebook?
    let onSave: (String, CourseLevel, String, PaperStyle) -> Void
    @State private var title: String
    @State private var level: CourseLevel
    @State private var topic: String
    @State private var paper: PaperStyle = .grid

    init(existing: Notebook? = nil, onSave: @escaping (String, CourseLevel, String, PaperStyle) -> Void) {
        self.existing = existing
        self.onSave = onSave
        _title = State(initialValue: existing?.title ?? "")
        _level = State(initialValue: existing?.level ?? .igcse)
        _topic = State(initialValue: existing?.topic ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Notebook") {
                    TextField("Notebook name", text: $title)
                    Picker("Qualification", selection: $level) {
                        ForEach(CourseLevel.allCases) { Text($0.rawValue).tag($0) }
                    }
                    TextField("Topic (optional)", text: $topic)
                    if existing == nil {
                        Picker("Paper template", selection: $paper) {
                            ForEach(PaperStyle.allCases) { Label($0.rawValue, systemImage: $0.symbol).tag($0) }
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? "New notebook" : "Edit notebook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Create" : "Save") {
                        onSave(title, level, topic, paper)
                        dismiss()
                    }.fontWeight(.semibold)
                }
            }
        }.presentationDetents([.medium, .large])
    }
}

private struct LibraryPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.65 : 1)
    }
}
