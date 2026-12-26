import SwiftUI
import PencilKit

enum DrawingTool: String, CaseIterable, Identifiable {
    case pen, fountain, monoline, pencil, highlighter, watercolor, crayon, eraser, pixel, lasso
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .fountain: return "pencil.tip.crop.circle"
        case .monoline: return "line.diagonal"
        case .watercolor: return "paintbrush.pointed"
        case .crayon: return "paintbrush"
        case .pixel: return "eraser.fill"
        case .pen: return "pencil.tip"
        case .pencil: return "pencil"
        case .highlighter: return "highlighter"
        case .eraser: return "eraser"
        case .lasso: return "lasso"
        }
    }
    var label: String {
        if self == .pixel { return "Pixel eraser" }
        if self == .eraser { return "Stroke eraser" }
        return rawValue.capitalized
    }
    var isInk: Bool { self != .eraser && self != .pixel && self != .lasso }
}

enum InkColor: String, CaseIterable, Identifiable {
    case graphite, blue, red, green, gold, violet, rose, sky
    var id: String { rawValue }
    var color: UIColor {
        switch self {
        case .gold: return UIColor(red: 1, green: 0.75, blue: 0.08, alpha: 1)
        case .violet: return UIColor(red: 0.47, green: 0.26, blue: 0.82, alpha: 1)
        case .rose: return UIColor(red: 0.87, green: 0.16, blue: 0.45, alpha: 1)
        case .sky: return UIColor(red: 0.03, green: 0.58, blue: 0.78, alpha: 1)
        case .graphite: return UIColor(red: 0.13, green: 0.16, blue: 0.20, alpha: 1)
        case .blue: return UIColor(red: 0.13, green: 0.31, blue: 0.67, alpha: 1)
        case .red: return UIColor(red: 0.77, green: 0.24, blue: 0.24, alpha: 1)
        case .green: return UIColor(red: 0.11, green: 0.45, blue: 0.34, alpha: 1)
        }
    }
}

@MainActor
final class CanvasController: ObservableObject {
    weak var canvas: AnswerCanvas?
    func undo() { canvas?.undoManager?.undo() }
    func redo() { canvas?.undoManager?.redo() }
}

enum InkShortcut { case eraser, previous, palette, review }

struct PencilCanvas: UIViewRepresentable {
    let page: NotebookPage
    var tool: DrawingTool
    var ink: Color
    var opacity: Double
    var ruler: Bool
    var onShortcut: (InkShortcut) -> Void
    var width: CGFloat
    var fingerDrawing: Bool
    let controller: CanvasController
    var onGrow: (CGSize) -> Void
    var onBegin: () -> Void
    var onDrawing: (Data, CGSize, Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> PKCanvasView {
        let view = AnswerCanvas()
        view.display(page.mathNotes ?? [])
        let interaction = UIPencilInteraction()
        interaction.delegate = context.coordinator
        view.addInteraction(interaction)
        if page.sheetSize != nil || !page.drawing.isEmpty {
            view.fixedSize = SheetGeometry.size(for: page, viewport: SheetGeometry.standard)
        }
        view.contentInsetAdjustmentBehavior = .never
        view.isRulerActive = ruler
        view.overrideUserInterfaceStyle = .light
        view.contentSize = SheetGeometry.standard
        view.minimumZoomScale = 0.35
        view.maximumZoomScale = 3
        view.bouncesZoom = true
        view.alwaysBounceVertical = true
        view.backgroundColor = .clear
        view.isOpaque = false
        view.setPaper(page.paper)
        view.setPDFBackground(page.pdfBackground,size:page.pdfOriginal == nil ? SheetGeometry.standard : (page.sheetSize ?? SheetGeometry.standard))
        view.drawingPolicy = fingerDrawing ? .anyInput : .pencilOnly
        view.tool = makeTool()
        if !page.drawing.isEmpty, let drawing = try? PKDrawing(data: page.drawing) { view.drawing = drawing }
        context.coordinator.lastData = page.drawing
        context.coordinator.lastPaper = page.paper
        context.coordinator.toolKey = toolKey
        context.coordinator.strokeCount = view.drawing.strokes.count
        view.delegate = context.coordinator
        controller.canvas = view
        return view
    }

    func updateUIView(_ view: PKCanvasView, context: Context) {
        context.coordinator.parent = self
        if let canvas = view as? AnswerCanvas {
            canvas.display(page.mathNotes ?? [])
            canvas.setPDFBackground(page.pdfBackground,size:page.pdfOriginal == nil ? SheetGeometry.standard : (page.sheetSize ?? SheetGeometry.standard))
            if let size = page.sheetSize, size != canvas.fixedSize { canvas.fixedSize = size; canvas.setNeedsLayout() }
        }
        let coordinator = context.coordinator
        if view.isRulerActive != ruler { view.isRulerActive = ruler }
        if coordinator.lastPaper != page.paper {
            (view as? AnswerCanvas)?.setPaper(page.paper)
            coordinator.lastPaper = page.paper
        }
        if coordinator.toolKey != toolKey {
            view.tool = makeTool()
            coordinator.toolKey = toolKey
        }
        if fingerDrawing && view.drawingPolicy != .anyInput { view.drawingPolicy = .anyInput }
        if !fingerDrawing && view.drawingPolicy != .pencilOnly { view.drawingPolicy = .pencilOnly }
        // Only apply external changes. Ordinary strokes already live in the view.
        if page.drawing != coordinator.lastData {
            coordinator.lastData = page.drawing
            coordinator.applying = true
            view.drawing = page.drawing.isEmpty ? PKDrawing() : ((try? PKDrawing(data: page.drawing)) ?? PKDrawing())
            coordinator.strokeCount = view.drawing.strokes.count
            coordinator.applying = false
        }
    }

    private var toolKey: String { "\(tool.rawValue)-\(ink.hashValue)-\(opacity)-\(width)" }

    private func makeTool() -> PKTool {
        let base = UIColor(ink).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let color = base.withAlphaComponent(CGFloat(opacity))
        switch tool {
        case .monoline: return PKInkingTool(.monoline, color: color, width: width)
        case .fountain: return PKInkingTool(.fountainPen, color: color, width: width * 1.6)
        case .watercolor: return PKInkingTool(.watercolor, color: color, width: max(5, width * 4))
        case .crayon: return PKInkingTool(.crayon, color: color, width: max(3, width * 2))
        case .pixel: return PKEraserTool(.bitmap)
        case .pen: return PKInkingTool(.pen, color: color, width: width)
        case .pencil: return PKInkingTool(.pencil, color: color, width: width)
        case .highlighter: return PKInkingTool(.marker, color: base.withAlphaComponent(CGFloat(opacity * 0.38)), width: max(12, width * 5))
        case .eraser: return PKEraserTool(.vector)
        case .lasso: return PKLassoTool()
        }
    }

    @MainActor
    final class Coordinator: NSObject, PKCanvasViewDelegate, UIPencilInteractionDelegate {
        var parent: PencilCanvas
        var lastData: Data = Data()
        var lastPaper: PaperStyle?
        var toolKey = ""
        var applying = false
        var strokeCount = 0

        init(parent: PencilCanvas) { self.parent = parent }

        private func handle(_ action: UIPencilPreferredAction) {
            switch action {
            case .ignore: return
            case .switchEraser: parent.onShortcut(.eraser)
            case .switchPrevious: parent.onShortcut(.previous)
            default: parent.onShortcut(.palette)
            }
        }

        func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            handle(UIPencilInteraction.preferredTapAction)
        }

        #if compiler(>=5.10)
        @available(iOS 17.5, *)
        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
            handle(UIPencilInteraction.preferredTapAction)
        }

        @available(iOS 17.5, *)
        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
            if squeeze.phase == .ended {
                if UserDefaults.standard.bool(forKey: "mathlink.squeezeReview15") { parent.onShortcut(.review) }
                else { handle(UIPencilInteraction.preferredSqueezeAction) }
            }
        }
        #endif

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard let canvas = scrollView as? AnswerCanvas, canvas.isDragging,
                  parent.page.pdfBackground == nil,
                  UserDefaults.standard.bool(forKey: "mathlink.autoGrow15") else { return }
            let current = canvas.fixedSize ?? canvas.sheetSize
            let bottom = (canvas.contentOffset.y + canvas.bounds.height - canvas.bottomClearance) / max(canvas.zoomScale, 0.05)
            let next = SheetGeometry.expanded(current, visibleBottom: bottom)
            guard next != current else { return }
            canvas.fixedSize = next
            canvas.setNeedsLayout()
            DispatchQueue.main.async { [weak self] in self?.parent.onGrow(next) }
        }

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            if !applying { parent.onBegin() }
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !applying else { return }
            let data = canvasView.drawing.dataRepresentation()
            guard data != lastData else { return }
            lastData = data
            let count = canvasView.drawing.strokes.count
            let appended = count > strokeCount && parent.tool.isInk && parent.tool != .highlighter
                && canvasView.undoManager?.isUndoing != true && canvasView.undoManager?.isRedoing != true
            strokeCount = count
            let size = (canvasView as? AnswerCanvas)?.sheetSize ?? SheetGeometry.standard
            parent.onDrawing(data, size, appended)
        }
    }
}

@MainActor
enum PaperTexture {
    static func color(for style: PaperStyle) -> UIColor {
        let paper = UIColor(red: 0.992, green: 0.985, blue: 0.963, alpha: 1)
        guard style != .blank else { return paper }
        let step: CGFloat = style == .lined ? 30 : 24
        let image = UIGraphicsImageRenderer(size: CGSize(width: step, height: step)).image { output in
            let c = output.cgContext
            c.setFillColor(paper.cgColor)
            c.fill(CGRect(x: 0, y: 0, width: step, height: step))
            let line = UIColor(red: 0.27, green: 0.37, blue: 0.50, alpha: 0.16)
            c.setStrokeColor(line.cgColor)
            c.setFillColor(line.cgColor)
            c.setLineWidth(0.7)
            if style == .grid || style == .lined {
                c.move(to: CGPoint(x: 0, y: 0.5)); c.addLine(to: CGPoint(x: step, y: 0.5))
                if style == .grid {
                    c.move(to: CGPoint(x: 0.5, y: 0)); c.addLine(to: CGPoint(x: 0.5, y: step))
                }
                c.strokePath()
            } else if style == .dotted {
                c.fillEllipse(in: CGRect(x: step / 2 - 0.7, y: step / 2 - 0.7, width: 1.4, height: 1.4))
            }
        }
        return UIColor(patternImage: image)
    }
}

// Cubic pen paths in a ten-unit writing grid. Answer ink is separate from the
// student's PKDrawing, so re-scanning or erasing an answer cannot affect it.
@MainActor
enum AnswerScript {
    static let shapes: [Character: [[CGFloat]]] = [
        "0":[[4,0.3, 0,-1, -1,10, 2.3,10, 6.5,10, 7.7,0, 4,0.3]],
        "1":[[0,3, 1,2.4, 2,1, 3,0, 2.9,3, 2.8,7, 2.6,10],[0,10, 2,9.8, 4,10, 5,10]],
        "2":[[0,2.5, 1,-1.7, 8,-0.5, 5,4, 4,6, 1,8.5, 0,10, 2,9.6, 4,9.6, 6,10]],
        "3":[[0,1.3, 4,-1.4, 9,0.8, 2,4.6, 8,3.7, 6.8,12.8, 0,9]],
        "4":[[4,0, 2.6,2, 1,4, 0,6.4, 2,6.6, 5,6.3, 7,6.3],[5,2, 4.8,5, 4.8,7, 4.7,10]],
        "5":[[6,0, 4,0.3, 2,0, 1,0.3, 0.9,2, 0.6,3, 0.4,4.8, 7,-0.2, 8,12.6, 0,9]],
        "6":[[5,0, 1.6,0.6, -2,9.2, 2.3,10, 6.8,11, 7,2, 0.6,5.8]],
        "7":[[0,0.4, 1,0, 4,0.3, 6,0, 4,3, 2,7, 1.5,10],[1,5, 2,5, 4,4.9, 5,4.9]],
        "8":[[3,4.6, -4,1, 5,-2.2, 5.6,1.7, 6,4.6, -1,5.2, 0.3,8.5, 1.8,12, 8,9.5, 5.3,6.6, 4.6,5.8, 4,5.2, 3,4.6]],
        "9":[[5.6,2, 5,-2.6, -1,0.7, 0.4,4.6, 1.5,7, 4,5.1, 5.6,2, 5.6,5, 4.4,8, 3,10]],
        "/":[[5.8,0, 4,3, 1.5,7, 0,10]],
        "C":[[6,1.5, 3,-3, -2,4, 0.9,9, 2,11, 4.5,10, 6,8.5]],
        "y":[[0,3, 0,9, 4,9, 6,3, 6,10, 5,14, 0,12]],
        "x":[[0,3, 1,2, 4,9, 5.8,9.8],[5.8,2.7, 4,4, 2,8, 0,10]],
        "=":[[0,4, 2,4, 4,3.9, 6,3.8],[0,7, 2,7, 4,7, 6,6.9]],
        "-":[[0,5.5, 2,5.6, 4,5.5, 5.5,5.4]],
        "+":[[0,5.5, 2,5.5, 4,5.5, 6,5.5],[3,2, 3,4, 3,7, 3,9]],
        ".":[[0.4,9.6, 0.5,9.4, 0.6,9.6, 0.4,9.8]],
        "e":[[0,6.9, 8,6, 5.3,2, 2,3.7, -2,6, 0.5,12, 5.8,8.9]]
    ]

    static func advance(_ c: Character) -> CGFloat {
        if Calculus.digits.contains(c) { return 5.6 }
        if c == "." { return 3.6 }
        if c == " " { return 2.6 }
        return 8.7
    }

    static func placement(_ note: MathNote, row: InkRow, page: NotebookPage,
                          obstacles: [CGRect], visible: CGRect, sheet: CGSize) -> InkPlacement? {
        var script = note.value
        guard script.allSatisfy({ $0 == " " || shapes[$0] != nil || Calculus.digits.contains($0) }) else { return nil }
        if row.hasEqualsSuffix && script.hasPrefix("= ") { script.removeFirst(2) }
        if let name = note.isolatedVariable, row.hasEqualsSuffix, script.hasPrefix(name + " = ") {
            script.removeFirst(name.count + 3)
        }
        let source = row.bounds
        let units = script.reduce(CGFloat(2)) { $0 + advance($1) }
        let limit = max(100, min(sheet.width, visible.maxX) - max(0, visible.minX) - 24)
        let ordinary = row.tracks.map { $0.height }.filter { $0 >= 4 }.sorted()
        let usual = ordinary.isEmpty ? source.height : ordinary[ordinary.count / 2]
        let lineHeight = min(source.height, usual * 1.35)
        let size = min(38, max(12, lineHeight * 0.87))
        let height = min(size, limit * 10 / units)
        guard height >= 10 else { return nil }
        let width = units * height / 10
        let gap = max(9, height * 0.4)
        let old = (page.mathNotes ?? []).compactMap { $0.placement }.filter { $0.source != source }
        let blocked = obstacles + old.map { $0.frame }
        let edge = min(sheet.width - 6, max(source.maxX, visible.maxX - 8))
        let left = max(6, min(source.minX, edge - width))
        var options = [CGPoint(x: source.maxX + gap, y: source.midY - height / 2)]
        for i in 0..<24 {
            let offset = gap + CGFloat(i) * (height + gap)
            options.append(CGPoint(x: left, y: source.maxY + offset))
            options.append(CGPoint(x: left, y: source.minY - offset - height))
        }
        var fallback: CGRect?
        for origin in options {
            let box = CGRect(origin: origin, size: CGSize(width: width, height: height))
            guard box.minY >= 3, box.maxY < sheet.height - 3, box.maxX <= sheet.width - 3 else { continue }
            if blocked.contains(where: { $0.intersects(box.insetBy(dx: -4, dy: -4)) }) { continue }
            if fallback == nil { fallback = box }
            if visible.contains(box) { fallback = box; break }
        }
        guard let frame = fallback else { return nil }
        return InkPlacement(source: source, frame: frame, script: script, weight: min(4.5, max(1.5, height * 0.095)))
    }

    static func path(_ answer: InkPlacement) -> UIBezierPath {
        let path = UIBezierPath()
        let scale = answer.frame.height / 10
        var cursor: CGFloat = 0.6
        for (index, char) in answer.script.enumerated() {
            let lift = CGFloat((index * 7) % 5 - 2) * 0.09
            let raised = Calculus.digits.firstIndex(of: char)
            let glyph = raised.map { Character(String($0)) } ?? char
            let factor: CGFloat = raised == nil ? 1 : 0.58
            for points in shapes[glyph] ?? [] {
                func point(_ i: Int) -> CGPoint {
                    let y = points[i+1]
                    let x = cursor + factor * (points[i] + (10 - y) * 0.075)
                    return CGPoint(x: answer.frame.minX + scale * x, y: answer.frame.minY + scale * (y * factor + lift - (raised == nil ? 0 : 0.8)))
                }
                path.move(to: point(0))
                for i in stride(from: 2, to: points.count, by: 6) {
                    path.addCurve(to: point(i+4), controlPoint1: point(i), controlPoint2: point(i+2))
                }
            }
            cursor += advance(char)
        }
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.lineWidth = answer.weight
        return path
    }

    static var color: UIColor { UIColor(red: 0.10, green: 0.35, blue: 0.79, alpha: 1) }
}

@MainActor
final class AnswerCanvas: PKCanvasView {
    func replaceUndoably(_ next: PKDrawing) {
        let old = drawing
        let history = undoManager
        history?.registerUndo(withTarget:self) { target in target.replaceUndoably(old) }
        history?.disableUndoRegistration()
        drawing = next
        history?.enableUndoRegistration()
        delegate?.canvasViewDrawingDidChange?(self)
    }
    private let pageGrid = CAShapeLayer()
    private var previousFit: CGFloat = 0
    private var stripe = CGRect.null

    func setPaper(_ style: PaperStyle) {
        if pageGrid.superlayer == nil {
            layer.insertSublayer(pageGrid, at: 0)
            pageGrid.anchorPoint = .zero
            pageGrid.position = .zero
            pageGrid.zPosition = -1
        }
        self.style = style
        let size = sheetSize
        let y0 = max(0,floor((contentOffset.y/max(0.01,zoomScale)-512)/120)*120)
        let end = min(size.height,y0+bounds.height/max(0.01,zoomScale)+1280)
        stripe = CGRect(x:0,y:y0,width:size.width,height:max(0,end-y0))
        let path = UIBezierPath()
        let step: CGFloat = style == .lined ? 30 : 24
        let tint = UIColor(red: 0.28, green: 0.39, blue: 0.55, alpha: style == .dotted ? 0.30 : 0.145)
        if style == .grid || style == .lined {
            for y in stride(from: y0+0.5, to: end, by: step) {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
        }
        if style == .grid {
            for x in stride(from: CGFloat(0.5), to: size.width, by: step) {
                path.move(to: CGPoint(x: x, y: y0))
                path.addLine(to: CGPoint(x: x, y: end))
            }
        }
        if style == .dotted {
            for x in stride(from: step/2, to: size.width, by: step) {
                for y in stride(from: y0+step/2, to: end, by: step) {
                    path.append(UIBezierPath(ovalIn: CGRect(x: x-0.85, y: y-0.85, width: 1.7, height: 1.7)))
                }
            }
        }
        pageGrid.path = path.cgPath
        pageGrid.lineWidth = 0.68
        pageGrid.strokeColor = style == .dotted ? nil : tint.cgColor
        pageGrid.fillColor = style == .dotted ? tint.cgColor : nil
    }

    private let pdfLayer = CALayer()
    private var pdfData: Data?
    func setPDFBackground(_ data: Data?,size:CGSize) {
        guard data != pdfData else { return }; pdfData = data
        if pdfLayer.superlayer == nil { layer.insertSublayer(pdfLayer, above: pageGrid); pdfLayer.zPosition = -0.5; pdfLayer.anchorPoint = .zero; pdfLayer.position = .zero }
        pdfLayer.bounds = CGRect(origin:.zero,size:size)
        pdfLayer.contents = data.flatMap { UIImage(data: $0)?.cgImage }
        pdfLayer.contentsGravity = .resize
        setNeedsLayout()
    }
    private var entries: [MathNote] = []
    private let answerLayer = CALayer()
    func display(_ notes: [MathNote]) {
        let inline = notes.filter { $0.placement != nil }
        guard inline != entries else { return }
        let prior = entries.map(\.id)
        entries = inline
        if answerLayer.superlayer == nil {
            answerLayer.anchorPoint = .zero
            answerLayer.position = .zero
            answerLayer.zPosition = 20
            layer.addSublayer(answerLayer)
        }
        answerLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        for note in inline {
            guard let answer = note.placement else { continue }
            let line = CAShapeLayer()
            line.path = AnswerScript.path(answer).cgPath
            line.strokeColor = AnswerScript.color.cgColor
            line.fillColor = nil
            line.lineCap = .round
            line.lineJoin = .round
            line.lineWidth = answer.weight
            answerLayer.addSublayer(line)
            if !prior.contains(note.id) && !UIAccessibility.isReduceMotionEnabled {
                let animation = CABasicAnimation(keyPath: "strokeEnd")
                animation.fromValue = 0
                animation.toValue = 1
                animation.duration = min(1.1, 0.24 + Double(answer.script.count) * 0.06)
                animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                line.add(animation, forKey: "write")
            }
        }
        setNeedsLayout()
    }

    private var lastViewport: CGSize = .zero
    private var updatingLayout = false
    private var style: PaperStyle = .grid
    private(set) var sheetSize = SheetGeometry.standard
    var fixedSize: CGSize?
    var topClearance: CGFloat { safeAreaInsets.top + 66 }
    var bottomClearance: CGFloat { safeAreaInsets.bottom + 90 }

    func fitWidth() {
        guard bounds.width > 0 else { return }
        resize(to: SheetGeometry.fit(sheetSize, width: bounds.width), first: false)
        setNeedsLayout()
    }

    private func resize(to zoom: CGFloat, first: Bool) {
        let old = max(0.01, zoomScale)
        let anchor = (contentOffset.y + topClearance) / old
        setZoomScale(zoom, animated: false)
        let margin = SheetGeometry.margin(sheetSize, width: bounds.width, zoom: zoom)
        contentInset = UIEdgeInsets(top: topClearance, left: margin, bottom: bottomClearance + 64, right: margin)
        let y: CGFloat
        if first {
            let start = drawing.bounds.minY * zoom
            y = !drawing.strokes.isEmpty && start < topClearance ? -topClearance : 0
        } else {
            y = max(-topClearance, anchor * zoom - topClearance)
        }
        let bottom = max(-topClearance, sheetSize.height * zoom + contentInset.bottom - bounds.height)
        contentOffset = CGPoint(x: -margin, y: min(y, bottom))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, !updatingLayout else { return }
        updatingLayout = true
        defer { updatingLayout = false }
        let first = lastViewport == .zero
        if !isZooming && (first || lastViewport != bounds.size || (fixedSize != nil && fixedSize != sheetSize)) {
            let fitted = first || abs(zoomScale - previousFit) < 0.01
            let center = CGPoint(x: (contentOffset.x + lastViewport.width / 2) / zoomScale,
                                 y: (contentOffset.y + lastViewport.height / 2) / zoomScale)
            let size = fixedSize ?? SheetGeometry.blankSize(bounds.size)
            let oldZoom = zoomScale
            if sheetSize != size {
                if zoomScale != 1 { setZoomScale(1, animated: false) }
                sheetSize = size
                contentSize = size
                setPaper(style)
            }
            lastViewport = bounds.size
            previousFit = SheetGeometry.fit(sheetSize, width: bounds.width)
            maximumZoomScale = max(4, previousFit * 3)
            minimumZoomScale = previousFit / 2
            if fitted || fixedSize == nil {
                resize(to: previousFit, first: first)
            } else {
                if zoomScale != oldZoom { setZoomScale(oldZoom,animated:false) }
                let right = max(0, sheetSize.width * zoomScale - bounds.width)
                let bottom = max(-topClearance, sheetSize.height * zoomScale - bounds.height + bottomClearance)
                contentOffset = CGPoint(x: min(right, max(0, center.x * zoomScale - bounds.width / 2)),
                                        y: min(bottom, max(-topClearance, center.y * zoomScale - bounds.height / 2)))
            }
        }

        let margin = SheetGeometry.margin(sheetSize, width: bounds.width, zoom: zoomScale)
        let next = UIEdgeInsets(top: topClearance, left: margin, bottom: bottomClearance + 64, right: margin)
        if contentInset != next {
            let pinned = abs(contentOffset.y + contentInset.top) < 1
            contentInset = next
            if pinned && !isDragging { contentOffset.y = -topClearance }
        }
        if margin > 0 && abs(contentOffset.x + margin) > 0.25 { contentOffset.x = -margin }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let transform = CGAffineTransform(scaleX: zoomScale, y: zoomScale)
        let visible = CGRect(x:0,y:max(0,contentOffset.y/zoomScale),width:sheetSize.width,height:bounds.height/zoomScale).intersection(CGRect(origin:.zero,size:sheetSize))
        if !visible.isNull && !stripe.contains(visible) { setPaper(style) }
        pageGrid.setAffineTransform(transform)
        pdfLayer.setAffineTransform(transform)
        answerLayer.setAffineTransform(transform)
        CATransaction.commit()
    }
}
