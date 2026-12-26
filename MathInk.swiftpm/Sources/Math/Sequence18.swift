import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// Variable-length CTC transcriber. Two output frames per physical stroke.
struct Sequence18: Sendable {
    static let alphabet = Array("~0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ+-=∫()/<>|[]!.,:×·÷π∞≤≥≠±→αβθγλδ^_")
    private let w:[Float]
    private let stride:Int
    static let shared:Self? = {
        let base = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        let children = (try? FileManager.default.contentsOfDirectory(at:base,includingPropertiesForKeys:nil)) ?? []
        for dir in [base]+children.filter({ $0.pathExtension == "bundle" }) {
            for path in ["Sequence18.bin","Resources/Sequence18.bin","Sources/Resources/Sequence18.bin"] {
                if let reader = Self(dir.appendingPathComponent(path)) { return reader }
            }
        }
        return nil
    }()
    init?(_ url:URL) {
        let count = 129*128 + 5*(385*128 + 256) + 129*Self.alphabet.count*2
        guard let data = try? Data(contentsOf:url), [count*4,count*8].contains(data.count) else { return nil }
        stride = count
        w = data.withUnsafeBytes { Array($0.bindMemory(to:Float.self)) }
        if !w.allSatisfy(\.isFinite) { return nil }
    }
    func logits(_ input:[Float]) -> [Float]? {
        guard let a = infer(input,0) else { return nil }
        if w.count == stride { return a }
        guard let b = infer(input,stride) else { return nil }
        return zip(a,b).map { ($0.0+$0.1)*0.5 }
    }
    private func infer(_ input:[Float],_ base:Int) -> [Float]? {
        let n = input.count/128
        guard n*128 == input.count,(1...36).contains(n) else { return nil }
        var offset = base
        func dense(_ x:[Float],_ out:Int,_ residual:[Float]? = nil,_ relu:Bool = true) -> [Float] {
            let cols = x.count/n
            var y = [Float](repeating:0,count:n*out)
            #if canImport(Accelerate)
            w.withUnsafeBufferPointer { weights in
                x.withUnsafeBufferPointer { input in
                    let matrix = weights.baseAddress!.advanced(by: offset)
                    for i in 0..<n {
                        let row = input.baseAddress!.advanced(by: i*cols)
                        for j in 0..<out {
                            var sum: Float = 0
                            vDSP_dotpr(row, 1, matrix.advanced(by: j*cols), 1, &sum, vDSP_Length(cols))
                            y[i*out+j] = sum
                        }
                    }
                }
            }
            #else
            for i in 0..<n {
                for j in 0..<out {
                    var sum:Float = 0
                    let start = offset+j*cols
                    for k in 0..<cols { sum += x[i*cols+k]*w[start+k] }
                    y[i*out+j] = sum
                }
            }
            #endif
            offset += cols*out
            for i in y.indices {
                let z = y[i]+w[offset+i%out]
                y[i] = (relu ? max(0,z) : z)+(residual?[i] ?? 0)
            }
            offset += out
            return y
        }
        func window(_ x:[Float],_ context:[Float] = []) -> [Float] {
            var result = [Float]()
            let pad = [Float](repeating:0,count:128)
            for i in 0..<n {
                for j in (i-1)...(i+1) {
                    if j<0 || j>=n { result += pad }
                    else { result += x[j*128..<(j+1)*128] }
                }
                if !context.isEmpty { result += context[i*128..<(i+1)*128] }
            }
            return result
        }
        func silu(_ x:Float) -> Float { x/(1+exp(-x)) }
        var h = dense(input,128,nil,false).map(silu)
        for _ in 0..<5 {
            if Task.isCancelled { return nil }
            let v = dense(window(h),128,nil,false)
            for i in 0..<n {
                let start = i*128
                var mean:Float = 0, variance:Float = 0
                for j in 0..<128 { mean += v[start+j] }
                mean /= 128
                for j in 0..<128 {
                    let diff = v[start+j]-mean
                    variance += diff*diff
                }
                let scale = 1/sqrt(variance/128+0.00001)
                for j in 0..<128 {
                    let normalized = (v[start+j]-mean)*scale
                    h[start+j] += silu(normalized*w[offset+j]+w[offset+128+j])
                }
            }
            offset += 256
        }
        let output = dense(h,Self.alphabet.count*2,nil,false)
        return output.allSatisfy(\.isFinite) ? output : nil
    }
    struct Reading {
        let text:String
        let marks:[(symbol:Character,stroke:Int,score:Float)]
    }
    func decode(_ z:[Float],_ order:[Int]) -> Reading {
        var prior = 0,marks = [(Character,Int,Float)]()
        let width = Self.alphabet.count
        for t in 0..<(2*order.count) {
            let row = z[t*width..<(t+1)*width]
            let peak = row.max()!, k = row.firstIndex(of:peak)!-row.startIndex
            defer { prior = k }
            if k != 0 && k != prior {
                let score = 1/row.reduce(Float.zero) { $0+exp($1-peak) }
                marks.append((Self.alphabet[k],order[t/2],score))
            }
        }
        return Reading(text:String(marks.map{$0.0}),marks:marks)
    }
    func read(_ paths:[[CGPoint]]) -> Reading? {
        guard let x = EquationNet.input(paths),let z = logits(x.features) else { return nil }
        return decode(z,x.order)
    }
    static func suggestion(_ paths:[[[Double]]]) async -> (String,String)? {
        guard paths.count <= 36, paths.allSatisfy({ $0.allSatisfy { $0.count >= 2 } }),
              let r = shared?.read(paths.map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }),
              r.text.count >= 2 else { return nil }
        let detail = r.marks.map { "\($0.symbol)@\($0.stroke) "+String(format:"%.2f",$0.score) }.joined(separator:" · ")
        return (r.text,"\nSequence18 · draft only · "+r.text+"\nFrame scores by stroke · "+detail)
    }
}
