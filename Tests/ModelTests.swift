import Foundation

@main
struct ModelTests {
    struct Example: Decodable {
        let text: String
        let pixels: [[Int]]
        let logits: [Float]
    }
    static func main() throws {
        let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let weights = base.appendingPathComponent("MathInk.swiftpm/Sources/Resources/RowNet.bin")
        let sample = base.appendingPathComponent("ML/parity.json")
        let expected = try JSONDecoder().decode(Example.self, from: Data(contentsOf: sample))
        guard let net = RowNet(url: weights), let z = net.logits(expected.pixels) else {
            fatalError("Missing or invalid network")
        }
        let app = base.appendingPathComponent("MathInk.swiftpm")
        precondition(RowNet.find(in: [app]) != nil)
        precondition(RowNet.find(in: [app.appendingPathComponent("Sources")]) != nil)
        precondition(RowNet.find(in: [weights.deletingLastPathComponent()]) != nil)
        precondition(RowNet.find(in: [sample]) == nil)
        precondition(PrototypeCheck.matches(net))
        precondition(z.count == expected.logits.count)
        let delta = zip(z,expected.logits).map { abs($0.0 - $0.1) }.max() ?? 0
        precondition(delta < 0.002)
        let equals = Set(expected.text.enumerated().compactMap { $0.element == "=" ? $0.offset : nil })
        precondition(net.predict(expected.pixels, raised: [], equals: equals)?.text == expected.text)
        precondition(net.logits([]) == nil && net.logits([[256]]) == nil)
        precondition(net.logits(Array(repeating: [0], count: 13)) == nil)
        precondition(RowNet(url: sample) == nil)
        print("RowNet maximum logit difference", delta)
    }
}
