import Foundation

/// Small, real-ink trained classifier: 256 raster features + 8 stroke features.
/// The frozen exported int8 layers are decoded once and reused. No bundle accessor.
struct CompactGlyphNet: Sendable {
    struct Hypothesis: Sendable {
        let token: Character
        let probability: Double
    }
    private struct Layer: Sendable {
        let input: Int
        let output: Int
        let weights: [Float]
        let bias: [Float]
        func call(_ x: [Float], relu: Bool) -> [Float] {
            var z = bias
            z.withUnsafeMutableBufferPointer { dest in
                weights.withUnsafeBufferPointer { w in
                    for i in 0..<input where x[i] != 0 {
                        let a = x[i]
                        let start = i * output
                        for j in 0..<output { dest[j] += a * w[start+j] }
                    }
                }
            }
            return relu ? z.map { max(0,$0) } : z
        }
    }
    static let alphabet = Array("0123456789xy+-=∫df()/")
    private let layers: [Layer]
    static let shared: CompactGlyphNet? = {
        guard let data = CompactGlyphWeights.data else { return nil }
        return CompactGlyphNet(data)
    }()
    init?(_ data: Data) {
        guard data.count == 73612, data.prefix(4) == Data("MLG6".utf8) else { return nil }
        var result: [Layer] = []
        var cursor = 4
        for (a,b) in [(264,192),(192,96),(96,21)] {
            func number() -> Float {
                let bits = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: cursor, as: UInt32.self) }
                cursor += 4
                return Float(bitPattern: UInt32(littleEndian: bits))
            }
            let bias = (0..<b).map { _ in number() }
            let scale = (0..<b).map { _ in number() }
            guard bias.allSatisfy({ $0.isFinite }), scale.allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
            var weights = [Float]()
            weights.reserveCapacity(a*b)
            for i in 0..<(a*b) {
                weights.append(Float(Int8(bitPattern: data[cursor+i])) * scale[i % b])
            }
            cursor += a*b
            result.append(Layer(input:a,output:b,weights:weights,bias:bias))
        }
        guard cursor == data.count else { return nil }
        layers = result
    }
    static func features(_ paths: [[CGPoint]]) -> [Float]? {
        guard !paths.isEmpty, paths.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.x.isFinite && $0.y.isFinite } }) else { return nil }
        let all = paths.flatMap { $0 }
        guard let minX = all.map(\.x).min(), let maxX = all.map(\.x).max(),
              let minY = all.map(\.y).min(), let maxY = all.map(\.y).max() else { return nil }
        let w = max(0.01,maxX-minX), h = max(0.01,maxY-minY)
        var x = [Float](repeating:0,count:256)
        // Matches the Python raster: positive coordinates, round-half-up.
        let normalized = paths.map { $0.map { CGPoint(x:($0.x-minX)/w,y:($0.y-minY)/h) } }
        var length: CGFloat = 0
        for path in normalized {
            for i in path.indices {
                let a = path[i], b = path[min(i+1,path.count-1)]
                let dx = (b.x-a.x)*15, dy = (b.y-a.y)*15
                length += hypot(b.x-a.x,b.y-a.y)
                let steps = max(1,Int(ceil(max(abs(dx),abs(dy)))))
                for j in 0...steps {
                    let t = CGFloat(j)/CGFloat(steps)
                    let px = max(0,min(15,Int(floor(a.x*15+t*dx+0.500000001))))
                    let py = max(0,min(15,Int(floor(a.y*15+t*dy+0.500000001))))
                    x[py*16+px] = 1
                }
            }
        }
        guard let a = normalized.first?.first, let b = normalized.last?.last else { return nil }
        x += [Float(max(-1,min(1,log(w/h)/3))), Float(min(paths.count,4))/4,
              Float(a.x),Float(a.y),Float(b.x),Float(b.y),
              Float(min(1,hypot(a.x-b.x,a.y-b.y)/sqrt(2))),Float(min(1,length/8))]
        return x
    }
    func logits(_ x: [Float]) -> [Float]? {
        guard x.count == 264 else { return nil }
        var z = x
        for (i,layer) in layers.enumerated() {
            guard !Task.isCancelled else { return nil }
            z = layer.call(z,relu:i < layers.count-1)
        }
        return z.allSatisfy { $0.isFinite } ? z : nil
    }
    func classify(_ paths: [[CGPoint]]) -> [Hypothesis] {
        guard let x = Self.features(paths), let z = logits(x), let peak = z.max() else { return [] }
        let exps = z.map { exp(Double($0-peak)/CompactGlyphWeights.temperature) }
        let sum = exps.reduce(0,+)
        return Self.alphabet.indices.map { Hypothesis(token:Self.alphabet[$0], probability:exps[$0]/sum) }
            .sorted { $0.probability > $1.probability }
    }
}

/// Learned prior on whether two nearby strokes share a symbol. Used as
/// soft evidence only; scale-normalized, never deletes a stroke.
enum StrokeMerge {
    static func probability(_ first: CGRect,_ second: CGRect) -> Double {
        let a = first.midX <= second.midX ? first : second
        let b = first.midX <= second.midX ? second : first
        let wa = max(1,a.width), ha = max(1,a.height), wb = max(1,b.width), hb = max(1,b.height)
        let unit = max(wa,ha,wb,hb,1)
        let ox = max(0,min(a.maxX,b.maxX)-max(a.minX,b.minX))
        let oy = max(0,min(a.maxY,b.maxY)-max(a.minY,b.minY))
        let gx = max(0,max(a.minX,b.minX)-min(a.maxX,b.maxX))
        let gy = max(0,max(a.minY,b.minY)-min(a.maxY,b.maxY))
        let x: [Double] = [Double(abs(a.midX-b.midX)/unit),Double(abs(a.midY-b.midY)/unit),
            Double(ox/min(wa,wb)),Double(oy/min(ha,hb)),Double(gx/unit),Double(gy/unit),
            Double(min(wa,wb)/max(wa,wb)),Double(min(ha,hb)/max(ha,hb)),
            Double(min(wa,ha)/max(wa,ha)),Double(min(wb,hb)/max(wb,hb))]
        let z = zip(x,StrokeMergeWeights.coefficients).reduce(StrokeMergeWeights.intercept) { $0 + $1.0*$1.1 }
        return 1/(1+exp(-z))
    }
}

/// Stroke IDs refer to the input row with its trailing equals removed.
/// Scores describe isolated groups, not the probability that an answer is correct.
struct GlyphEvidence {
    enum Source: String { case geometry, cnn, compact, sequence }
    let label: Character
    let ids: [Int]
    let source: Source
    let probability: Double
    let margin: Double
    let corroboration: Double
    let compactLabel: Character?
    let compactScore: Double
    var description: String {
        let reference = source == .sequence ? " · CNN " : " · P6 "
        let other = compactLabel.map { reference + String($0) + String(format:" %.2f", compactScore) } ?? ""
        return "\(ids) \(label) · \(source.rawValue)" + String(format:" %.2f · margin %.2f",probability,margin) + other
    }
    func mapped(_ indices: [Int]) -> GlyphEvidence {
        GlyphEvidence(label:label,ids:ids.map { indices[$0] },source:source,probability:probability,
                      margin:margin,corroboration:corroboration,compactLabel:compactLabel,compactScore:compactScore)
    }
    static func mark(_ label: Character,_ ids: [Int]) -> GlyphEvidence {
        GlyphEvidence(label:label,ids:ids,source:.geometry,probability:1,margin:1,corroboration:1,
                      compactLabel:nil,compactScore:0)
    }
}

struct LayoutDecoder {
    struct Candidate {
        var text: String
        let score: Double
        var evidence: [GlyphEvidence]
        let unsupportedLayout: Bool
        var rowRead = false
        var needsReview = false
        // Retain the row model's evidence on exact agreement. Previously only
        // the glyph classifier's probabilities survived deduplication.
        var sequenceAgreement = false
        func agreesWithSequence(_ row: Candidate, strokes: Int) -> Bool {
            guard text == row.text, !unsupportedLayout, !row.unsupportedLayout,
                  !needsReview, !row.needsReview, covers(strokes), row.covers(strokes),
                  evidence.count == row.evidence.count, !evidence.isEmpty else { return false }
            for (glyph, context) in zip(evidence, row.evidence) {
                guard glyph.label == context.label, glyph.ids.sorted() == context.ids.sorted() else { return false }
                if glyph.source == .geometry && context.source == .geometry { continue }
                guard glyph.source == .cnn, context.source == .sequence,
                      glyph.probability >= 0.92, glyph.margin >= 0.78,
                      context.probability >= 0.58, context.margin >= 0.30,
                      context.compactLabel == glyph.label else { return false }
            }
            return true
        }
        var weakest: Double { evidence.map { $0.probability }.min() ?? 0 }
        var minimumMargin: Double { evidence.map { $0.margin }.min() ?? 0 }
        var support: Double { evidence.map { $0.corroboration }.min() ?? 0 }
        func covers(_ n: Int) -> Bool { evidence.flatMap { $0.ids }.sorted() == Array(0..<n) }
        func appending(_ rhs: Candidate) -> Candidate {
            Candidate(text:text+rhs.text,score:score+rhs.score,evidence:evidence+rhs.evidence,
                      unsupportedLayout:unsupportedLayout || rhs.unsupportedLayout)
        }
    }
    private struct Token {
        let glyph: GlyphEvidence
        let box: CGRect
        var label: Character { glyph.label }
    }
    private struct State {
        var tokens: [Token] = []
        var score = 0.0
        var used: UInt64 = 0
    }
    let boxes: [CGRect]
    let paths: [[CGPoint]]
    var modern: Bool = Glyph7.enabled && Glyph7.shared != nil
    var aligned: Bool {
        boxes.count == paths.count && !boxes.isEmpty && paths.indices.allSatisfy { i in
            !paths[i].isEmpty && paths[i].allSatisfy { p in
                p.x.isFinite && p.y.isFinite && boxes[i].insetBy(dx:-2,dy:-2).contains(p)
            }
        }
    }

    private func geometry(_ ids: [Int], box: CGRect) -> Character? {
        if ids.count == 2 {
            if SpatialInk.equals(boxes[ids[0]],boxes[ids[1]]) { return "=" }
            if PenSymbols.match(ids.map { paths[$0] },box:box,labels:"+")?.distance == 0.2 { return "+" }
        }
        if ids.count == 1, let a = paths[ids[0]].first, let b = paths[ids[0]].last,
           box.width > 3*max(1,box.height), abs(b.x-a.x) > box.width*0.75,
           abs(a.y-b.y) < box.width*0.17 { return "-" }
        return nil
    }

    /// Disjoint bars become ordered components. Reject overlapping owners,
    /// ambiguous juxtaposition and unassigned marks instead of dropping ink.
    func structuredCandidates(depth: Int = 0) -> [Candidate] {
        guard depth < 3, aligned, boxes.count <= 64, !Task.isCancelled else { return [] }
        let stacks = SpatialInk.stacks(boxes).sorted { boxes[$0.bar].midX < boxes[$1.bar].midX }
        // Parts such as the "1+" before a fraction aren't standalone
        // expressions. Applying whole-line grammar here would erase the plus.
        guard !stacks.isEmpty else { return depth == 0 ? candidates() : glyphCandidates() }
        let all = stacks.flatMap { $0.indices }
        let reserved = Set(all)
        guard stacks.count <= 4, all.count == reserved.count else { return [] }
        func crop(_ ids: [Int]) -> [Candidate] {
            guard !ids.isEmpty else { return [] }
            let decoder = LayoutDecoder(boxes:ids.map { boxes[$0] }, paths:ids.map { paths[$0] }, modern:modern)
            return decoder.structuredCandidates(depth:depth+1).prefix(6).map { original in
                var c = original
                c.evidence = c.evidence.map { $0.mapped(ids) }
                return c
            }
        }
        var segments = [[Candidate]]()
        var pending = Set(boxes.indices.filter { !reserved.contains($0) })
        var right = -CGFloat.infinity
        for stack in stacks {
            let bar = boxes[stack.bar]
            guard bar.minX > right, !Task.isCancelled else { return [] }
            let left = pending.filter { boxes[$0].midX < bar.minX }.sorted()
            guard !pending.contains(where:{ bar.minX...bar.maxX ~= boxes[$0].midX }) else { return [] }
            if !left.isEmpty {
                let segment = crop(left).filter { candidate in
                    guard let last = candidate.text.last, "+-×/=".contains(last) else { return false }
                    return segments.isEmpty || candidate.text.first.map { "+-×/=".contains($0) } == true
                }
                guard !segment.isEmpty else { return [] }
                segments.append(segment)
                pending.subtract(left)
            } else if !segments.isEmpty { return [] }
            let above = crop(stack.upper.sorted()), below = crop(stack.lower.sorted())
            var fractions = [Candidate]()
            for a in above.prefix(3) {
                for b in below.prefix(3) {
                    guard !a.unsupportedLayout, !b.unsupportedLayout,
                          let text = InkCandidates.fraction(upper:[a.text],lower:[b.text],combined:[]) else { continue }
                    if text.contains("d") && (stacks.count > 1 || !segments.isEmpty) { continue }
                    if text == "dy/dx" && !pending.isEmpty { continue }
                    let evidence = a.evidence + [.mark("/",[stack.bar])] + b.evidence
                    fractions.append(Candidate(text:text,score:a.score+b.score,evidence:evidence,unsupportedLayout:false))
                }
            }
            guard !fractions.isEmpty else { return [] }
            segments.append(fractions)
            right = bar.maxX
        }
        if !pending.isEmpty { segments.append(crop(pending.sorted())) }
        var beam = [Candidate(text:"",score:0,evidence:[],unsupportedLayout:false)]
        for (index,segment) in segments.enumerated() {
            var next = [Candidate]()
            for prefix in beam {
                for tail in segment {
                    if index == segments.count-1 && !pending.isEmpty && prefix.text != "d/dx" {
                        guard let first = tail.text.first, "+-×/=".contains(first) else { continue }
                    }
                    next.append(prefix.appending(tail))
                }
            }
            beam = Array(next.sorted { $0.score > $1.score }.prefix(18))
        }
        return beam.filter { $0.covers(boxes.count) }
    }

    private func link(_ a: CGRect,_ b: CGRect) -> Double {
        let h = max(a.height,b.height,4)
        let overlap = min(a.maxX,b.maxX) - max(a.minX,b.minX)
        let fraction = overlap / max(1,min(a.width,b.width))
        let yGap = max(a.minY,b.minY) - min(a.maxY,b.maxY)
        guard (fraction > 0.22 && yGap < 0.20*h) ||
              (fraction > -0.10 && abs(a.midX-b.midX)<0.20*h &&
               min(a.height,b.height)<0.45*h && yGap<0.45*h) else { return 0 }
        return StrokeMerge.probability(a,b)
    }

    private func options(_ ids: [Int], net: CompactGlyphNet) -> [(Token,Double)] {
        let frame = ids.map { boxes[$0] }.reduce(CGRect.null) { $0.union($1) }
        if let mark = geometry(ids,box:frame) {
            return [(Token(glyph:.mark(mark,ids.sorted()),box:frame),0)]
        }
        var prior = 0.0
        for k in ids.indices.dropFirst() {
            let p = ids.prefix(k).map { link(boxes[$0],boxes[ids[k]]) }.max() ?? 0
            guard p >= 0.16 else { return [] }
            prior += 0.50*log(p) - 0.68
        }
        let ink = ids.sorted().map { paths[$0] }
        let old = net.classify(ink)
        let scores = modern ? (Glyph7.shared?.classify(ink) ?? []) : old
        var tokens = [(Token,Double)]()
        for (rank,h) in scores.prefix(3).enumerated() {
            if h.token == "=" || h.probability < 0.025 { continue }
            let other = scores.first(where:{ $0.token != h.token })?.probability ?? 0
            let support = modern ? old.first(where:{ $0.token == h.token })?.probability ?? 0 : 0
            let g = GlyphEvidence(label:h.token,ids:ids.sorted(),source:modern ? .cnn : .compact,
                                  probability:h.probability,margin:rank == 0 ? h.probability-other : 0,
                                  corroboration:support,compactLabel:old.first?.token,compactScore:old.first?.probability ?? 0)
            tokens.append((Token(glyph:g,box:frame),prior + log(h.probability)))
        }
        return tokens
    }

    func candidates() -> [Candidate] {
        let legacy = glyphCandidates()
        guard modern, EquationNet.enabled, paths.count >= 2, paths.count <= 64,
              aligned, SpatialInk.stacks(boxes).isEmpty, !Task.isCancelled,
              let network = EquationNet.shared else { return legacy }
        let contextual = network.decode(self)
        guard let first = contextual.first else { return legacy }
        let row = contextual.first(where:{ InkGrammar.plausible($0.text) })
        let old = legacy.first(where:{ InkGrammar.plausible($0.text) })
        var combined = [Candidate]()
        var seen = Set<String>()
        let uncertainPosition = legacy.first?.unsupportedLayout == true || first.unsupportedLayout
        func include(_ c: Candidate,_ score: Double) {
            if seen.insert(c.text).inserted {
                let flag = uncertainPosition || !InkGrammar.plausible(c.text)
                combined.append(Candidate(text:c.text,score:score,evidence:c.evidence,
                    unsupportedLayout:c.unsupportedLayout,rowRead:true,needsReview:flag))
            }
        }
        // Show a clear but unfinished or unsupported transcript for editing.
        // Its syntax must never be repaired just to obtain an automatic answer.
        if !InkGrammar.plausible(first.text), !first.unsupportedLayout,
           first.minimumMargin > 0 || first.weakest >= 0.35 {
            include(first,0)
        }
        guard let row else { return combined + legacy }
        // Preserve the glyph path on agreement, particularly for an isolated
        // power or two operands. Keep contrary readings for human review.
        if let old, old.text == row.text || (paths.count<=4 && old.weakest>=0.97 && old.support>=0.88) {
            include(old,0)
            if EquationNet.useExpanded, !uncertainPosition, first.text == old.text,
               legacy.first?.text == old.text, combined.first?.text == old.text,
               old.agreesWithSequence(first,strokes:paths.count) {
                combined[0].sequenceAgreement = true
            }
        }
        for c in contextual where InkGrammar.plausible(c.text) {
            let offset = combined.first.map { $0.text != row.text ? 1.1 : 0.0 } ?? 0
            include(c,c.score-row.score-offset)
        }
        for c in legacy {
            let delta = c.score-(old?.score ?? 0)
            include(c,min(-1.1,delta-1.1))
        }
        return Array(combined.prefix(16))
    }

    /// A state owns strokes, not a prefix of an x-sorted list. Permit a pair
    /// to bridge two intervening strokes, and evaluate each group just once.
    func glyphCandidates() -> [Candidate] {
        guard aligned, boxes.count <= 64, SpatialInk.stacks(boxes).isEmpty,
              let net = CompactGlyphNet.shared else { return [] }
        let order = boxes.indices.sorted { i,j in
            boxes[i].midX == boxes[j].midX ? i<j : boxes[i].midX<boxes[j].midX
        }
        let n = order.count, width = 18
        var lattice = Array(repeating:[State](),count:n+1)
        lattice[0] = [State()]
        var cache = [UInt64:[(Token,Double)]]()
        var mates = [Int:Int]()
        for (a,b) in SpatialInk.equalsPairs(boxes) { mates[a] = b; mates[b] = a }
        for i in 0..<n {
            guard !Task.isCancelled else { return [] }
            let active = lattice[i].sorted { $0.score > $1.score }.prefix(width)
            if active.isEmpty { continue }
            for state in active {
                let remaining = Array(order.lazy.filter { state.used & (1 << $0) == 0 }.prefix(4))
                guard let first = remaining.first else { continue }
                var groups = (1...remaining.count).map { Array(remaining.prefix($0)) }
                if let mate = mates[first] { groups = [[first,mate]] }
                else if modern {
                    for id in remaining.dropFirst(2) where link(boxes[first],boxes[id]) > 0.35 {
                        groups.append([first,id])
                    }
                }
                for ids in groups {
                    if mates[first] == nil && ids.contains(where:{ mates[$0] != nil }) { continue }
                    let mask = ids.reduce(UInt64(0)) { $0 | (UInt64(1) << $1) }
                    guard mask & state.used == 0 else { continue }
                    if cache[mask] == nil { cache[mask] = options(ids,net:net) }
                    guard let entries = cache[mask], !entries.isEmpty else { continue }
                    var prior = -0.06
                    if let last = state.tokens.last {
                        let a = last.box, b = boxes[first]
                        let p = StrokeMerge.probability(a,b)
                        let overlap = min(a.maxX,b.maxX)-max(a.minX,b.minX)
                        let shared = overlap > 0.60*min(a.width,b.width) && a.intersects(b)
                        // Two intersecting strokes with almost the same x extent
                        // are poor candidates for consecutive baseline symbols.
                        prior += (shared ? 1.20 : 0.40)*log(max(0.08,1-p))
                    }
                    for (token,value) in entries {
                        var next = state
                        next.tokens.append(token)
                        next.used |= mask
                        next.score += prior + value
                        lattice[i+ids.count].append(next)
                    }
                    if lattice[i+ids.count].count > width*6 {
                        lattice[i+ids.count] = Array(lattice[i+ids.count].sorted { $0.score>$1.score }.prefix(width*2))
                    }
                }
            }
        }
        var output = [Candidate]()
        for state in lattice[n].sorted(by:{ $0.score > $1.score }).prefix(width*2) {
            let ts = state.tokens.sorted { $0.box.midX < $1.box.midX }
            let rects = ts.map { $0.box }
            let reserved = Set(ts.indices.filter { "=+-/∫".contains(ts[$0].label) })
            let raised = SpatialInk.elevated(rects, excluding:reserved)
            let lower = SpatialInk.lowered(rects, excluding:reserved.union(raised))
            var text = ""
            var valid = true
            for (i,token) in ts.enumerated() {
                if raised.contains(i) {
                    if i == 0 || !token.label.isNumber { valid = false; break }
                    if !raised.contains(i-1) { text.append("^") }
                }
                if lower.contains(i) && (i == 0 || !lower.contains(i-1)) { text.append("_") }
                text.append(token.label)
            }
            guard valid else { continue }
            let candidate = InkCandidates.preferred(text)
            guard !output.contains(where:{ $0.text == candidate }) else { continue }
            let c = Candidate(text:candidate,score:state.score,evidence:ts.map { $0.glyph },unsupportedLayout:!lower.isEmpty)
            if c.covers(n) { output.append(c) }
        }
        return output
    }
}

/// Grammar is a veto only. It never uses a calculated number to choose a
/// transcription, and explicitly recognizes contextual requests.
enum InkGrammar {
    static func plausible(_ value: String) -> Bool {
        var s = InkCandidates.preferred(value)
        if s.hasSuffix("=") { s.removeLast() }
        guard !s.isEmpty, !s.contains("_"), !s.contains("?"), !s.contains("→") else { return false }
        if Calculus.needsDefinition(value) || PageAlgebra.variable(value) != nil { return true }
        // The typed calculator accepts unary signs. A leading handwritten
        // plus or repeated binary operators need confirmation on the canvas.
        if let first = s.first, "+×*/÷^=".contains(first) { return false }
        if zip(s,s.dropFirst()).contains(where: { "+-×*/÷^=".contains($0.0) && "+×*/÷^=".contains($0.1) }) { return false }
        if s == "dy/dx" || s == "d/dx" { return true }
        if s.hasPrefix("∫") && !s.hasSuffix("dx") { return false }
        var depth = 0
        for c in s {
            if c == "(" { depth += 1 }
            if c == ")" { depth -= 1; if depth < 0 { return false } }
            if !"0123456789xy+-=∫df()/×÷*.^°sinctalog'[],".contains(c) { return false }
        }
        guard depth == 0, s.filter({ $0 == "=" }).count <= 1,
              let end = s.last, !"+-*/×÷^=(".contains(end) else { return false }
        let chars = Array(s)
        for i in chars.indices where chars[i] == "^" {
            guard i>0,i+1<chars.count, (chars[i-1].isNumber || "xy)".contains(chars[i-1])),
                  chars[i+1].isNumber || chars[i+1] == "(" || chars[i+1] == "-" else { return false }
        }
        return true
    }
}
