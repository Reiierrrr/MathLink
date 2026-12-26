import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// One joint prediction across up to twelve grouped symbols. Layout is supplied
/// separately by PenLine. Scores rank candidates, they are not calibrated.
struct RowNet: Sendable {
    static let alphabet = Array("0123456789xy+-=∫df()/")
    static let slots = 12
    private static let hidden = 30_720
    private static let features = 3_072
    private static let outputs = 252
    private let bytes: Data

    // Playgrounds can define SWIFT_PACKAGE without generating a module
    // resource accessor. Resolve both app and package resource layouts.
    private final class ResourceAnchor: NSObject {}

    static func find(in roots: [URL]) -> RowNet? {
        var seen = Set<URL>()
        for root in roots where seen.insert(root.standardizedFileURL).inserted {
            for path in ["RowNet.bin", "Resources/RowNet.bin", "Sources/Resources/RowNet.bin",
                         "Contents/Resources/RowNet.bin"] {
                if let model = RowNet(url: root.appendingPathComponent(path)) { return model }
            }
        }
        return nil
    }

    private static let bundled: RowNet? = {
        var roots = [URL]()
        for bundle in [Bundle.main, Bundle(for: ResourceAnchor.self)] {
            if let url = bundle.url(forResource: "RowNet", withExtension: "bin"),
               let model = RowNet(url: url) { return model }
            let base = bundle.resourceURL ?? bundle.bundleURL
            roots.append(base)
            roots.append(bundle.bundleURL)
            let children = (try? FileManager.default.contentsOfDirectory(
                at: base, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            roots.append(contentsOf: children.filter { $0.pathExtension == "bundle" })
        }
        return find(in: roots)
    }()

    private static var installedURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("MathInk/Models/RowNet-MLR5.bin")
    }

    static var shared: RowNet? {
        if let model = bundled { return model }
        guard let url = installedURL else { return nil }
        return RowNet(url: url)
    }

    // The optional recovery path reads only the model at fixed relative
    // locations in a user-selected folder. Never copy notebooks or source.
    #if os(iOS) || os(macOS)
    static func recover(from selected: URL) async -> Bool {
        let access = selected.startAccessingSecurityScopedResource()
        defer { if access { selected.stopAccessingSecurityScopedResource() } }
        let package = selected.appendingPathComponent("MathInk.swiftpm")
        guard let model = find(in: [package, selected]), let url = installedURL,
              PrototypeCheck.matches(model) else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try model.bytes.write(to: url, options: .atomic)
            return true
        } catch { return false }
    }

    #endif

    init?(url: URL) {
        let count = 4 + Self.byteCount(Self.features, Self.hidden) + Self.byteCount(Self.hidden, Self.outputs)
        guard let data = bundledModelData(url),
              data.count == count, data.prefix(4) == Data("MLR5".utf8) else { return nil }
        bytes = data
    }

    private static func byteCount(_ inputs: Int, _ outputs: Int) -> Int {
        4 * (outputs + inputs * slots) + inputs * outputs
    }

    // Bias, then one scale per input and destination position, then signed
    // weights in input-major order. Decode just one active vector at a time.
    private func layer(_ input: [Float], count: Int, offset: Int) -> [Float] {
        bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> [Float] in
            let scaleOffset = offset + 4 * count
            let start = scaleOffset + 4 * input.count * Self.slots
            let stride = count / Self.slots
            func number(_ index: Int) -> Float {
                let bits = raw.loadUnaligned(fromByteOffset: index, as: UInt32.self)
                return Float(bitPattern: UInt32(littleEndian: bits))
            }
            var result = (0..<count).map { number(offset + 4 * $0) }
            let weights = raw.baseAddress!.advanced(by: start).assumingMemoryBound(to: Int8.self)
            var temp = [Float](repeating: 0, count: count)
            result.withUnsafeMutableBufferPointer { dest in
                temp.withUnsafeMutableBufferPointer { buffer in
                    for i in input.indices where input[i] > 0 {
                        if Task.isCancelled { return }
                        let row = weights.advanced(by: i * count)
                        #if canImport(Accelerate)
                        vDSP_vflt8(row, 1, buffer.baseAddress!, 1, vDSP_Length(count))
                        #endif
                        for j in 0..<Self.slots {
                            var factor = input[i] * number(scaleOffset + (i * Self.slots + j) * 4)
                            let k = stride * j
                            #if canImport(Accelerate)
                            let dst = dest.baseAddress!.advanced(by: k)
                            vDSP_vsma(buffer.baseAddress!.advanced(by: k), 1, &factor, dst, 1, dst, 1, vDSP_Length(stride))
                            #else
                            for index in k..<(k + stride) { dest[index] += factor * Float(row[index]) }
                            #endif
                        }
                    }
                }
            }
            return result
        }
    }

    func logits(_ pixels: [[Int]]) -> [Float]? {
        guard (1...Self.slots).contains(pixels.count) else { return nil }
        var input = [Float](repeating: 0, count: Self.features)
        for (slot, indices) in pixels.enumerated() {
            guard !indices.isEmpty else { return nil }
            for i in indices {
                guard (0..<256).contains(i) else { return nil }
                input[slot * 256 + i] = 1
            }
        }
        let h = layer(input, count: Self.hidden, offset: 4)
        guard !Task.isCancelled, h.allSatisfy({ $0.isFinite }) else { return nil }
        let z = layer(h, count: Self.outputs, offset: 4 + Self.byteCount(Self.features, Self.hidden))
        return Task.isCancelled || !z.allSatisfy({ $0.isFinite }) ? nil : z
    }

    struct Candidate: Sendable {
        let text: String
        let weakest: Double
    }

    func predict(_ pixels: [[Int]], raised: Set<Int>, equals: Set<Int>) -> Candidate? {
        guard let scores = logits(pixels) else { return nil }
        var text = ""
        var weakest = 1.0
        let width = Self.alphabet.count
        for i in pixels.indices {
            let block = scores[(i * width)..<((i + 1) * width)]
            guard let winner = block.indices.max(by: { scores[$0] < scores[$1] }) else { return nil }
            let token = Self.alphabet[winner % width]
            let divisor = block.reduce(0.0) { $0 + exp(Double($1 - scores[winner])) }
            weakest = min(weakest, 1 / divisor)
            guard equals.contains(i) == (token == "=") else { return nil }
            if raised.contains(i) {
                guard token.isNumber, i > 0 else { return nil }
                if !raised.contains(i - 1) { text.append("^") }
            }
            text.append(token)
        }
        return Candidate(text: InkCandidates.preferred(text), weakest: weakest)
    }
}

enum PrototypeCheck {
    static let credits = """
    P12 equations 666K + P8 equations 199K + P7 CNN 169K + Compact 71K + RowNet 102M + stroke merge · Noncommercial prototype
    Both equation models trained on 6,019 handwritten rows, including 2,740 with an equals sign.

    UCI PenDigits · E. Alpaydin & F. Alimoglu (1996)
    doi.org/10.24432/C5MG6K
    creativecommons.org/licenses/by/4.0/

    MathWriting · Google LLC (2024)
    github.com/google-research/google-research/tree/master/mathwriting
    creativecommons.org/licenses/by-nc-sa/4.0/

    No notebook data is uploaded.
    """

    // This fixed fixture bypasses PencilKit solely for the manual self-test.
    // Never used as recognition evidence or as training labels.
    private static let fixture: [[Int]] = [[3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 19, 35, 51, 66, 82, 86, 87, 88, 98, 99, 100, 101, 105, 106, 107, 114, 124, 141, 157, 173, 189, 205, 208, 220, 221, 225, 226, 235, 243, 244, 245, 246, 247, 248, 249, 250],
            [5, 15, 19, 20, 31, 34, 46, 47, 48, 49, 61, 62, 64, 74, 75, 76, 78, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 94, 110, 125, 141, 157, 172, 173, 188, 204, 208, 220, 225, 233, 234, 235, 242, 243, 244, 245, 246, 247, 248],
            [7, 23, 39, 55, 71, 87, 103, 119, 128, 129, 130, 131, 132, 133, 134, 135, 136, 137, 138, 139, 140, 141, 142, 143, 152, 168, 184, 200, 216, 232, 248],
            [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 19, 35, 51, 66, 82, 86, 87, 88, 98, 99, 100, 101, 105, 106, 107, 114, 124, 141, 157, 173, 189, 205, 208, 220, 221, 225, 226, 235, 243, 244, 245, 246, 247, 248, 249, 250],
            [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 240, 241, 242, 243, 244, 245, 246, 247, 248, 249, 250, 251, 252, 253, 254, 255],
            [2, 3, 4, 5, 6, 7, 8, 9, 18, 26, 27, 28, 33, 45, 49, 62, 65, 78, 81, 94, 97, 111, 113, 127, 128, 143, 144, 159, 160, 174, 176, 190, 193, 206, 209, 221, 225, 234, 235, 236, 242, 243, 244, 245, 246, 247, 248, 249]]
    static func matches(_ model: RowNet) -> Bool {
        model.predict(fixture, raised: [], equals: [4])?.text == "5y+5=0"
    }

    // Synthetic centre lines enter through the same grouped stroke reader as
    // a notebook row after removal of the equals sign. No Vision calls here.
    static func strokeChecks() async -> [String] {
        func points(_ codes: [Int]) -> [CGPoint] {
            codes.map { CGPoint(x: $0 / 10, y: $0 % 10) }
        }
        func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> CGRect {
            CGRect(x: x, y: y, width: w, height: h)
        }
        let five = points([91,41,21,14,6,24,65,86,78,49,9])
        let three = points([12,30,61,82,74,34,75,96,98,69,9])
        let four = points([10,15,35,80,99])
        let d = points([80,88,69,29,8,17,46,86])
        let y = points([10,4,34,71,80,89,49,28])
        let bar = points([5,95])
        let a = box(0,12,14,20)
        let power = [a, box(20,3,10,12)]
        let sum = [a,box(19,21,13,1),box(24,15,2,13),box(37,12,14,20)]
        let sumPaths = [five,bar,points([40,59]),five]
        let fraction = [box(6,1,11,12),box(1,18,24,1),box(6,23,12,13)]
        let differential = [box(2,0,8,15),box(14,5,8,11),box(0,20,25,1),
                            box(2,25,9,15),box(14,27,9,9),box(14,27,9,9)]
        let diffPaths = [d,y,bar,d,points([0,99]),points([90,9])]
        func read(_ frames: [CGRect], _ pen: [[CGPoint]], _ votes: [String] = []) async -> InkReading {
            let line = InkRecognition(boxes: frames, paths: pen, trailingEquals: true)
            return await line.read { ids in InkSample(heads: ids.count == pen.count ? votes : []) }
        }
        var failures = [String]()
        func verify(_ sample: InkReading, _ expected: String, _ title: String) {
            if case .answer(_, let value) = AutoDecision.evaluate(sample), value == expected { return }
            failures.append(title)
        }
        verify(await read(sum, sumPaths), "= 10", "5+5")
        verify(await read(power, [five,three]), "= 125", "5³")
        verify(await read(power, [five,four]), "= 625", "5⁴")
        verify(await read(fraction, [five,bar,five]), "= 1", "5/5")
        var request = await read(differential, diffPaths)
        request.attach(InkReading(choices: ["y=3x^3+5x"]))
        verify(request, "= 9x² + 5", "dy/dx")
        let conflicting = await read(sum, sumPaths, ["6+6"])
        if conflicting.approved != nil || !conflicting.choices.contains("5+5=") {
            failures.append("digit conflict")
        }
        return failures
    }

    // This check includes real page coordinates, both bars of the trailing
    // equals sign, spatial grouping and every enabled glyph reader.
    static func pageChecks() async -> [String] {
        typealias Stroke = [CGPoint]
        func stroke(_ codes: [Int], _ x: Int, _ y: Int, _ w: Int, _ h: Int) -> Stroke {
            codes.map { code in
                let px = Double(x)+Double(code/10)*Double(w)/9
                let py = Double(y)+Double(code%10)*Double(h)/9
                return CGPoint(x:px,y:py)
            }
        }
        let five = [90,20,14,43,74,85,87,69,29,8]
        let two = [3,20,60,82,64,9,99]
        let sum = [stroke(five,0,20,16,22),stroke([5,95],21,20,16,22),
                   stroke([50,59],21,20,16,22),stroke(five,42,20,16,22)]
        let power = [stroke(five,0,20,16,22),stroke([60,6,96],21,11,10,13),stroke([70,79],21,11,10,13)]
        let ratio = [stroke(five,4,0,12,16),stroke([0,90],0,20,30,0),stroke(two,4,25,12,16)]
        var failures = [String]()
        func test(_ name: String,_ paths: [Stroke],_ x: Int,_ y: Int,_ heads: [String],_ answer: String?) async -> Bool {
            let all = paths + [stroke([3,93],x,y,16,22),stroke([6,96],x,y,16,22)]
            let boxes = all.map { path in
                path.reduce(CGRect.null) { $0.union(CGRect(x:$1.x-0.5,y:$1.y-0.5,width:1,height:1)) }
            }
            guard SpatialInk.rows(boxes) == [Array(boxes.indices)] else { return false }
            let suffix = SpatialInk.trailingEqualsIndices(boxes)
            guard suffix == Set([paths.count,paths.count+1]) else { return false }
            let reader = InkRecognition(boxes:Array(boxes.dropLast(2)),paths:paths,trailingEquals:true)
            let result = await reader.read { ids in InkSample(heads:ids.count == paths.count ? heads : []) }
            if answer == nil { return result.approved == nil && result.choices.contains(name) }
            guard result.best == name, case .answer(_,let actual) = AutoDecision.evaluate(result) else { return false }
            return actual == answer
        }
        if !(await test("5+5=",sum,63,20,["5→5"],"= 10")) { failures.append("plus") }
        if !(await test("5^4=",power,36,20,[],"= 625")) { failures.append("power") }
        if !(await test("(5)/(2)=",ratio,38,9,[],"= 2.5")) { failures.append("fraction") }
        if !(await test("5+5=",sum,63,20,["6+6","6+6"],nil)) { failures.append("conflict") }
        return failures
    }

    static func run() async -> String {
        let timer = Date()
        var lines = [String]()
        if EquationNet.enabled && Glyph7.enabled && !UserDefaults.standard.bool(forKey:"mathlink.compactDisabled") {
            // Artificial 2 + 7. Check all four steps, including the continuation.
            let ink: [[CGPoint]] = [[CGPoint(x:1,y:5),CGPoint(x:6,y:2),CGPoint(x:10,y:6),CGPoint(x:0,y:16),CGPoint(x:11,y:16)],
                                   [CGPoint(x:19,y:4),CGPoint(x:19,y:16)],
                                   [CGPoint(x:14,y:10),CGPoint(x:24,y:10)],
                                   [CGPoint(x:28,y:3),CGPoint(x:37,y:3),CGPoint(x:33,y:16)]]
            if let model = EquationNet.shared, let input = EquationNet.input(ink), let out = model.logits(input) {
                let k = EquationNet.alphabet.count
                var found = ""
                for i in ink.indices {
                    let offset = i*(k+3)
                    let j = (0..<k).max { out[offset+$0] < out[offset+$1] } ?? 0
                    found.append(EquationNet.alphabet[j])
                }
                lines.append(found == "2+~7" ? "\(EquationNet.version) equations · pass" : "\(EquationNet.version) equations · check model")
            } else { lines.append("\(EquationNet.version) equations · unavailable") }
        } else { lines.append("\(EquationNet.version) equations · off") }
        if Glyph7.enabled && !UserDefaults.standard.bool(forKey:"mathlink.compactDisabled") {
            let ink = [[CGPoint(x:0,y:5),CGPoint(x:12,y:5)],[CGPoint(x:6,y:0),CGPoint(x:6,y:12)]]
            let predicted = Glyph7.shared?.classify(ink).first?.token
            lines.append(predicted == "+" ? "P7 CNN · pass" : "P7 CNN · check model")
        } else { lines.append("P7 CNN · off") }
        if let model = RowNet.shared {
            let text = model.predict(fixture, raised: [], equals: [4])?.text ?? "no reading"
            let ms = Int(Date().timeIntervalSince(timer) * 1000)
            lines.append("RowNet 102M v5 · " + (text == "5y+5=0" ? "pass" : "check output") + " · " + String(ms) + " ms")
            lines.append("Test mask read as " + text)
        } else {
            lines.append("Model unavailable. Use Load RowNet from folder and select the extracted MathLink-Prototype12 folder. The original recognizer is still active.")
        }
        let examples = [
            ("5y+5=0\ny=", "y = -1"),
            ("y=3x^2+x+5\ndy/dx=", "= 6x + 1"),
            ("∫3x²+x+5·dx=", "= x³ + x²/2 + 5x + C"),
            ("f(x)=x+1\nf(x)^2=", "= x² + 2x + 1")
        ]
        var passed = 0
        for (input, expected) in examples {
            let result = InkMathReview.review(input).answer
            if result == expected { passed += 1 }
            else { lines.append("Check " + input + " · " + (result ?? "no answer")) }
        }
        lines.append("Calculator · " + String(passed) + " of 4 passed")
        let misses = await strokeChecks()
        lines.append("Stroke checks · " + String(6 - misses.count) + " of 6 passed")
        if !misses.isEmpty { lines.append("Review " + misses.joined(separator: ", ")) }
        let pageMisses = await pageChecks()
        lines.append("Page layout · " + String(4-pageMisses.count) + " of 4 passed")
        if !pageMisses.isEmpty { lines.append("Check " + pageMisses.joined(separator:", ")) }
        lines.append("Synthetic samples only. Try your own writing next.")
        return lines.joined(separator: "\n")
    }
}

// GitHub distribution also supports ordered parts inside the resource folder.
func bundledModelData(_ url: URL) -> Data? {
    var directory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) else { return nil }
    if !directory.boolValue { return try? Data(contentsOf: url, options: .mappedIfSafe) }
    let name = url.deletingPathExtension().lastPathComponent
    let count = name == "RowNet" ? 39 : 8
    var result = Data()
    result.reserveCapacity(name == "RowNet" ? 103859188 : 20988960)
    for i in 0..<count {
        let path = url.appendingPathComponent(name + String(format: ".%02d",i))
        guard let part = try? Data(contentsOf: path,options: .mappedIfSafe) else { return nil }
        result.append(part)
    }
    return result
}
