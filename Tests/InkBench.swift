import Foundation

// Run on local MathWriting holdouts prepared with ML/prepare_ink.py.
// Each example is an entire row with real stroke order and pen lifts.
@main
struct InkBench {
    static func main() throws {
        let args = CommandLine.arguments
        let url = URL(fileURLWithPath: args[1])
        let net = RowNet(url: url)!
        let data = try Data(contentsOf: URL(fileURLWithPath: args[2]))
        let cases = try JSONSerialization.jsonObject(with: data) as! [[Any]]
        var correct = 0, read = 0
        for row in cases {
            let label = InkCandidates.preferred(row[0] as! String)
            let raw = row[1] as! [[[Double]]]
            let paths = raw.map { points in points.map { CGPoint(x: $0[0], y: $0[1]) } }
            var boxes = [CGRect]()
            for trace in paths {
                var box = CGRect.null
                for p in trace { box = box.union(CGRect(x: p.x - 0.5, y: p.y - 0.5, width: 1, height: 1)) }
                boxes.append(box)
            }
            let line = PenLine(boxes: boxes, paths: paths)
            if let out = line.jointCandidate(using: net) {
                read += 1
                if out.text == label { correct += 1 }
            }
        }
        print("Exact", correct, "of", cases.count, "including", cases.count - read, "skipped rows")
    }
}
