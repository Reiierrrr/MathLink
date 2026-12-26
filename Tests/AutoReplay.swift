import Foundation

/// Strict joint scoring. Identical answers for different transcripts fail.
@main struct AutoReplay {
    struct Sample: Decodable {
        let kind: String
        let label: String
        let paths: [[[Double]]]
        let heads: [String]
    }
    static func main() async throws {
        let verify = ProcessInfo.processInfo.environment["VERIFY17"] == "1"
        UserDefaults.standard.register(defaults:["mathlink.recognitionMode":"Auto","mathlink.skipVerifier17":!verify])
        if verify { precondition(Visual17.shared != nil) }
        for file in CommandLine.arguments.dropFirst() {
            let data = try Data(contentsOf:URL(fileURLWithPath:file))
            let samples = try JSONDecoder().decode([Sample].self,from:data)
            var elapsed = [Double]()
            var counts = [String:[Int]]()
            for s in samples {
                let p = s.paths.map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
                let b = p.map { $0.reduce(CGRect.null) { $0.union(CGRect(x:$1.x-0.5,y:$1.y-0.5,width:1,height:1)) } }
                let start = ProcessInfo.processInfo.systemUptime
                let reading = await InkRecognition(boxes:b,paths:p,trailingEquals:true).read { ids in
                    InkSample(heads:ids.count == p.count ? s.heads : [])
                }
                let exact = reading.best == s.label
                var row = [1,exact ? 1:0,0,0,0,0]
                let decision = AutoDecision.evaluate(reading)
                elapsed.append(1000*(ProcessInfo.processInfo.systemUptime-start))
                switch decision {
                case .review: row[4] = 1
                case .answer(_,let answer):
                    if ProcessInfo.processInfo.environment["EXPORT14"] == "1" { print("RESULT",s.label,reading.best,answer) }
                    let same = InkMathReview.review(s.label).answer == answer
                    row[exact && same ? 2 : 3] = 1
                    if same && !exact { row[5] = 1 }
                }
                if row[2] == 0 { print("MISS",s.label,reading.best,reading.log.first ?? "",reading.hint ?? "") }
                for name in [s.kind,"TOTAL"] {
                    let old = counts[name] ?? Array(repeating:0,count:6)
                    counts[name] = zip(old,row).map(+)
                }
            }
            elapsed.sort()
            if !elapsed.isEmpty { print("Linux replay ms median/p95",elapsed[elapsed.count/2],elapsed[elapsed.count*95/100]) }
            print(file,"[N, exact, exact auto, wrong auto, reviews, wrong transcript with same value]")
            for key in counts.keys.sorted() { print(key,counts[key]!) }
        }
    }
}
