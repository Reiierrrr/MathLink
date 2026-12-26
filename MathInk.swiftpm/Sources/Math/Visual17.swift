import Foundation

struct Visual17:Sendable {
    let w:[Float]
    static let shared:Self? = {
        let base = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        let children = (try? FileManager.default.contentsOfDirectory(at:base,includingPropertiesForKeys:nil)) ?? []
        for dir in [base]+children.filter({$0.pathExtension == "bundle"}) {
            for key in ["Visual17.bin","Resources/Visual17.bin","Sources/Resources/Visual17.bin"] {
                if let m = Self(dir.appendingPathComponent(key)) { return m }
            }
        }
        return nil
    }()
    init?(_ url:URL) {
        guard let data = try? Data(contentsOf:url),data.count == 58858*4 else { return nil }
        w = data.withUnsafeBytes { Array($0.bindMemory(to:Float.self)) }
        guard w.allSatisfy(\.isFinite) else { return nil }
    }
    func logits(_ paths:[[CGPoint]]) -> [Float]? {
        let points = paths.flatMap{$0}
        guard !points.isEmpty,points.count<=4096,points.allSatisfy({ abs($0.x)<1e8 && abs($0.y)<1e8 }) else { return nil }
        let xs = points.map{Double($0.x)},ys = points.map{Double($0.y)}
        let left = xs.min()!,top = ys.min()!
        let width = max(1e-5,xs.max()!-left),height = max(1e-5,ys.max()!-top)
        var image = [Float](repeating:0,count:576)
        func xy(_ p:CGPoint)->(Double,Double) { ((Double(p.x)-left)/width*19+2,(Double(p.y)-top)/height*19+2) }
        for stroke in paths {
            for i in stroke.indices {
                let a = xy(stroke[i]),b = xy(stroke[min(i+1,stroke.count-1)])
                let n = max(1,Int(ceil(max(abs(b.0-a.0),abs(b.1-a.1))*2-1e-8)))
                for j in 0..<n {
                    let t = Double(j)/Double(n),x = a.0+t*(b.0-a.0),y = a.1+t*(b.1-a.1)
                    for u in Int(x)...Int(x)+1 { for v in Int(y)...Int(y)+1 {
                        image[24*v+u] = max(image[24*v+u],Float((1-abs(x-Double(u)))*(1-abs(y-Double(v)))))
                    }}
                }
            }
        }
        var offset = 0
        func conv(_ x:[Float],_ size:Int,_ channels:Int,_ k:Int,_ outputs:Int,_ relu:Bool = true)->[Float] {
            let side = (size-k)/2+1,depth = channels*k*k
            var result = [Float](repeating:0,count:outputs*side*side)
            for out in 0..<outputs {
                for r in 0..<side { for c in 0..<side {
                    var v = w[offset+depth*outputs+out],idx = offset+depth*out
                    for ch in 0..<channels { for y in 0..<k {
                        let base = (ch*size+2*r+y)*size+2*c
                        for j in 0..<k { v += x[base+j]*w[idx];idx+=1 }
                    }}
                    result[(out*side+r)*side+c] = relu ? max(0,v):v
                }}
            }
            offset += (depth+1)*outputs
            return result
        }
        let a = conv(image,24,1,5,16),b = conv(a,10,16,4,32)
        let hidden = conv(b,4,32,4,96)
        return conv(hidden,1,96,1,10,false)
    }
    func conflict(_ paths:[[CGPoint]],_ digit:String) -> Bool {
        guard let z = logits(paths),let first = z.max(),let idx = z.firstIndex(of:first) else { return false }
        let score = 1/z.reduce(Float.zero){ $0+exp($1-first) }
        return String(idx) != digit && score >= 0.95
    }
}
