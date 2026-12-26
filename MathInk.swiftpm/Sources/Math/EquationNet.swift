import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// A variable-length row model trained on complete pen sequences. All stroke
/// boundaries survive preprocessing. Every output either starts a new glyph or
/// extends its left neighbor, with a separate baseline/raised/lowered head.
struct EquationNet: Sendable {
    static let previous = EquationWeights.data.flatMap { EquationNet($0) }
    static let expanded = Weights12.data.flatMap { EquationNet($0) }
    static var useExpanded: Bool {
        !UserDefaults.standard.bool(forKey:"mathlink.usePreviousEquationModel") && expanded != nil
    }
    static var shared: EquationNet? { useExpanded ? expanded : previous }
    static var version: String { useExpanded ? "P12" : "P8" }
    private let residual: Bool
    static var enabled: Bool { !UserDefaults.standard.bool(forKey:"mathlink.equation8Disabled") }
    static let alphabet = EquationWeights.vocab
    private struct Layer: Sendable {
        let weights: [Float]
        let bias: [Float]
        let width: Int
        func call(_ x: [Float], leaky: Bool) -> [Float] {
            let n = bias.count, rows = x.count / width
            var y = [Float](repeating:0,count:n*rows)
            #if canImport(Accelerate)
            vDSP_mmul(x,1,weights,1,&y,1,vDSP_Length(rows),vDSP_Length(n),vDSP_Length(width))
            #else
            for i in 0..<rows {
                for k in 0..<width where x[i*width+k] != 0 {
                    let v = x[i*width+k]
                    for j in 0..<n { y[i*n+j] += v * weights[k*n+j] }
                }
            }
            #endif
            for i in 0..<rows {
                for j in 0..<n {
                    let v = y[i*n+j]+bias[j]
                    y[i*n+j] = leaky && v < 0 ? 0.06*v : v
                }
            }
            return y
        }
    }
    private let layers: [Layer]
    init?(_ data: Data) {
        let shapes: [(Int,Int)]
        let k = Self.alphabet.count+3
        if data.prefix(4) == Data("EQ12".utf8) {
            residual = true
            shapes = [(128,256),(768,320),(960,224),(672,224),(224,k)]
        } else if data.prefix(4) == Data("EQN8".utf8) {
            residual = false
            shapes = [(128,160),(480,192),(576,128),(128,k)]
        } else { return nil }
        let count = shapes.reduce(4) { $0+($1.0+8)*$1.1 }
        guard data.count == count else { return nil }
        var cursor = 4
        func f32() -> Float {
            let bits = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset:cursor,as:UInt32.self) }
            cursor += 4
            return Float(bitPattern:UInt32(littleEndian:bits))
        }
        var items = [Layer]()
        for (a,b) in shapes {
            let bias = (0..<b).map { _ in f32() }
            let scales = (0..<b).map { _ in f32() }
            guard bias.allSatisfy({ $0.isFinite }), scales.allSatisfy({ $0.isFinite && $0>0 }) else { return nil }
            var weights = [Float]()
            weights.reserveCapacity(a*b)
            for i in 0..<(a*b) {
                weights.append(Float(Int8(bitPattern:data[cursor+i]))*scales[i%b])
            }
            cursor += a*b
            items.append(Layer(weights:weights,bias:bias,width:a))
        }
        self.layers = items
    }

    struct Input {
        let features: [Float]
        let order: [Int]
    }
    private struct Point {
        let x: Double
        let y: Double
        func distance(_ p: Point) -> Double { hypot(x-p.x,y-p.y) }
    }
    private struct Stroke {
        let original: Int
        let points: [Point]
        let lo: Point
        let hi: Point
        let center: Point
        let span: Double
        var w: Double { hi.x-lo.x }
        var h: Double { hi.y-lo.y }
        init?(_ path: [CGPoint], index: Int) {
            guard let first = path.first, path.count <= 100_000 else { return nil }
            var last = Point(x:Double(first.x),y:Double(first.y))
            var positions = [last], lengths = [0.0]
            var total = 0.0
            for p in path {
                guard abs(p.x)<1e8, abs(p.y)<1e8 else { return nil }
                let q = Point(x:Double(p.x),y:Double(p.y))
                let d = q.distance(last)
                last = q
                total += d
                if d > 1e-7 { positions.append(q); lengths.append(total) }
            }
            var samples = [Point]()
            var j = 1
            for k in 0..<24 {
                let target = lengths[lengths.count-1]*Double(k)/23
                while j < lengths.count && lengths[j]<target { j+=1 }
                if j >= lengths.count { samples.append(positions[positions.count-1]); continue }
                let a = positions[j-1], b = positions[j]
                let t = (target-lengths[j-1])/(lengths[j]-lengths[j-1])
                samples.append(Point(x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t))
            }
            let xs = samples.map { $0.x }, ys = samples.map { $0.y }
            let x0 = xs.min()!, y0 = ys.min()!, x1 = xs.max()!, y1 = ys.max()!
            original = index
            points = samples
            lo = Point(x:x0,y:y0)
            hi = Point(x:x1,y:y1)
            center = Point(x:(x0+x1)/2,y:(y0+y1)/2)
            span = max(1e-5,x1-x0,y1-y0)
        }
    }
    static func input(_ paths: [[CGPoint]]) -> Input? {
        guard (1...64).contains(paths.count), !Task.isCancelled else { return nil }
        var strokes = [Stroke]()
        for i in paths.indices {
            guard let s = Stroke(paths[i],index:i), !Task.isCancelled else { return nil }
            strokes.append(s)
        }
        strokes.sort {
            if $0.center.x == $1.center.x { return $0.original < $1.original }
            return $0.center.x < $1.center.x
        }
        let unit = max(0.0001,strokes.map { $0.span }.sorted()[strokes.count*3/4])
        let y = strokes.map { $0.center.y }.sorted()[strokes.count/2]
        var features = [Float]()
        features.reserveCapacity(paths.count*128)
        func add(_ v: Double) { features.append(Float(min(3,max(-3,v)))) }
        for (i,s) in strokes.enumerated() {
            for p in s.points {
                add(2*(p.x-s.center.x)/s.span)
                add(2*(p.y-s.center.y)/s.span)
            }
            var length = 0.0
            for k in 0..<24 {
                let j = min(k,22)
                let a = s.points[j], b = s.points[j+1]
                let d = a.distance(b)
                if k < 23 { length += d }
                let norm = max(d,0.007*s.span)
                add((b.x-a.x)/norm)
                add((b.y-a.y)/norm)
            }
            add(s.w/s.span); add(s.h/s.span); add(s.w/unit); add(s.h/unit)
            add((s.center.y-y)/unit); add((s.lo.y-y)/unit); add((s.hi.y-y)/unit)
            add(0.4*length/s.span); add(s.points[0].distance(s.points[23])/s.span)
            add(s.span/unit < 0.13 ? 1 : 0)
            for j in [i-1,i+1] {
                guard strokes.indices.contains(j) else {
                    features.append(contentsOf:repeatElement(Float(0),count:11))
                    continue
                }
                let b = strokes[j], window = max(s.span,b.span)
                let dx = b.center.x-s.center.x, dy = b.center.y-s.center.y
                add(dx/unit); add(dy/unit); add(dx/window); add(dy/window)
                let ox = min(s.hi.x,b.hi.x)-max(s.lo.x,b.lo.x)
                let oy = min(s.hi.y,b.hi.y)-max(s.lo.y,b.lo.y)
                add(ox/max(min(s.w,b.w),0.04*unit)); add(oy/max(min(s.h,b.h),0.04*unit))
                add((b.lo.x-s.hi.x)/unit); add((b.hi.x-s.lo.x)/unit)
                let delta = b.original-s.original
                add(Double(max(-3,min(3,delta)))/3); add(delta>0 ? 1 : -1); add(1)
            }
        }
        guard features.count == paths.count*128 else { return nil }
        return Input(features:features,order:strokes.map { $0.original })
    }

    private func window(_ x: [Float], width: Int) -> [Float] {
        let n = x.count/width
        var result = [Float]()
        let empty = [Float](repeating:0,count:width)
        result.reserveCapacity(3*x.count)
        for i in 0..<n {
            for j in (i-1)...(i+1) {
                if j < 0 || j >= n { result += empty }
                else { result.append(contentsOf:x[j*width..<(j+1)*width]) }
            }
        }
        return result
    }
    func logits(_ input: Input) -> [Float]? {
        guard (1...64).contains(input.order.count), input.features.count==128*input.order.count else { return nil }
        var z = input.features
        for i in layers.indices {
            guard !Task.isCancelled else { return nil }
            let hidden = i < layers.count-1
            let skip = residual && i == 3 ? z : []
            if i > 0 && hidden { z = window(z,width:layers[i].width/3) }
            z = layers[i].call(z,leaky:hidden)
            if !skip.isEmpty {
                guard skip.count == z.count else { return nil }
                for j in z.indices { z[j] += skip[j] }
            }
        }
        return z.allSatisfy { $0.isFinite } ? z : nil
    }
}

extension EquationNet {
    private struct Step {
        let token: Character
        let score: Double
        let probability: Double
        let margin: Double
        let role: Int
        let roleScore: Double
    }
    private struct State {
        var score = 0.0
        var steps: [Step] = []
        var run = 0
    }
    private struct Group {
        let first: Step
        var indices: [Int]
        var minimum: Double
        var margin: Double
    }
    // Validation favored an equal blend of scaled class logits. Position
    // logits use a separate head and do not receive class temperature scaling.
    func decodingLogits(_ input: Input) -> [Float]? {
        guard var combined = logits(input) else { return nil }
        let k = Self.alphabet.count, stride = k+3
        let prior = residual ? Self.previous?.logits(input) : nil
        if Task.isCancelled { return nil }
        for i in combined.indices {
            let token = i % stride < k
            if token { combined[i] /= Float(residual ? Weights12.temperature : 1.20) }
            if let prior {
                let old = token ? prior[i]/1.20 : prior[i]
                combined[i] = 0.5*(combined[i]+old)
            }
        }
        return combined
    }
    private func predictions(_ logits: [Float], _ i: Int) -> [Step] {
        let k = Self.alphabet.count
        let base = i*(k+3)
        let z = Array(logits[base..<(base+k)])
        let peak = z.max() ?? 0
        let expZ = z.map { exp(Double($0-peak)) }
        let denominator = expZ.reduce(0,+)
        let roles = logits[(base+k)..<(base+k+3)].map { Double($0) }
        let role = roles.indices.max { roles[$0]<roles[$1] } ?? 0
        let roleScore = 1/roles.reduce(0.0) { $0+exp($1-roles[role]) }
        // Rank within the supported math alphabet. Keep the original full
        // softmax (including unsupported characters) for approval decisions.
        var allowed = Array(CompactGlyphNet.alphabet.indices)
        if i>0 { allowed.append(k-1) }
        allowed.sort { z[$0] > z[$1] }
        let normalizer = max(1e-80,allowed.reduce(0.0) { $0+expZ[$1] })
        return allowed.prefix(5).map { j in
            let p = expZ[j]/denominator
            let runner = expZ.indices.filter { $0 != j }.map { expZ[$0] }.max() ?? 0
            return Step(token:Self.alphabet[j],score:log(max(1e-20,expZ[j]/normalizer)),
                        probability:p,margin:p-runner/denominator,role:role,roleScore:roleScore)
        }
    }
    private func group(_ state: State, _ order: [Int]) -> [Group] {
        var result = [Group]()
        for (i,step) in state.steps.enumerated() {
            if step.token == "~" {
                guard let g = result.indices.last else { return [] }
                result[g].indices.append(order[i])
                result[g].minimum = min(result[g].minimum,step.probability)
                result[g].margin = min(result[g].margin,step.margin)
            } else {
                result.append(Group(first:step,indices:[order[i]],minimum:step.probability,margin:step.margin))
            }
        }
        return result
    }

    /// Beam search over starts and continuations. The calculator cannot vote on
    /// a transcription. Only pen paths, geometry and structural syntax are used.
    func decode(_ decoder: LayoutDecoder) -> [LayoutDecoder.Candidate] {
        let paths = decoder.paths, boxes = decoder.boxes
        guard decoder.aligned, let input = Self.input(paths), let logits = decodingLogits(input) else { return [] }
        var beam = [State()]
        let width = 48
        for i in paths.indices {
            guard !Task.isCancelled else { return [] }
            let choices = predictions(logits,i)
            var next = [State]()
            for state in beam {
                for step in choices {
                    var s = state
                    if step.token == "~" {
                        guard state.run < 4 && i>0 else { continue }
                        let a = boxes[input.order[i-1]], b = boxes[input.order[i]]
                        let gap = b.minX-a.maxX
                        let unit = max(a.height,b.height,a.width,b.width,1)
                        if gap > 0.6*unit { continue }
                        if gap > 0.025*unit { s.score -= 1.2 }
                        // Retracing a bracket should not insert a digit in
                        // the narrow strip already occupied by its curve.
                        if state.steps.last?.token == "(" && a.contains(CGPoint(x:b.midX,y:b.midY)) &&
                            b.height < 0.7*a.height && b.maxX < a.maxX + 0.08*a.height { s.score += 3.0 }
                        s.run += 1
                    } else {
                        s.run = 1
                    }
                    s.steps.append(step)
                    s.score += step.score
                    next.append(s)
                }
            }
            beam = Array(next.sorted { $0.score>$1.score }.prefix(width))
        }
        var results = [LayoutDecoder.Candidate]()
        var cache = [[Int]:[CompactGlyphNet.Hypothesis]]()
        for state in beam {
            if Task.isCancelled { return [] }
            let groups = group(state,input.order)
            guard !groups.isEmpty else { continue }
            let rects = groups.map { g in g.indices.reduce(CGRect.null) { $0.union(boxes[$1]) } }
            let skip = Set(groups.indices.filter { "=+-/∫".contains(groups[$0].first.token) })
            let lift = SpatialInk.elevated(rects,excluding:skip)
            let low = SpatialInk.lowered(rects,excluding:skip.union(lift))
            var text = "", priorHigh = false, indexed = false
            var score = state.score
            var evidence = [GlyphEvidence]()
            var valid = true
            for (i,g) in groups.enumerated() {
                let ch = g.first.token
                let ids = g.indices.sorted()
                let frame = rects[i]
                let high = g.first.role == 1 && g.first.roleScore>0.63
                let lowered = g.first.role == 2 && g.first.roleScore>0.85
                let maybePower = i>0 && ch.isNumber && !skip.contains(i-1) && groups[i-1].first.token != "("
                let byPosition = maybePower && frame.midY < rects[i-1].midY-0.18*rects[i-1].height
                let isPower = maybePower && (lift.contains(i) || (high && (priorHigh || byPosition)))
                if isPower && !priorHigh { text.append("^") }
                // A short symbol immediately inside parentheses can be
                // lower than the opening curve without being a subscript.
                let possibleIndex = i > 0 && !"=(+-/∫".contains(groups[i-1].first.token)
                // Use same-letter neighbors to distinguish a small baseline
                // variable from an index on a taller preceding digit.
                let peer = groups.indices.contains { j in
                    j != i && groups[j].first.token == ch && groups[j].first.role == 0 &&
                    groups[j].first.roleScore > 0.90 && abs(rects[j].midY-frame.midY) < 0.3*frame.height &&
                    abs(rects[j].height-frame.height) < 0.35*frame.height
                }
                let isBaseline = g.first.role == 0 && (g.first.roleScore > 0.92 || (peer && g.first.roleScore > 0.6))
                if possibleIndex && ((low.contains(i) && !isBaseline) ||
                    (lowered && frame.midY>rects[i-1].maxY)) {
                    text.append("_"); indexed = true
                }
                priorHigh = isPower
                text.append(ch)
                let bars = ids.count == 2 && SpatialInk.equals(boxes[ids[0]],boxes[ids[1]])
                if ch == "=" && !bars {
                    // Slanted or joined bars may be legible to the row model.
                    // Never give these geometric corroboration.
                    if g.first.probability < 0.4 { valid = false; break }
                    score -= 0.8
                }
                if bars && ch != "=" { score -= 5 }
                let ink = ids.map { paths[$0] }
                if cache[ids] == nil { cache[ids] = Glyph7.shared?.classify(ink) ?? [] }
                let scores = cache[ids] ?? []
                let cnn = scores.first(where:{ $0.token == ch })?.probability ?? 0
                let cross = ids.count == 2 && PenSymbols.match(ink,box:frame,labels:"+")?.distance == 0.2
                let minus = ids.count == 1 && frame.width > 3.5*frame.height
                let line = (ch == "=" && bars) || (ch == "+" && cross) || (ch == "-" && minus)
                if (cross && ch != "+") || (minus && ch != "-") { score -= 3.5 }
                if ids.count >= 2 {
                    let parts = ids.map { boxes[$0] }
                    let upright = parts.contains { $0.height > 1.9*$0.width && $0.height > 0.6*frame.height }
                    let bar = parts.contains { $0.width > 1.9*$0.height && $0.width > 0.5*frame.width }
                    if (ch == "-" || ch == "=") && upright { score -= 4 }
                    if ch == "+" && upright && bar { score += 1.3 }
                    // A short loop at the top of a descending stem is
                    // evidence against interpreting their union as a zero.
                    if ids.count == 2 && upright && (ch == "9" || ch == "0") {
                        for a in parts where a.width > 0.55*frame.width &&
                            a.height > 0.15*frame.height && a.height < 0.63*frame.height &&
                            a.midY < frame.midY && a.midX < frame.midX {
                            score += ch == "9" ? 1.7 : -1.7
                        }
                    }
                }
                // A long, straight diagonal spanning both sides of the
                // baseline is usually a division stroke. It can overlap
                // the dividend, so adjacency alone is a poor merge signal.
                for id in ids {
                    let bar = boxes[id]
                    if bar.width < 0.40*bar.height || bar.height < 0.5*bar.width { continue }
                    guard let a = paths[id].first, let b = paths[id].last,
                          (a.x-b.x)*(a.y-b.y) < 0, abs(b.y-a.y) > 0.84*bar.height,
                          abs(b.x-a.x) > 0.84*bar.width else { continue }
                    let h = i > 0 ? rects[i-1].height : 0
                    let next = i+1 < rects.count ? rects[i+1].height : 0
                    guard next > 0, bar.height > 1.30*max(h,next),
                        paths[id].allSatisfy({ q in
                            abs((b.x-a.x)*(q.y-a.y)-(b.y-a.y)*(q.x-a.x)) < bar.width*bar.height*0.14
                        }) else { continue }
                    if ch == "/" && ids.count == 1 { score += 1.9 }
                    if ids.count > 1 && ch.isNumber { score -= 2.5 }
                }
                if !line && ch != "=" { score += 0.32*log(0.006+cnn) }
                if ch == "∫" && i != 0 { score -= 3 }
                let support = line ? 1.0 : cnn
                evidence.append(GlyphEvidence(label:ch,ids:ids,source:line ? .geometry : .sequence,
                    probability:g.minimum,margin:g.margin,corroboration:support,
                    compactLabel:scores.first?.token,compactScore:scores.first?.probability ?? 0))
            }
            guard valid else { continue }
            let expression = InkCandidates.preferred(text)
            if !InkGrammar.plausible(expression) { score -= 2.8 }
            if expression.contains("(=") || expression.contains("=)") { score -= 2.5 }
            if expression.first == "(" && expression.last == ")" && expression.contains("=") { score -= 1.2 }
            if expression.contains("--") || expression.contains("()") { score -= 2.0 }
            let c = LayoutDecoder.Candidate(text:expression,score:score,evidence:evidence,unsupportedLayout:indexed)
            if c.covers(paths.count) { results.append(c) }
        }
        var seen = Set<String>()
        return results.sorted { $0.score>$1.score }.filter { seen.insert($0.text).inserted }
    }
}
