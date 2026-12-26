import Foundation

enum CourseLevel: String, Codable, CaseIterable, Identifiable {
    case igcse = "IGCSE", aLevel = "A-level"
    var id: String { rawValue }
}

enum PaperStyle: String, Codable, CaseIterable, Identifiable {
    case grid = "Graph", lined = "Ruled", dotted = "Dotted", blank = "Blank"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .grid: return "grid"
        case .lined: return "line.3.horizontal"
        case .dotted: return "circle.grid.3x3"
        case .blank: return "square"
        }
    }
}

struct NotebookPage: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var paper: PaperStyle = .grid
    var drawing: Data = Data()
    var transcript: String?
    var mathNotes: [MathNote]?
    var sheetSize: CGSize?
    var createdAt = Date()
    var pdfBackground: Data? = nil
    var pdfOriginal: Data? = nil
}

struct Notebook: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var level: CourseLevel
    var topic: String
    var pages: [NotebookPage] = []
    var modifiedAt = Date()
}

struct MathNote: Codable, Equatable, Identifiable {
    var id = UUID()
    let problem: String
    let value: String
    var explanation: String? = nil
    var placement: InkPlacement? = nil
    // Absent on manually inserted notes and pre-0.9.4 archives.
    var autoRevision: String? = nil
    var isolatedVariable: String? = nil
    var graph16: Data? = nil
    var isCorrection: Bool { explanation != nil }
}

struct InkPlacement: Codable, Equatable {
    let source: CGRect
    let frame: CGRect
    let script: String
    let weight: CGFloat
}

// The sheet is measured in drawing points. A new landscape page gets the
// available width at 1:1. Once it has ink its dimensions travel with the page.
enum SheetGeometry {
    static let standard = CGSize(width: 900, height: 1250)

    static func size(for page: NotebookPage, viewport: CGSize) -> CGSize {
        if let size = page.sheetSize, size.width >= 900, (size.height >= 1250 || (page.pdfOriginal != nil && size.height > 0)) { return size }
        if !page.drawing.isEmpty || !(page.mathNotes ?? []).isEmpty { return standard }
        return blankSize(viewport)
    }

    static func blankSize(_ viewport: CGSize) -> CGSize {
        let width = max(standard.width, viewport.width.rounded(.up))
        let scale = max(0.1, viewport.width / width)
        return CGSize(width: width, height: max(standard.height, ceil(viewport.height / scale)))
    }

    // Grow in bounded chunks to keep grid rendering and PDF export manageable.
    static func expanded(_ sheet: CGSize, visibleBottom: CGFloat) -> CGSize {
        guard visibleBottom.isFinite, visibleBottom >= sheet.height - 180 else { return sheet }
        return CGSize(width: sheet.width, height: sheet.height + 1250)
    }

    static func fit(_ sheet: CGSize, width: CGFloat) -> CGFloat {
        max(0.05, width / sheet.width)
    }

    static func margin(_ sheet: CGSize, width: CGFloat, zoom: CGFloat) -> CGFloat {
        max(0, (width - sheet.width * zoom) / 2)
    }
}
