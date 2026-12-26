import Foundation
@main struct Adapt15 {
    struct Parity: Decodable { let paths: [[[Double]]]; let expected: [Float] }
    struct Digit: Decodable { let label:String; let paths: [[[Double]]]; let writer:Int }
    static func main() async throws {
        let fixture = try JSONDecoder().decode(Parity.self,from:Data(contentsOf:URL(fileURLWithPath:"Tests/layout_parity.json")))
        let net = Layout15(URL(fileURLWithPath:"MathInk.swiftpm/Sources/Resources/Layout15.bin"))!
        let results = net.predict(fixture.paths)!
        let diff = zip(results,fixture.expected).map{abs($0-$1)}.max()!
        print("Layout maximum probability difference",diff)
        precondition(diff < 0.0001)
        var times = [Double]()
        for _ in 0..<51 {
            let t = ProcessInfo.processInfo.systemUptime
            precondition(net.predict(fixture.paths) != nil)
            times.append((ProcessInfo.processInfo.systemUptime-t)*1000)
        }
        print("Linux layout only ms, median/p95",times.sorted()[25],times.sorted()[48])
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let vault = InkVault(folder:dir)
        _ = try await vault.learn("x",fixture.paths)
        let snapshot = try await InkVault(folder:dir).read()
        precondition(snapshot.examples.first?.raw == fixture.paths && snapshot.suggest(fixture.paths) == "x")
        try await vault.remove(snapshot.examples.first!)
        let empty = try await vault.read()
        precondition(empty.examples.isEmpty)
        let legacy = try JSONDecoder().decode(PersonalInk15.self,from:Data("{\"examples\":[{\"label\":\"x\",\"vector\":[1,2]}]}".utf8))
        precondition(legacy.examples.first?.embedding == nil)
        print("Personal persistence, deletion and legacy decode passed")
        if CommandLine.arguments.count < 2 { return }
        let digits = try JSONDecoder().decode([Digit].self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
        let writers = Dictionary(grouping:digits,by:{$0.writer})
        var correct = 0, total = 0, wrong = 0, base = 0, updated = 0
        for (_,samples) in writers {
            var model = PersonalInk15()
            var counts = [String:Int]()
            for sample in samples {
                counts[sample.label,default:0] += 1
                if counts[sample.label]! <= 5 { model.learn(sample.label,strokes:sample.paths,calibration:true) }
                else {
                    total += 1
                    let points = sample.paths.map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
                    let prediction = Glyph7.shared?.classify(points).first.map { String($0.token) }
                    if prediction == sample.label { base += 1 }
                    let guess = model.suggest(sample.paths)
                    if (guess ?? prediction) == sample.label { updated += 1 }
                    if let guess { if guess == sample.label { correct += 1 } else { wrong += 1 } }
                }
            }
        }
        print("PenDigits test writers",writers.count,"held-out",total,"suggestion correct/wrong",correct,wrong,"glyph top-1 before/after",base,updated)
    }
}
