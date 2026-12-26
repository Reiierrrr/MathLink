import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// Whole-expression presence labels. Never authorizes an answer.
struct Layout15: Sendable {
    static let names = ["fraction","radical","superscript","subscript","integral","equals","summation","parentheses"]
    static let widths = [2304,2048,256,8]
    static let count = 2305*2048 + 2049*256 + 257*8
    private let weights: [Float]
    init?(_ url: URL) {
        guard let data = bundledModelData(url),
              data.count == Self.count*4 else { return nil }
        weights = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        guard weights.allSatisfy({ $0.isFinite }) else { return nil }
    }
    static let shared: Layout15? = {
        let root = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        let files = (try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)) ?? []
        for dir in [root] + files.filter({ $0.pathExtension == "bundle" }) {
            for path in ["Layout15.bin","Resources/Layout15.bin","Sources/Resources/Layout15.bin"] {
                if let m = Layout15(dir.appendingPathComponent(path)) { return m }
            }
        }
        return nil
    }()
    func predict(_ paths: [[[Double]]]) -> [Float]? {
        guard (2...64).contains(paths.count), paths.allSatisfy({ !$0.isEmpty }) else { return nil }
        var left = Double.infinity, top = left, right = -left, bottom = -left
        for stroke in paths {
            for p in stroke {
                guard p.count >= 2, abs(p[0]) < 1e9, abs(p[1]) < 1e9 else { return nil }
                left = min(left,p[0]); top = min(top,p[1]); right = max(right,p[0]); bottom = max(bottom,p[1])
            }
        }
        var x = [Float](repeating:0,count:2304)
        for (i,stroke) in paths.enumerated() {
            let base = 2048+i*8
            var a = 1.0, b = 1.0, c = 0.0, d = 0.0
            for (j,p) in stroke.enumerated() {
                let u = (p[0]-left)/max(0.01,right-left), v = (p[1]-top)/max(0.01,bottom-top)
                let k = Int(u*31+0.500000001)+32*Int(v*31+0.500000001)
                x[k] = 1; x[1024+k] = Float(i+1)/Float(paths.count)
                if i < 32 {
                    if j == 0 { x[base] = Float(u); x[base+1] = Float(v) }
                    x[base+2] = Float(u); x[base+3] = Float(v)
                    a = min(a,u); b = min(b,v); c = max(c,u); d = max(d,v)
                }
            }
            if i < 32 { x.replaceSubrange(base+4..<base+8,with:[a,b,c,d].map(Float.init)) }
        }
        var offset = 0
        for n in Self.widths.dropFirst() {
            guard !Task.isCancelled else { return nil }
            let width = x.count
            var y = [Float](repeating:0,count:n)
            #if canImport(Accelerate)
            weights.withUnsafeBufferPointer { w in
                vDSP_mmul(w.baseAddress!+offset,1,x,1,&y,1,vDSP_Length(n),1,vDSP_Length(width))
            }
            #else
            for i in y.indices {
                var s: Float = 0
                for j in x.indices { s += x[j]*weights[offset+i*width+j] }
                y[i] = s
            }
            #endif
            offset += width*n
            for i in y.indices {
                let z = y[i] + weights[offset+i]
                y[i] = n == 8 ? 1/(1+exp(-z)) : max(0,z)
            }
            x = y; offset += n
        }
        return x.allSatisfy(\.isFinite) ? x : nil
    }
    static func review(_ paths: [[[Double]]], choices: [String], model: PersonalInk15?) async -> ([String],String,String) {
        var order = choices, detail = "", notice = ""
        if paths.count >= 2, let scores = shared?.predict(paths) {
            detail = "\nLayout15 · \(count) parameters · experimental\n" + zip(names,scores).map { "\($0.0) " + String(format:"%.2f",$0.1) }.joined(separator:" · ")
            let marks = ["/","√","^","_","∫","=","∑","("]
            func score(_ text: String) -> Float {
                zip(marks,scores).reduce(0) { r,p in
                    guard p.1 > 0.8 && text.contains(p.0) else { return r }
                    return r+p.1
                }
            }
            order = choices.enumerated().sorted {
                let a = score($0.element), b = score($1.element)
                return a == b ? $0.offset < $1.offset : a > b
            }.map(\.element)
        }
        if let model,
           let guess = model.suggest(paths) {
            order.removeAll { $0 == guess }; order.insert(guess,at:0)
            notice = "First suggestion matches your examples. Confirm before use."
        }
        return (order,detail,notice)
    }
}

/// Serializes edits so a delayed insert cannot overwrite a later correction.
actor InkVault {
    static let shared = InkVault()
    let url: URL
    init(folder: URL = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]) {
        url = folder.appendingPathComponent("MathInk/PrivateInk/examples.json")
    }
    func read() throws -> PersonalInk15 {
        if FileManager.default.fileExists(atPath:url.path) {
            return try JSONDecoder().decode(PersonalInk15.self,from:Data(contentsOf:url))
        }
        if let data = UserDefaults.standard.data(forKey:"mathlink.personal15"), !data.isEmpty {
            return try JSONDecoder().decode(PersonalInk15.self,from:data)
        }
        return PersonalInk15()
    }
    private func save(_ model: PersonalInk15) throws {
        var folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        #if os(iOS)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        #endif
        try JSONEncoder().encode(model).write(to:url,options:.atomic)
        UserDefaults.standard.removeObject(forKey:"mathlink.personal15")
    }
    func learn(_ label: String,_ paths: [[[Double]]], calibration: Bool = false) throws -> Int {
        var model = try read()
        guard model.learn(label,strokes:paths,calibration:calibration) else {
            throw MathIssue.invalid("Use a shorter single example with visible ink.")
        }
        try save(model)
        return model.examples.count
    }
    func remove(_ item: PersonalInk15.Example?) throws {
        guard let item else { try save(PersonalInk15()); return }
        var model = try read()
        model.examples.removeAll { $0.label == item.label && $0.vector == item.vector }
        try save(model)
    }
}
