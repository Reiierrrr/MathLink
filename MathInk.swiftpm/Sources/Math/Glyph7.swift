import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// Inference for ML/train_glyph7.py. The model reads one pen group, without
/// seeing the surrounding numbers, answer, page, or any OCR transcript.
struct Glyph7: Sendable {
    static let shared = Glyph7Weights.data.flatMap { Glyph7($0) }
    static var enabled: Bool { !UserDefaults.standard.bool(forKey: "mathlink.glyph7Disabled") }
    private struct Layer: Sendable {
        let width: Int
        let bias: [Float]
        let weights: [Float]

        func apply(_ x: [Float], relu: Bool = true) -> [Float] {
            let n = bias.count, rows = x.count / width
            var y = [Float](repeating: 0, count: rows*n)
            #if canImport(Accelerate)
            vDSP_mmul(x, 1, weights, 1, &y, 1, vDSP_Length(rows), vDSP_Length(n), vDSP_Length(width))
            #else
            for i in 0..<rows {
                let offset = i*n
                for k in 0..<width where x[i*width+k] != 0 {
                    let a = x[i*width+k]
                    for j in 0..<n { y[offset+j] += a*weights[k*n+j] }
                }
            }
            #endif
            for i in 0..<rows {
                for j in 0..<n {
                    let v = y[i*n+j] + bias[j]
                    y[i*n+j] = relu ? max(0,v) : v
                }
            }
            return y
        }
    }
    private let layers: [Layer]
    init?(_ data: Data) {
        guard data.count == 170744, data.prefix(4) == Data("GLY7".utf8) else { return nil }
        var cursor = 4
        func number() -> Float {
            let bits = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: cursor, as: UInt32.self) }
            cursor += 4
            return Float(bitPattern: UInt32(littleEndian: bits))
        }
        var layers = [Layer]()
        for (a,b) in [(25,12),(192,32),(824,192),(192,21)] {
            let bias = (0..<b).map { _ in number() }
            let scale = (0..<b).map { _ in number() }
            guard bias.allSatisfy({ $0.isFinite }), scale.allSatisfy({ $0 > 0 && $0.isFinite }) else { return nil }
            var weights = [Float]()
            weights.reserveCapacity(a*b)
            for i in 0..<(a*b) { weights.append(Float(Int8(bitPattern: data[cursor+i])) * scale[i%b]) }
            cursor += a*b
            layers.append(Layer(width:a,bias:bias,weights:weights))
        }
        guard cursor == data.count else { return nil }
        self.layers = layers
    }

    static func features(_ paths: [[CGPoint]]) -> [Float]? {
        guard !paths.isEmpty, paths.allSatisfy({ !$0.isEmpty }), let first = paths.first?.first,
              let last = paths.last?.last else { return nil }
        var x0 = Double(first.x), x1 = x0, y0 = Double(first.y), y1 = y0
        for path in paths {
            for p in path {
                guard p.x.isFinite, p.y.isFinite else { return nil }
                x0 = min(x0,Double(p.x)); x1 = max(x1,Double(p.x))
                y0 = min(y0,Double(p.y)); y1 = max(y1,Double(p.y))
            }
        }
        let w = max(0.01,x1-x0), h = max(0.01,y1-y0)
        guard w.isFinite, h.isFinite, max(w,h) < 1e9 else { return nil }
        let floorSize = 0.46*max(w,h)
        let sx = 22*w/max(w,floorSize), sy = 22*h/max(h,floorSize)
        var image = [Float](repeating:0,count:784)
        var hist = [Double](repeating:0,count:8), quad = hist
        var length = 0.0
        for path in paths {
            guard !Task.isCancelled else { return nil }
            for i in path.indices {
                let a = path[i], b = path[min(i+1,path.count-1)]
                let ax = ((Double(a.x)-x0)/w-0.5)*sx+13
                let ay = ((Double(a.y)-y0)/h-0.5)*sy+13
                let dx = ((Double(b.x)-x0)/w-0.5)*sx+13-ax
                let dy = ((Double(b.y)-y0)/h-0.5)*sy+13-ay
                let count = max(1,Int(ceil(max(abs(dx),abs(dy))*2-1e-8)))
                for k in 0..<count {
                    let t = Double(k)/Double(count)
                    let x = ax+t*dx, y = ay+t*dy
                    let col = Int(x), row = Int(y)
                    for u in col...(col+1) {
                        for v in row...(row+1) {
                            let weight = (1-abs(x-Double(u)))*(1-abs(y-Double(v)))
                            image[v*28+u] = max(image[v*28+u],Float(weight))
                        }
                    }
                }
                let size = hypot(dx,dy)
                length += size
                let theta = atan2(dy,dx)*(4/Double.pi)
                let angle = theta < 0 ? theta+8 : theta
                let bin = Int(angle), part = angle-Double(bin)
                hist[bin%8] += size*(1-part)
                hist[(bin+1)%8] += size*part
                let region = (ax+0.5*dx >= 13-1e-8 ? 1 : 0) + (ay+0.5*dy >= 13-1e-8 ? 2 : 0)
                quad[2*region] += dx
                quad[2*region+1] += dy
            }
        }
        let x = (Double(first.x)-x0)/w, y = (Double(first.y)-y0)/h
        let u = (Double(last.x)-x0)/w, v = (Double(last.y)-y0)/h
        let total = max(length,1e-6)
        let extra = [max(-1,min(1,log(w/h)/3)), Double(min(paths.count,4))/4, x,y,u,v,
                     min(1,hypot(x-u,y-v)/sqrt(2.0)), min(1,total/176)]
        image += extra.map(Float.init)
        image += hist.map { Float($0/total*2) }
        image += quad.map { Float($0/total*3) }
        return image
    }

    private static func offsets(_ width: Int,_ channels: Int,_ kernel: Int) -> [Int] {
        var offsets = [Int]()
        for y in stride(from:0,through:width-kernel,by:2) {
            for x in stride(from:0,through:width-kernel,by:2) {
                for iy in y..<(y+kernel) {
                    let base = (iy*width+x)*channels
                    offsets.append(contentsOf: base..<(base+kernel*channels))
                }
            }
        }
        return offsets
    }
    private static let first = offsets(28,1,5)
    private static let second = offsets(12,12,4)
    func embedding(_ input: [Float]) -> [Float]? {
        guard !Task.isCancelled, input.count == 808 else { return nil }
        let z = layers[0].apply(Self.first.map { input[$0] })
        guard !Task.isCancelled else { return nil }
        var u = layers[1].apply(Self.second.map { z[$0] })
        u.append(contentsOf: input.suffix(24))
        guard !Task.isCancelled else { return nil }
        return layers[2].apply(u)
    }
    func logits(_ input: [Float]) -> [Float]? {
        guard let features = embedding(input) else { return nil }
        let out = layers[3].apply(features,relu:false)
        return out.allSatisfy { $0.isFinite } ? out : nil
    }

    func classify(_ paths: [[CGPoint]]) -> [CompactGlyphNet.Hypothesis] {
        guard let x = Self.features(paths), let z = logits(x), let peak = z.max() else { return [] }
        let exps = z.map { exp(Double($0-peak)/Glyph7Weights.temperature) }
        let sum = exps.reduce(0,+)
        return z.indices.map { CompactGlyphNet.Hypothesis(token:CompactGlyphNet.alphabet[$0],probability:exps[$0]/sum) }
            .sorted { $0.probability > $1.probability }
    }
}

// P14. A digit-only RBF classifier for geometrically isolated operands.
// Coordinates are normalized per axis. Real pen lifts contribute no ink
// to the direction map. The two trajectory views retain pen order.
struct Digit14: Sendable {
    static let shared = Digit14Weights.data.flatMap { Digit14($0) }
    private let model: [Float]
    private let count: Int
    init?(_ data: Data) {
        guard data.prefix(4) == Data("DG14".utf8), data.count > 184,
              (data.count-184)%1600 == 0 else { return nil }
        count = (data.count-184)/1600
        model = data.withUnsafeBytes { buf in
            stride(from:4,to:data.count,by:4).map {
                Float(bitPattern:UInt32(littleEndian:buf.loadUnaligned(fromByteOffset:$0,as:UInt32.self)))
            }
        }
        guard model.allSatisfy({$0.isFinite}) else { return nil }
    }

    struct Prediction {
        let digit: String
        let margin: Float
        let similarity: Float
    }
    func predict(_ paths: [[CGPoint]]) -> Prediction? {
        guard (1...5).contains(paths.count), paths.allSatisfy({!$0.isEmpty && $0.count <= 4096}) else { return nil }
        let points = paths.flatMap { $0 }
        guard points.count >= 2, points.allSatisfy({abs($0.x)<1e8 && abs($0.y)<1e8}) else { return nil }
        let xs = points.map { Double($0.x) }, ys = points.map { Double($0.y) }
        let x0 = xs.min()!, y0 = ys.min()!
        let h = ys.max()!-y0, w = xs.max()!-x0
        guard h > 0.01, w < h*2.2 else { return nil }
        let x = xs.map { ($0-x0)/max(w,0.00001) }, y = ys.map { ($0-y0)/h }
        var lifts = Set<Int>(), n = 0
        for path in paths { n += path.count; lifts.insert(n) }
        var lengths = [0.0], field = [Double](repeating:0,count:100)
        for i in 1..<n {
            let dx = x[i]-x[i-1], dy = y[i]-y[i-1]
            lengths.append(lengths[i-1]+hypot(dx,dy))
            if lifts.contains(i) { continue }
            let u = 2*(x[i]+x[i-1]), v = 2*(y[i]+y[i-1])
            for a in 0..<5 where abs(u-Double(a)) < 1 {
                for b in 0..<5 where abs(v-Double(b)) < 1 {
                    let weight = (1-abs(u-Double(a)))*(1-abs(v-Double(b)))*3
                    let k = 4*(5*a+b)
                    field[k] += weight*dx; field[k+1] += weight*dy
                    field[k+2] += weight*abs(dx); field[k+3] += weight*abs(dy)
                }
            }
        }
        var f = [Float]()
        for t in [lengths,(0..<n).map { Double($0) }] {
            var j = 1, px = 0.0, py = 0.0, directions = [Float]()
            for i in 0..<32 {
                let target = Double(i)*t[n-1]/31
                while j<n-1 && t[j]<=target { j+=1 }
                let ratio = t[j]>t[j-1] ? (target-t[j-1])/(t[j]-t[j-1]) : 1
                let a = x[j-1]+ratio*(x[j]-x[j-1])
                let b = y[j-1]+ratio*(y[j]-y[j-1])
                f.append(Float(a)); f.append(Float(b))
                if i>0 {
                    let scale = 0.24/max(0.06,hypot(a-px,b-py))
                    directions.append(Float((a-px)*scale)); directions.append(Float((b-py)*scale))
                }
                px=a; py=b
            }
            f += directions
            f.append(Float(min(4,paths.count))*0.4)
        }
        f += field.map { Float($0) }
        f.append(Float(log(Double(n))*0.65))
        var scores = Array(model.prefix(45)), sim: Float = 0
        for i in 0..<count {
            if i%64 == 0 && Task.isCancelled { return nil }
            var distance: Float = 0
            let base = 45+i*355
            for k in 0..<355 {
                let delta = f[k]-model[base+k]
                distance += delta*delta
            }
            let kernel = exp(-distance*Float(0.09/3.35))
            sim = max(sim,kernel)
            let offset = 45+355*count+i*45
            for k in 0..<45 { scores[k] += kernel*model[offset+k] }
        }
        var votes = [Int](repeating:0,count:10), gaps = [Float](repeating:.infinity,count:10), idx=0
        for i in 0..<10 {
            for j in (i+1)..<10 {
                let z = scores[idx]; idx += 1
                votes[z>0 ? i : j] += 1
                gaps[i] = min(gaps[i],z); gaps[j] = min(gaps[j],-z)
            }
        }
        guard let best = votes.firstIndex(of:9) else { return nil }
        return Prediction(digit:String(best),margin:gaps[best],similarity:sim)
    }
}
