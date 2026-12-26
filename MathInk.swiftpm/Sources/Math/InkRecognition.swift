import Foundation

// A provider may return several alternatives for a single image. Only the
// first result per pass counts as a vote. A lower-ranked result never votes.
struct InkSample {
    var heads: [String] = []
    var alternatives: [String] = []
    var all: [String] { heads + alternatives }
}

enum ReviewReason: Equatable {
    case disagreement(String,String)
    case subscriptInk
    case layout
    case uncertain

    var message: String {
        switch self {
        case .disagreement(let a,let b):
            if a.count+b.count <= 30 { return "Check \(a) or \(b)" }
            return "Check the competing readings"
        case .subscriptInk: return "Check the subscript. Indexed variables are unsupported."
        case .layout: return "Check how the symbols are grouped"
        case .uncertain: return "Check the handwriting"
        }
    }
}

struct InkReading {
    var choices: [String]
    private var advisory: String?
    var log: [String]
    var glyphs: [GlyphEvidence] = []
    private(set) var reasons: [ReviewReason] = []
    var hint: String? {
        get { reasons.first?.message ?? advisory }
        set { advisory = newValue }
    }

    init(choices: [String],hint: String? = nil,log: [String] = []) {
        self.choices = choices
        self.advisory = hint
        self.log = log
    }
    mutating func block(_ reason: ReviewReason) {
        if !reasons.contains(reason) { reasons.append(reason) }
    }
    var best: String { choices.first ?? "" }
    var approved: String? {
        guard hint == nil else { return nil }
        guard let value = choices.first, !value.isEmpty else { return nil }
        return value
    }

    mutating func promote(_ text: String) {
        choices.removeAll { $0 == text }
        choices.insert(text, at: 0)
    }

    // Compare aligned digits even if more than one changed. A flat OCR
    // transcript may omit a caret, so compare corresponding positions.
    mutating func checkDigits(against other: String) {
        let lhs = best.filter { $0 != "^" }
        let rhs = other.filter { $0 != "^" }
        guard !lhs.isEmpty, lhs.count == rhs.count, lhs != rhs else { return }
        let changes = zip(lhs, rhs).filter { $0.0 != $0.1 }
        guard let first = changes.first,
              changes.allSatisfy({ $0.0.isNumber && $0.1.isNumber }) else { return }
        if !choices.contains(other) { choices.insert(other, at: min(1, choices.count)) }
        let samePair = changes.allSatisfy { $0.0 == first.0 && $0.1 == first.1 }
        block(samePair ? .disagreement(String(first.0),String(first.1)) : .disagreement(best,other))
        log.append("Digit conflict · " + best + " / " + other)
    }

    mutating func attachEquation(_ previous: InkReading) {
        guard let request = approved, let name = PageAlgebra.variable(request) else { return }
        log.append("Equation above · " + previous.best)
        log.append(contentsOf:previous.log)
        if let source = previous.approved, PageAlgebra.solved(source,for:name) != nil {
            promote(source + "\n" + request)
        } else {
            if PageAlgebra.solved(previous.best,for:name) != nil { promote(previous.best + "\n" + request) }
            hint = "Check the equation in " + name + " above"
        }
    }

    mutating func attach(_ source: InkReading) {
        if InkBinding.request(best), let assignment = source.approved, InkBinding.value(assignment) != nil {
            log.append("Assignment above · " + assignment)
            promote(assignment + "\n" + best)
            return
        }
        guard Calculus.needsDefinition(best) else { return }
        log.append("Function above · " + source.log.joined(separator: "\n"))
        guard let definition = source.approved, InkCandidates.isDefinition(definition),
              !definition.hasSuffix("=") else {
            hint = source.hint ?? "Check the function above"
            if InkCandidates.isDefinition(source.best) { promote(source.best + "\n" + best) }
            return
        }
        promote(definition + "\n" + best)
    }
}

// P13: exact multi-reader agreement, not a blanket confidence reduction.
// Scores are heuristic gates, not calibrated probabilities of correctness.
enum ExactConsensus {
    static func accepts(_ candidate: LayoutDecoder.Candidate, strokes: Int,
                        proposed: String, heads: [String], shape: String,
                        joint: String, jointStrong: Bool, separated: Bool,
                        blocked: Bool, mode: String) -> Bool {
        guard mode != "Precise", !blocked, separated, !candidate.needsReview,
              !candidate.unsupportedLayout, candidate.covers(strokes),
              !candidate.evidence.isEmpty, candidate.weakest >= 0.75,
              candidate.minimumMargin >= 0.35, proposed.hasSuffix("="),
              proposed.dropLast().contains(where: { $0.isNumber }),
              proposed.dropLast().allSatisfy({ "0123456789+-×÷*/^().".contains($0) }),
              !heads.isEmpty, heads.allSatisfy({ $0 == proposed }),
              shape == proposed || (jointStrong && joint == proposed) else { return false }
        return candidate.evidence.allSatisfy { g in
            g.source == .geometry || (g.compactLabel == g.label && g.compactScore >= 0.70)
        }
    }
}

// Small isolated strokes are often below the resolution of line OCR.
// Only use distinctive pen paths, and leave ambiguous symbols for review.
enum StrokeFeatures {
    static func normalized(_ points: [CGPoint]) -> [CGPoint] {
        guard let first = points.first else { return [] }
        var minX = first.x, minY = first.y, maxX = first.x, maxY = first.y
        for p in points {
            minX = min(minX,p.x); maxX = max(maxX,p.x)
            minY = min(minY,p.y); maxY = max(maxY,p.y)
        }
        let width = max(0.01, maxX - minX), height = max(0.01, maxY - minY)
        return points.map { CGPoint(x: ($0.x - minX) / width, y: ($0.y - minY) / height) }
    }

    // Open 4 drawn in one stroke: a dip on the left, a rising arm,
    // then a full downstroke on the right. A simple 1 lacks the dip.
    static func openFour(_ points: [CGPoint]) -> Bool {
        var p = normalized(points)
        guard p.count >= 4 else { return false }
        if p[0].y > p[p.count - 1].y { p.reverse() }
        guard let start = p.first, let end = p.last,
              start.x < 0.35, start.y < 0.25, end.x > 0.58, end.y > 0.82,
              let dip = p.firstIndex(where: { $0.x < 0.46 && $0.y > 0.36 && $0.y < 0.78 }),
              let top = p[dip...].firstIndex(where: { $0.x > 0.64 && $0.y < 0.22 }) else { return false }
        return p[top...].allSatisfy { $0.x > 0.52 }
    }

    static func fiveOrSix(_ points: [CGPoint]) -> String? {
        var p = normalized(points)
        guard p.count >= 6 else { return nil }
        if p[0].y > p[p.count - 1].y { p.reverse() }
        guard let start = p.first, let end = p.last,
              start.y < 0.25, start.x > 0.53, end.x < 0.47,
              let left = p.firstIndex(where: { $0.x < 0.27 && $0.y > 0.28 }),
              let right = p[left...].firstIndex(where: { $0.x > 0.78 && $0.y > 0.42 }) else { return nil }
        let bottom = p.firstIndex(where: { $0.y > 0.86 })
        if let bottom, bottom < right, end.y > 0.28, end.y < 0.74,
           p[..<bottom].contains(where: { hypot($0.x - end.x, $0.y - end.y) < 0.2 }) {
            return "6"
        }
        if let bottom, bottom >= right, end.y > 0.77,
           p[left...right].contains(where: { $0.y < 0.63 && $0.x < 0.43 }) {
            return "5"
        }
        return nil
    }

    static func digit(_ points: [CGPoint], in box: CGRect) -> String? {
        guard points.count > 1, box.height > 2 else { return nil }
        let p = normalized(points)
        guard let start = p.first, let end = p.last else { return nil }
        if openFour(points) { return "4" }
        if box.width < box.height * 0.32 && abs(end.y - start.y) > 0.82 { return "1" }
        guard p.count >= 5, box.width < box.height * 1.95 else { return nil }
        if let digit = fiveOrSix(points) { return digit }
        let close = hypot(end.x - start.x, end.y - start.y)
        let middle = p.filter { $0.y > 0.32 && $0.y < 0.68 }
        if close < 0.38 && middle.contains(where: { $0.x < 0.22 }) &&
           middle.contains(where: { $0.x > 0.78 }) &&
           !middle.contains(where: { $0.x > 0.32 && $0.x < 0.68 }) { return "0" }
        guard start.y < 0.42 && end.y > 0.72 else { return nil }
        if start.x > 0.7 && end.x < 0.42 &&
            p.contains(where: { $0.y < 0.2 && $0.x < 0.35 }) &&
            p.contains(where: { $0.x > 0.78 && $0.y > 0.48 && $0.y < 0.9 }) { return "5" }
        guard start.x < 0.48 else { return nil }
        if let turn = p.firstIndex(where: { $0.x > 0.69 && $0.y < 0.41 }) {
            let tail = p[turn...]
            // Require a rising arch and a low left turn before the final foot.
            if end.x > 0.63 && start.y > 0.08 &&
                tail.contains(where: { $0.x < 0.32 && $0.y > 0.72 }) { return "2" }
            if end.x < 0.5 && tail.contains(where: { $0.x < 0.52 && $0.y > 0.32 && $0.y < 0.64 })
                && tail.contains(where: { $0.x > 0.7 && $0.y > 0.54 && $0.y < 0.91 }) { return "3" }
        }
        return nil
    }

    static func parenthesis(_ points: [CGPoint], box: CGRect, opening: Bool) -> Bool {
        guard points.count >= 4, box.height > box.width * 1.15 else { return false }
        let p = normalized(points)
        guard let a = p.first, let b = p.last, abs(a.y - b.y) > 0.74 else { return false }
        let middle = p.filter { $0.y > 0.25 && $0.y < 0.75 }
        if opening { return min(a.x,b.x) > 0.48 && middle.contains { $0.x < 0.18 } }
        return max(a.x,b.x) < 0.52 && middle.contains { $0.x > 0.82 }
    }
}

struct InkRecognition {
    let boxes: [CGRect]
    let paths: [[CGPoint]]
    let trailingEquals: Bool
    typealias Provider = ([Int]) async -> InkSample

    private func tracedDigits(_ indices: [Int]) -> String? {
        guard !indices.isEmpty, indices.count <= 3 else { return nil }
        var digits = ""
        var edge: CGFloat?
        for i in indices.sorted(by: { boxes[$0].midX < boxes[$1].midX }) {
            if let edge, boxes[i].minX < edge - boxes[i].height * 0.24 { return nil }
            guard let digit = StrokeFeatures.digit(paths[i], in: boxes[i]) else { return nil }
            digits += digit
            edge = boxes[i].maxX
        }
        return digits
    }

    private func withSuffix(_ text: String) -> String {
        trailingEquals && !text.hasSuffix("=") ? text + "=" : text
    }

    private func trigParts(_ order: [Int]) -> ([Int], [Int])? {
        guard order.count >= 5, let close = order.last,
              StrokeFeatures.parenthesis(paths[close], box: boxes[close], opening: false) else { return nil }
        for k in 2...min(6, order.count - 3) {
            let i = order[k]
            if StrokeFeatures.parenthesis(paths[i], box: boxes[i], opening: true) &&
                abs(boxes[i].midY - boxes[close].midY) < max(boxes[i].height, boxes[close].height) * 0.6 {
                return (Array(order.prefix(k)), Array(order.dropFirst(k+1).dropLast()))
            }
        }
        return nil
    }

    // Two diagonal strokes through the same centre are useful evidence
    // when a whole-line recognizer drops the multiplication sign or x.
    private func crossedX(_ order: [Int]) -> (Int, Int)? {
        func slope(_ i: Int) -> CGFloat? {
            let box = boxes[i]
            guard let a = paths[i].first, let b = paths[i].last,
                  min(box.width, box.height) > 2,
                  abs(b.x - a.x) > box.width * 0.66,
                  abs(b.y - a.y) > box.height * 0.66 else { return nil }
            let slope = (b.y - a.y) / (b.x - a.x)
            guard abs(slope) > 0.4 && abs(slope) < 2.6 else { return nil }
            return slope
        }
        for (i,j) in zip(order,order.dropFirst()) {
            let a = boxes[i], b = boxes[j]
            let h = max(a.height,b.height)
            guard min(a.height,b.height) > h * 0.48, abs(a.midY - b.midY) < h * 0.3,
                  abs(a.midX - b.midX) < h * 0.32, let u = slope(i), let v = slope(j), u * v < 0
            else { continue }
            return (i,j)
        }
        return nil
    }

    private func dottedSine(_ indices: [Int]) -> Bool {
        guard indices.count == 4, let first = indices.first, let last = indices.last else { return false }
        let s = normalizedPath(first)
        guard let start = s.first, let end = s.last,
              start.x > 0.56 && start.y < 0.30 && end.x < 0.35 && end.y > 0.70,
              s.contains(where: { $0.x < 0.25 && $0.y < 0.49 }),
              s.contains(where: { $0.x > 0.7 && $0.y > 0.51 }) else { return false }
        let n = normalizedPath(last)
        guard let left = n.first, let right = n.last, left.x < 0.4, right.x > 0.65,
              right.y > 0.67, n.contains(where: { $0.y < 0.32 && $0.x > 0.25 }) else { return false }
        let pair = [boxes[indices[1]], boxes[indices[2]]].sorted { $0.height < $1.height }
        let dot = pair[0], stem = pair[1]
        return stem.height > stem.width * 1.9 && dot.height < stem.height * 0.42 &&
            dot.width < stem.height * 0.48 && dot.midY < stem.minY &&
            abs(dot.midX - stem.midX) < stem.height * 0.57
    }

    private func normalizedPath(_ index: Int) -> [CGPoint] {
        StrokeFeatures.normalized(paths[index])
    }

    private func consensus(_ sample: InkSample) -> [String] {
        let heads = sample.heads.map(InkCandidates.preferred).filter { !$0.isEmpty }
        if let agreed = heads.first(where: { value in heads.filter { $0 == value }.count >= 2 }) {
            return [agreed] + sample.all
        }
        return sample.all
    }

    func read(using provider: Provider) async -> InkReading {
        guard !boxes.isEmpty, boxes.count == paths.count, boxes.count <= 220 else {
            return InkReading(choices: [], hint: "Choose a shorter line")
        }
        let start = ProcessInfo.processInfo.systemUptime
        let whole = await provider(Array(boxes.indices))
        let ocrDone = ProcessInfo.processInfo.systemUptime
        guard !Task.isCancelled else { return InkReading(choices: [], hint: "Cancelled") }
        if trailingEquals, UserDefaults.standard.string(forKey:"mathlink.recognitionMode") == "Auto",
           !UserDefaults.standard.bool(forKey:"mathlink.compactDisabled"), Glyph7.enabled,
           EquationNet.enabled, EquationNet.useExpanded, paths.count <= 40,
           LayoutDecoder(boxes:boxes,paths:paths).aligned,
           let arithmetic = Arithmetic14(boxes:boxes,paths:paths).read(whole), !Task.isCancelled {
            return arithmetic
        }
        var base = await standardReading(whole: whole, using: provider)
        guard !Task.isCancelled else { return InkReading(choices:[],hint:"Cancelled") }
        guard boxes.count <= 64 else { base.block(.uncertain); return base }
        let decoder = LayoutDecoder(boxes: boxes, paths: paths)
        var postponed: [LayoutDecoder.Candidate] = []
        func finish(_ reading: InkReading) -> InkReading {
            var result = reading
            if !postponed.isEmpty { reconcileCompact(postponed, whole: whole, result: &result) }
            return result
        }
        if decoder.aligned && !UserDefaults.standard.bool(forKey:"mathlink.compactDisabled") {
            let begin = ProcessInfo.processInfo.systemUptime
            let compact = decoder.structuredCandidates()
            if decoder.modern {
                let decoded = ProcessInfo.processInfo.systemUptime
                var result = resolve(compact,whole:whole,initial:base)
                let end = ProcessInfo.processInfo.systemUptime
                result.log.append(String(format:"ms · whole OCR %.1f · shapes and crops %.1f · layout %.1f · decision %.1f",
                                         (ocrDone-start)*1000,(begin-ocrDone)*1000,(decoded-begin)*1000,(end-decoded)*1000))
                return result
            }
            if base.best.isEmpty {
                // Preserve the legacy primary when it has a candidate;
                // a new uncorroborated guess must not displace it.
                postponed = compact
            } else {
                reconcileCompact(compact, whole: whole, result: &base)
            }
            // Two independent visual paths plus a complete, high-margin
            // compact reading make expensive joint inference unnecessary.
            if let first = compact.first, base.approved == withSuffix(first.text),
               first.weakest >= 0.97, first.minimumMargin >= 0.70,
               !first.text.contains("5"), !first.text.contains("6"),
               whole.heads.map({ withSuffix(InkCandidates.preferred($0)) }).contains(base.best) {
                base.log.append("Compact consensus · RowNet skipped")
                return base
            }
        }
        guard boxes.count <= 40 else { return finish(base) }
        // This nonisolated async method runs outside the UI actor.
        if UserDefaults.standard.bool(forKey: "mathlink.rowNetDisabled") {
            base.log.append("RowNet off")
            return finish(base)
        }
        guard let network = RowNet.shared else {
            base.log.append("RowNet unavailable · using the original recognizer")
            return finish(base)
        }
        let line = PenLine(boxes: boxes, paths: paths)
        guard let joint = line.jointCandidate(using: network) else {
            base.log.append("Full-row RowNet skipped · layout or symbols")
            return finish(base)
        }
        let text = withSuffix(joint.text)
        base.log.append("RowNet 102M v5 · " + text + " · minimum score " + String(format: "%.3f", joint.weakest))
        let prior = base.best
        if !base.choices.contains(text) { base.choices.insert(text, at: min(1, base.choices.count)) }
        if prior.isEmpty {
            base.hint = base.hint ?? "Check the neural reading"
            if joint.weakest >= 0.80, let pen = line.read(), withSuffix(pen.text) == text,
               base.hint == "Check the handwriting" { base.hint = nil }
            return finish(base)
        }
        let shapes = line.read().map { withSuffix($0.text) }
        // Do not turn an unverified model-only reading into a calculation.
        if joint.weakest >= 0.75 && shapes == text && !(base.hint?.hasPrefix("Check the competing") ?? false) {
            if prior == text {
                if base.hint == "Check the symbols" { base.hint = nil }
            } else if base.hint == "Check the handwriting" || base.hint == "Only part of the line was read" ||
                        prior.contains("→") || prior.contains("➜") {
                base.promote(text)
                base.hint = nil
            }
        }
        if joint.weakest >= 0.80 { base.checkDigits(against: text) }
        // A single isolated variable is often transcribed as an ordinary
        // letter or punctuation by OCR. Require independent shape evidence.
        if PageAlgebra.variable(text) != nil, shapes == text, joint.weakest >= 0.90,
           prior != text, !prior.contains(where: { $0.isNumber }), !prior.contains("/"),
           base.hint != "Check the competing readings", !(base.hint?.hasPrefix("Check the subscript") ?? false) {
            base.promote(text)
            base.hint = nil
        }
        return finish(base)
    }

    // Only the final admission check may write an answer. A different
    // transcription is still a conflict if its numerical value happens to match.
    private func resolve(_ candidates: [LayoutDecoder.Candidate], whole: InkSample,
                         initial: InkReading) -> InkReading {
        var result = initial
        let old = result.best
        func remember(_ text: String) {
            guard !text.isEmpty, !result.choices.contains(text) else { return }
            result.choices.append(text)
        }
        let valid = candidates.filter { !$0.unsupportedLayout && InkGrammar.plausible($0.text) }
        let line = PenLine(boxes: boxes, paths: paths)
        let pen = line.read()
        let shape = pen.map { withSuffix($0.text) } ?? ""
        let heads = whole.heads.map { withSuffix(InkCandidates.preferred($0)) }.filter { $0 != "=" && !$0.isEmpty }
        if let top = candidates.first, top.needsReview {
            result.block(.layout)
            if !top.unsupportedLayout && !InkGrammar.plausible(top.text) {
                let raw = withSuffix(top.text)
                result.glyphs = top.evidence
                result.log.append(EquationNet.version + " draft · " + raw)
                if heads.isEmpty || result.best.isEmpty { result.promote(raw) }
                else { remember(raw) }
                for c in valid.prefix(3) { remember(withSuffix(c.text)) }
                return result
            }
        }
        if let top = candidates.first, top.unsupportedLayout {
            result.block(.subscriptInk)
            remember(withSuffix(top.text))
            return result
        }
        let best = valid.first
        let proposed = best.map { withSuffix($0.text) } ?? ""
        let separated: Bool
        if let first = best, let next = valid.dropFirst().first {
            separated = first.score - next.score >= 1.0
        } else { separated = true }
        for c in valid.prefix(5) { remember(withSuffix(c.text)) }
        remember(shape)
        if let best {
            result.glyphs = best.evidence
            if let runner = valid.dropFirst().first {
                result.log.append("Next layout · " + runner.text + String(format:" · gap %.2f",best.score-runner.score))
            }
            let reader = best.rowRead ? EquationNet.version + " equations · " : "P7 layout · "
            result.log.append(reader + proposed + String(format:" · minimum %.3f · margin %.3f",best.weakest,best.minimumMargin))
        }
        let strong = best.map { $0.weakest >= 0.90 && $0.minimumMargin >= 0.55 && separated } ?? false
        // A narrow vertical mark has independent path evidence as a 1
        // only within a complete numeric expression. Preserve ambiguous letters.
        let dual = best.map { candidate in
            separated && candidate.evidence.allSatisfy { g in
                if g.probability >= 0.98 && g.corroboration >= 0.90 { return true }
                guard g.label == "1", g.ids.count == 1, let i = g.ids.first,
                      g.probability >= 0.95, g.compactLabel == "1", g.compactScore >= 0.85,
                      boxes[i].width < 0.20*boxes[i].height else { return false }
                return StrokeFeatures.digit(paths[i],in:boxes[i]) == "1"
            }
        } ?? false
        let simple = proposed.contains(where: { $0.isNumber }) && proposed.allSatisfy { "0123456789+-×/^=()".contains($0) }
        let crossing = best?.evidence.contains { $0.label == "+" && $0.source == .geometry } == true
        let stacked = !SpatialInk.stacks(boxes).isEmpty
        func compatible(_ text: String, _ target: String) -> Bool {
            if text == target { return true }
            var source = text
            if crossing && target == proposed {
                source = source.replacingOccurrences(of:"→",with:"+").replacingOccurrences(of:"➜",with:"+")
            }
            // Vision often omits exponent height and brackets around single terms.
            if source == target || (target.contains("^") && source == target.filter { $0 != "^" }) { return true }
            if stacked && target.contains(")/(") {
                let compact = target.filter { $0 != "(" && $0 != ")" }
                if compact == source && target.filter({ "+-×".contains($0) }).isEmpty { return true }
                if source.dropLast(trailingEquals ? 1 : 0).allSatisfy({ $0.isNumber }) &&
                   source == compact.filter({ $0 != "/" }) { return true }
            }
            if target.hasPrefix("∫"), ["s","j"].contains(String(source.prefix(1))) {
                return source.dropFirst() == target.dropFirst() || source.dropFirst() == target.dropFirst().filter { $0 != "^" }
            }
            return false
        }
        let matchedHead = !heads.isEmpty && heads.allSatisfy { compatible($0,proposed) }
        let cleanPen = pen?.strong == true && shape == proposed
        let priorIsMath = !old.isEmpty && InkGrammar.plausible(old)
        var joint: RowNet.Candidate?
        // No heavy row inference for an already corroborated high-margin read.
        if !dual && !(strong && (matchedHead || cleanPen)) && boxes.count <= 40 && !stacked &&
            !UserDefaults.standard.bool(forKey:"mathlink.rowNetDisabled"), let net = RowNet.shared {
            let start = ProcessInfo.processInfo.systemUptime
            joint = line.jointCandidate(using:net)
            if let j = joint {
                let ms = (ProcessInfo.processInfo.systemUptime-start)*1000
                let option = withSuffix(j.text)
                result.log.append("RowNet · " + option + String(format:" · minimum %.3f · %.1f ms",j.weakest,ms))
                remember(option)
            }
        }
        guard !Task.isCancelled else { return InkReading(choices:[],hint:"Cancelled") }
        let jointText = joint.map { withSuffix($0.text) } ?? ""
        let definiteJoint = (joint?.weakest ?? 0) >= 0.90
        let supported = cleanPen || matchedHead || (definiteJoint && jointText == proposed)
        let canPrefer = best.map { $0.weakest >= 0.40 && $0.minimumMargin > 0 } ?? false
        // With no OCR votes, prefer the full stroke transcript as an
        // editable draft. The automatic-answer gates below still apply.
        let fullRow = best?.rowRead == true
        let draft = fullRow && heads.isEmpty && !stacked
        if !proposed.isEmpty && (draft || old.isEmpty || !priorIsMath || strong ||
            (canPrefer && (initial.approved == nil || supported))) {
            result.promote(proposed)
        } else if old.isEmpty && !jointText.isEmpty { result.promote(jointText) }
        if result.best.isEmpty { result.block(.uncertain); return result }
        let chosen = result.best
        let numeric = chosen.contains(where:{ $0.isNumber }) && chosen.allSatisfy { "0123456789+-×÷*/^=.()".contains($0) }
        // Retain every primary OCR conflict, including two votes from the
        // same image. Never count alternate OCR guesses as votes.
        for head in heads where !compatible(head,chosen) {
            if InkGrammar.plausible(head) && (head.contains(where: { $0.isNumber }) || PageAlgebra.variable(head) != nil) {
                remember(head)
                result.block(.disagreement(chosen,head))
            }
        }
        if !shape.isEmpty && pen?.strong == true && !compatible(shape,chosen) &&
            InkGrammar.plausible(shape) && (numeric || shape.contains(where: { $0.isNumber })) {
            result.block(.disagreement(chosen,shape))
        }
        if definiteJoint && !compatible(jointText,chosen) && InkGrammar.plausible(jointText) {
            result.block(.disagreement(chosen,jointText))
        }
        if chosen != proposed && strong && !compatible(proposed,chosen) {
            result.block(.disagreement(chosen,proposed))
        }
        if chosen == proposed, let best {
            for g in best.evidence where g.source == .cnn || g.source == .sequence {
                if let c = g.compactLabel, c != g.label, c.isNumber, g.label.isNumber, g.compactScore >= 0.80 {
                    result.block(.disagreement(String(g.label),String(c)))
                }
            }
            // Prefer ambiguity over a silent crop disagreement or missing layout.
            let weakLegacy = ["Check the handwriting","Check the neural reading","Check the symbols",
                              "Only part of the line was read","Check the numerator and denominator",
                              "Check the stacked fraction","Check the full fraction","Check the raised digits"]
            let recoverable = initial.hint == nil || weakLegacy.contains(initial.hint ?? "")
            let variable = PageAlgebra.variable(proposed) != nil && shape == proposed
            let balanced = UserDefaults.standard.string(forKey: "mathlink.recognitionMode") ?? "Balanced"
            let corroborated = balanced != "Precise" && simple && separated && matchedHead && cleanPen
                && best.weakest >= 0.86 && best.minimumMargin >= 0.45
                && result.reasons.isEmpty
            // Both readers must independently choose the same complete row
            // and stroke boundaries. A contradiction always keeps the review.
            let agreement = balanced != "Precise" && best.sequenceAgreement && separated &&
                simple && !stacked && !best.needsReview && result.reasons.isEmpty &&
                (heads.isEmpty || matchedHead) && proposed.count <= 18 &&
                proposed.allSatisfy { "0123456789+-^=".contains($0) } &&
                !proposed.dropLast(trailingEquals ? 1 : 0).contains("=")
            let exactConsensus = ExactConsensus.accepts(best, strokes: boxes.count,
                proposed: proposed, heads: heads, shape: cleanPen ? shape : "",
                joint: jointText, jointStrong: definiteJoint, separated: separated,
                blocked: !result.reasons.isEmpty, mode: balanced)
            let enough = (strong && supported) || (dual && (simple || variable)) || corroborated || agreement || exactConsensus
            if exactConsensus { result.log.append("P13 · exact multi-reader agreement") }
            if agreement { result.log.append("P12 · equation and symbol readers agree") }
            if corroborated && !strong { result.log.append("P11 corroborated arithmetic") }
            if enough && recoverable && (old.isEmpty || compatible(old,chosen) || !priorIsMath || initial.hint != nil) {
                if initial.hint == "Check the raised digits" && !old.isEmpty && !compatible(old,chosen) {
                    result.block(.layout)
                } else { result.hint = nil }
            } else if chosen != old || ((numeric || fullRow) && !enough) {
                result.block(separated ? .uncertain : .layout)
            }
            if simple && !separated { result.block(.layout) }
        } else if numeric || chosen != old || fullRow {
            // Without a matching full segmentation, a solvable string alone
            // is insufficient to approve handwritten numbers.
            result.block(.uncertain)
        }
        if EquationNet.enabled && best == nil && !boxes.isEmpty { result.block(.uncertain) }
        if stacked && !chosen.contains("/") { result.block(.layout) }
        if !InkGrammar.plausible(chosen) { result.block(.layout) }
        result.choices = Array(result.choices.prefix(8))
        return result
    }

    private func reconcileCompact(_ candidates: [LayoutDecoder.Candidate], whole: InkSample,
                                  result: inout InkReading) {
        guard let first = candidates.first else { return }
        let candidate = withSuffix(first.text)
        let hadPrimary = !result.best.isEmpty
        let choices = candidates.prefix(5).map { withSuffix($0.text) }
        for text in choices.reversed() where !result.choices.contains(text) {
            result.choices.insert(text, at:min(1,result.choices.count))
        }
        result.log.append("Compact 71K · " + candidate + " · minimum " +
                          String(format:"%.3f",first.weakest) + " · margin " +
                          String(format:"%.3f",first.minimumMargin))
        if first.unsupportedLayout {
            if first.weakest >= 0.85 { result.hint = "Check the subscript; indexed variables are not supported" }
            return
        }
        guard InkGrammar.plausible(candidate) else { return }
        let heads = whole.heads.map { withSuffix(InkCandidates.preferred($0)) }
        let flattened = candidate.replacingOccurrences(of:"^",with:"")
        let corroborated = heads.contains(candidate) || (candidate.contains("^") && heads.contains(flattened))
        let competing = candidates.dropFirst().first(where: { InkGrammar.plausible($0.text) && $0.text != first.text })
        let separated = competing.map { first.score - $0.score >= 1.0 } ?? true
        let strong = first.weakest >= 0.90 && first.minimumMargin >= 0.50 && separated
        // Even a model-only reading at 98% may be wrong. Never auto-approve
        // solely because the compact model is confident.
        let compatibleHeads = heads.allSatisfy { $0 == candidate || (candidate.contains("^") && $0 == flattened) }
        let arrowHeads = heads.map { $0.replacingOccurrences(of:"→",with:"+").replacingOccurrences(of:"➜",with:"+") }
        if strong && candidate.contains("+"), !heads.isEmpty, arrowHeads.allSatisfy({ $0 == candidate }),
           heads != arrowHeads, result.hint != "Check the digits" {
            let crossing = boxes.indices.contains { i in
                boxes.indices.contains { j in
                    j>i && boxes[i].intersects(boxes[j]) &&
                    PenSymbols.match([paths[i],paths[j]],box:boxes[i].union(boxes[j]),labels:"+")?.distance == 0.2
                }
            }
            if crossing { result.promote(candidate); result.hint = nil; return }
        }
        if !hadPrimary {
            result.promote(candidate)
            result.hint = strong && corroborated && compatibleHeads ? nil : "Check the compact reading"
            return
        }
        if strong && corroborated && compatibleHeads && candidate.contains("^") &&
           result.best == flattened && result.hint != "Check the raised digits" {
            result.promote(candidate)
            result.hint = nil
        }
        // A plausible competing digit reading is enough to abstain, even
        // when it is not strong enough to promote. Never average away a
        // disagreement in a numerical value.
        if first.weakest >= 0.65 && first.minimumMargin >= 0.20 {
            result.checkDigits(against:candidate)
        }
        if strong {
            if result.best == candidate {
                if corroborated && ["Check the handwriting","Check the symbols","Only part of the line was read"].contains(result.hint ?? "") {
                    result.hint = nil
                }
            } else {
                let prior = result.best
                result.checkDigits(against:candidate)
                if corroborated && ["Check the handwriting","Only part of the line was read"].contains(result.hint ?? "") {
                    result.promote(candidate)
                    result.hint = "Check the reconstructed expression"
                } else if result.hint == nil {
                    let old = InkMathReview.review(prior)
                    let new = InkMathReview.review(candidate)
                    if old.answer != new.answer || prior.contains("=") != candidate.contains("=") ||
                       InkCandidates.isDefinition(prior) || Calculus.needsDefinition(prior) {
                        result.hint = "Check the competing readings"
                    }
                }
            }
        }
        // Treat flat OCR as evidence for the digits, not for their height.
        // Any different valid digit sequence must remain in review.
        for head in heads { result.checkDigits(against:head) }
        if result.choices.count > 8 { result.choices = Array(result.choices.prefix(8)) }
    }

    private func standardReading(whole: InkSample, using provider: Provider) async -> InkReading {
        let order = boxes.indices.sorted { boxes[$0].midX < boxes[$1].midX }
        let line = PenLine(boxes: boxes, paths: paths)
        let pen = line.read()
        if Task.isCancelled { return InkReading(choices: [], hint: "Cancelled") }
        if let pen, pen.strong, var direct = directReading(pen.text, sample: whole) {
            for head in InkCandidates.rank(whole.heads, trailingEquals: trailingEquals) {
                direct.checkDigits(against: head)
            }
            return direct
        }
        if pen == nil, let ids = line.integralBody() {
            return await croppedIntegral(ids, whole: whole, provider: provider)
        }
        var result = await readText(whole, order: order, provider: provider)
        if let pen {
            let candidate = withSuffix(pen.text)
            result.log.append("Pen shapes · " + candidate)
            if !result.choices.contains(candidate) { result.choices.insert(candidate, at: min(1, result.choices.count)) }
            if pen.strong, result.best == candidate, result.hint == "Two readings disagree" { result.hint = nil }
            if result.best == candidate && !pen.strong && whole.heads.isEmpty && result.hint == nil {
                // Preserve a power recovered from the individual runs, or
                // a fraction verified separately above and below the bar.
                if !candidate.contains("^") && !candidate.contains(")/(") { result.hint = "Check the symbols" }
            }
            result.checkDigits(against: candidate)
        }
        return result
    }

    // Rescue partial OCR only when the sign and the trailing differential
    // were both found in the ink. Cropping here prevents the tall ∫ from
    // masquerading as a baseline digit or swallowing a nearby exponent.
    private func croppedIntegral(_ ids: [Int], whole: InkSample, provider: Provider) async -> InkReading {
        let child = InkRecognition(boxes: ids.map { boxes[$0] }, paths: ids.map { paths[$0] }, trailingEquals: false)
        let body = await child.read { part in await provider(part.map { ids[$0] }) }
        let ranked = InkCandidates.rank(consensus(whole), trailingEquals: trailingEquals)
        var result = InkReading(choices: ranked, hint: "Check the integrand")
        result.log = ["Integral sign and dx · " + whole.heads.joined(separator: " | ")] + body.log
        guard !body.best.isEmpty, !body.best.contains("="), !body.best.contains("∫") else { return result }
        let candidate = withSuffix("∫" + body.best + "dx")
        result.promote(candidate)
        guard body.approved != nil, let answer = InkMathReview.review(candidate).answer else { return result }
        if let first = ranked.first, first.hasPrefix("∫"), let other = InkMathReview.review(first).answer, other != answer {
            return result
        }
        result.hint = nil
        return result
    }

    private func directReading(_ pen: String, sample: InkSample) -> InkReading? {
        let expression = withSuffix(pen)
        let words = InkCandidates.rank(consensus(sample), trailingEquals: trailingEquals)
        let log = ["Pen shapes · " + pen, "Whole line · " + sample.heads.joined(separator: " | ")]
        var result = InkReading(choices: words,log: log)
        let first = result.best
        result.promote(expression)
        if first == expression || first.isEmpty { return result }
        if pen.hasPrefix("∫") || pen.hasPrefix("d/dx") {
            // A whole-line read may contain extra enclosing parentheses or
            // use S for an integral sign. Require the same body in that case.
            if pen.hasPrefix("∫") && ["s","j"].contains(String(first.prefix(1))) &&
                first.dropFirst() == expression.dropFirst() { return result }
            if (first.hasPrefix("∫") || first.hasPrefix("d/dx")),
               let a = InkMathReview.review(first).answer, let b = InkMathReview.review(expression).answer {
                if a != b && first != expression.replacingOccurrences(of: "^", with: "") {
                    result.hint = "Check the calculus expression"
                }
                return result
            }
        }
        // Never override a conflicting explicit power, numeric assignment or
        // another complete reading of the same operation without review.
        let flattened = expression.replacingOccurrences(of: "^", with: "")
        if pen.contains("^") && first == flattened { return result }
        if pen.contains("^") && first.contains("^") { result.hint = "Check the raised digits"; return result }
        if InkBinding.value(pen) != nil && InkBinding.value(first) != nil {
            result.hint = "Check the value of x"
            return result
        }
        if pen == "dy/dx" || pen.contains(")/(") {
            if first.contains("/"), first != expression {
                let plain = first.filter { $0 != "(" && $0 != ")" }
                let intended = expression.filter { $0 != "(" && $0 != ")" }
                if plain != intended { result.hint = "Check the fraction" }
            }
            return result
        }
        if InkCandidates.isDefinition(pen) && InkCandidates.isDefinition(first) && !pen.contains("^") {
            result.hint = "Check the function above"
            return result
        }
        let isFunction = InkCandidates.functions.contains { pen.hasPrefix($0) }
        if isFunction && first.allSatisfy({ $0.isNumber || $0 == "=" }) { return result }
        if InkBinding.request(pen) && first.contains("x") { return nil }
        if !pen.contains("^") && !isFunction && !pen.contains("x") && !pen.contains("y") &&
            !pen.contains("+") && !pen.contains("×") { return nil }
        if let a = InkMathReview.review(first).answer, let b = InkMathReview.review(expression).answer, a != b {
            result.hint = "Two readings disagree"
        }
        return result
    }

    private func readText(_ whole: InkSample, order: [Int], provider: Provider) async -> InkReading {
        let raw = consensus(whole)
        let ranked = InkCandidates.rank(raw, trailingEquals: trailingEquals)
        var result = InkReading(choices: ranked)
        result.log = ["Whole line · " + whole.heads.joined(separator: " | ")]
        let stacks = SpatialInk.stacks(boxes)
        let reserved = Set(stacks.flatMap { $0.indices })
        let raised = SpatialInk.elevated(boxes, excluding: reserved)
        let internalEquals = !SpatialInk.equalsPairs(boxes).isEmpty
        result.log.append("Raised strokes · \(raised.sorted())    Fractions · \(stacks.count)")
        guard !Task.isCancelled else { return InkReading(choices: [], hint: "Cancelled") }

        if let stack = stacks.first {
            guard stacks.count == 1, stack.indices.count == boxes.count || !raised.isEmpty ||
                  boxes[stack.bar].minX <= boxes[order[0]].minX + boxes[stack.bar].width * 0.2 else {
                result.hint = "Check the stacked fraction"
                return result
            }
            let top = await provider(stack.upper.sorted())
            let bottom = await provider(stack.lower.sorted())
            result.log.append("Above bar · " + top.heads.joined(separator: " | "))
            result.log.append("Below bar · " + bottom.heads.joined(separator: " | "))
            let evidence = PenLine(boxes: boxes, paths: paths).stackEvidence(stack, log: &result.log)
            result.log.append("Stroke crops · " + (evidence.upper ?? "?") + " / " + (evidence.lower ?? "?"))
            let above = [evidence.upper].compactMap { $0 } + top.all
            let below = [evidence.lower].compactMap { $0 } + bottom.all
            guard let prefix = InkCandidates.fraction(upper: above, lower: below, combined: whole.heads) else {
                result.hint = "Check the numerator and denominator"
                return result
            }
            let rest = order.filter { !reserved.contains($0) }
            if rest.isEmpty {
                result.promote(withSuffix(prefix))
                func conflicts(_ shape: String?, _ sample: InkSample) -> Bool {
                    guard let shape, let first = sample.heads.first else { return false }
                    let head = InkCandidates.clean(first)
                    if shape == head { return false }
                    if !head.isEmpty && head.allSatisfy({ $0.isNumber }) { return true }
                    return ["dy", "dx", "d"].contains(head) && head != shape
                }
                let cropped = InkCandidates.fraction(upper: top.heads, lower: bottom.heads, combined: whole.heads)
                if let cropped, cropped != prefix {
                    let other = withSuffix(cropped)
                    if !result.choices.contains(other) { result.choices.append(other) }
                    result.hint = "Check the fraction"
                }
                if conflicts(evidence.upper, top) || conflicts(evidence.lower, bottom) {
                    result.hint = "Check the fraction"
                }
            } else if prefix == "d/dx", rest.allSatisfy({ boxes[$0].midX > boxes[stack.bar].maxX }) {
                let ids = rest.sorted()
                let child = InkRecognition(boxes: ids.map { boxes[$0] }, paths: ids.map { paths[$0] }, trailingEquals: false)
                let suffix = await child.read { part in await provider(part.map { ids[$0] }) }
                if let text = suffix.approved { result.promote(withSuffix(prefix + text)) }
                else { result.hint = "Check the expression after d/dx" }
            } else { result.hint = "Check the full fraction" }
            return result
        }

        let trig = ranked.filter { text in InkCandidates.functions.contains(where: { text.hasPrefix($0) }) }
        let parts = trigParts(order)
        if let first = trig.first, !trig.contains(where: { $0 != first && $0.prefix(3) != first.prefix(3) }) {
            result.promote(first)
            if !raised.isEmpty && !first.contains("°") && !first.contains("^") {
                result.hint = "Check the angle or degree sign"
            }
            if InkMathReview.review(first).answer != nil || first.hasPrefix("tan") { return result }
        }
        if let (prefix, argument) = parts, !internalEquals {
            let names = await provider(prefix.sorted())
            let args = await provider(argument.sorted())
            result.log.append("Function · " + names.heads.joined(separator: " | "))
            result.log.append("Angle · " + args.heads.joined(separator: " | "))
            let name = names.all.prefix(4).compactMap(InkCandidates.functionName).first
                ?? (dottedSine(prefix) ? "sin" : nil)
            let numbers = args.all.map(InkCandidates.preferred).filter { text in
                !text.isEmpty && text.allSatisfy { "0123456789.-°".contains($0) }
            }
            if let name, let angle = numbers.first ?? tracedDigits(argument) {
                result.promote(withSuffix(name + "(" + angle + ")"))
                if !raised.isEmpty && !angle.contains("°") { result.hint = "Check the angle" }
                if let digits = tracedDigits(argument), angle != digits { result.hint = "Check the angle" }
                return result
            }
            if result.best.allSatisfy({ $0.isNumber || $0 == "=" }) {
                result.hint = "Check the function before the brackets"
                return result
            }
        }

        if !raised.isEmpty {
            return await powers(order, raised: raised, whole: whole, result: result, provider: provider)
        }

        if let pair = crossedX(order), !result.best.contains("x"), !result.best.contains("×"), !result.best.contains("*") {
            let mark = boxes[pair.0].union(boxes[pair.1])
            let left = order.filter { boxes[$0].midX < mark.minX }
            let right = order.filter { boxes[$0].midX > mark.maxX }
            let expected: Int = boxes.count - 2
            let recovered: Int = left.count + right.count
            if !internalEquals, !left.isEmpty, !right.isEmpty, recovered == expected {
                let lhs = await provider(left.sorted())
                let rhs = await provider(right.sorted())
                let a = tracedDigits(left) ?? lhs.heads.first.map(InkCandidates.preferred)
                let b = tracedDigits(right) ?? rhs.heads.first.map(InkCandidates.preferred)
                if let a, let b, !a.isEmpty, !b.isEmpty, a.allSatisfy({ $0.isNumber }), b.allSatisfy({ $0.isNumber }) {
                    result.promote(withSuffix(a + "×" + b))
                    result.log.append("Crossed strokes between two numbers")
                    return result
                }
            }
            result.hint = "Check the x or multiplication sign"
            return result
        }
        let trace = tracedDigits(order)
        if let trace, ranked.isEmpty { result.promote(withSuffix(trace)) }
        if let trace, !ranked.isEmpty, result.best != withSuffix(trace) &&
            result.best.allSatisfy({ $0.isNumber || $0 == "=" }) {
            result.choices.append(withSuffix(trace))
            result.hint = "Check the digits"
        }
        if result.best.isEmpty { result.hint = "Check the handwriting"; return result }
        let heads = Set(whole.heads.map(InkCandidates.preferred))
        if heads.count > 1 && heads.count == whole.heads.count && heads.allSatisfy({ text in
            !text.isEmpty && text.allSatisfy { "0123456789×÷*/+-=.^()x".contains($0) }
        }) { result.hint = "Two readings disagree" }
        if let hint = InkCandidates.conflict(result.best, strokes: boxes.count, hasEquals: internalEquals, heads: whole.all) {
            result.hint = hint
        }
        return result
    }

    private func powers(_ order: [Int], raised: Set<Int>, whole: InkSample, result original: InkReading,
                        provider: Provider) async -> InkReading {
        var result = original
        result.hint = "Check the raised digits"
        var runs: [[Int]] = []
        for i in order {
            if let last = runs.last?.last, raised.contains(last) == raised.contains(i) {
                runs[runs.count - 1].append(i)
            } else { runs.append([i]) }
        }
        guard runs.count >= 2, runs.count <= 17, !raised.contains(order[0]) else { return result }
        var exponents: [String] = []
        var text = ""
        var missing = false
        var conflict = false
        let flat = InkCandidates.rank(consensus(whole), trailingEquals: false)
        let observed = flat.first ?? ""
        var explicit: [String] = []
        let components: [String] = observed.components(separatedBy: "^")
        for component in components.dropFirst() {
            let value: Substring = component.prefix { ch in ch.isNumber }
            explicit.append(String(value))
        }
        let expected = runs.filter { raised.contains($0[0]) }.count
        for run in runs {
            guard !Task.isCancelled else { return result }
            let high = raised.contains(run[0])
            let trace = tracedDigits(run)
            let sample = await provider(run.sorted())
            let tokens = InkCandidates.rank(consensus(sample), trailingEquals: false)
            let label = high ? "Exponent" : "Baseline"
            let values = sample.heads.joined(separator: " | ")
            let shape = trace ?? "–"
            result.log.append("\(label) · \(values)   path \(shape)")
            if high {
                let numeric = tokens.compactMap { item -> String? in
                    let normalized = item.replacingOccurrences(of: "o", with: "0").replacingOccurrences(of: "l", with: "1")
                    guard normalized.allSatisfy({ $0.isNumber }), let n = Int(normalized),
                          (0...12).contains(n), String(n) == normalized else { return nil }
                    return normalized
                }
                let observed = numeric.first
                if let trace, let observed, observed != trace { conflict = true }
                let written = expected == explicit.count ? explicit[exponents.count] : nil
                guard let digits = trace ?? observed ?? written, let value = Int(digits), (0...12).contains(value) else {
                    if let direct = flat.first, direct.contains("^") { result.promote(withSuffix(direct)) }
                    return result
                }
                exponents.append(digits)
                text += "^" + digits
            } else {
                if let trace, let first = tokens.first, first.allSatisfy({ $0.isNumber }), trace != first { conflict = true }
                if let token = trace ?? tokens.first, !token.isEmpty {
                    text += token
                } else { missing = true }
            }
        }
        let baseCount = order.count - raised.count
        let restored = flat.prefix(3).compactMap { InkCandidates.restore($0, powers: exponents, baseCount: baseCount) }
        var selected: String?
        if !missing && !text.isEmpty { selected = InkCandidates.preferred(text) }
        if let repaired = restored.first {
            if let prior = selected, prior != repaired {
                let numeric = prior.allSatisfy { $0.isNumber || $0 == "^" }
                if numeric || InkCandidates.isDefinition(prior) { conflict = true }
            }
            if selected == nil || !InkCandidates.isDefinition(selected ?? "") { selected = repaired }
        }
        if !explicit.isEmpty {
            if explicit != exponents { conflict = true }
            else if selected == nil || selected == observed { selected = observed }
            else { conflict = true }
        }
        guard let chosen = selected, chosen.contains("^") else { return result }
        result.promote(withSuffix(chosen))
        let eq = !SpatialInk.equalsPairs(boxes).isEmpty
        if eq && !chosen.contains("=") { return result }
        if !conflict { result.hint = nil }
        return result
    }
}

// Keep the insertion decision independent of SwiftUI and the task lifetime.
enum AutoDecision: Equatable {
    case answer(problem: String, value: String)
    case review(String)

    static func evaluate(_ scan: InkReading) -> AutoDecision {
        if let hint = scan.hint { return .review(hint) }
        guard let expression = scan.approved else { return .review("Check the handwriting") }
        if expression == "y=" || expression == "f(x)=" { return .review("Finish the function") }
        if expression == "dy/dx=" { return .review("Write y = … above this line") }
        let report: MathReport = InkMathReview.review(expression)
        if expression.hasSuffix("="), report.issueLine == nil, let answer = report.answer {
            return .answer(problem: report.problem, value: answer)
        }
        if expression.hasPrefix("∫") || expression.hasPrefix("d/dx") || Calculus.needsDefinition(expression) {
            return .review(report.detail)
        }
        if report.detail.hasPrefix("Give x") { return .review("Give x a value or finish the equation") }
        if report.detail.contains("undefined") { return .review(report.detail) }
        let preview: String = String(expression.prefix(25))
        return .review("Check “\(preview)”")
    }
}

// An explicit tap can insert a calculated candidate. Never treat a draft as an
// approved transcript, use it for page bindings, or save it while writing.
struct AnswerDraft: Equatable, Sendable {
    let expression: String
    let problem: String
    let value: String

    static func choices(for scan: InkReading, mode: String) -> [AnswerDraft] {
        guard mode != "Precise", !scan.reasons.contains(.subscriptInk),
              case .review = AutoDecision.evaluate(scan) else { return [] }
        var result = [AnswerDraft]()
        var seen = Set<String>()
        for text in scan.choices.prefix(8) {
            guard text.count <= 36, text.last == "=", text.contains(where: { $0.isNumber }),
                  text.dropLast().allSatisfy({ "0123456789.+-*/×÷^()".contains($0) }),
                  seen.insert(text).inserted, InkGrammar.plausible(text) else { continue }
            let report = InkMathReview.review(text)
            guard report.issueLine == nil, let value = report.answer, !value.isEmpty else { continue }
            result.append(AnswerDraft(expression:text, problem:report.problem, value:value))
            if result.count == 3 { break }
        }
        return result
    }
}

// A user-initiated single-digit change only affects the temporary result.
// Keep the original operators and grouping, and recalculate before insertion.
extension AnswerDraft {
    var digitOffsets: [Int] {
        let text = Array(expression)
        return text.indices.filter { text[$0].isNumber }
    }

    func marking(_ offset: Int) -> String {
        var text = Array(expression)
        guard text.indices.contains(offset), text[offset].isNumber else { return expression }
        text[offset] = "□"
        return String(text)
    }

    func changing(_ offset: Int, to digit: Int) -> AnswerDraft? {
        var text = Array(expression)
        guard (0...9).contains(digit), text.indices.contains(offset),
              text[offset].isNumber else { return nil }
        text[offset] = Character(String(digit))
        let updated = String(text)
        guard InkGrammar.plausible(updated) else { return nil }
        let report = InkMathReview.review(updated)
        guard report.issueLine == nil, let value = report.answer, !value.isEmpty else { return nil }
        return AnswerDraft(expression:updated, problem:report.problem, value:value)
    }
}
