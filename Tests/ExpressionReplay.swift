import Foundation

/// Real expression rows, original pen order, no OCR or answers supplied.
/// Report both the flat decoder (P7 comparison) and the app's review path.
/// Repeated prompts contribute separately to the micro average.
@main struct ExpressionReplay {
    static func main() async throws {
        var count = 0, first = 0, three = 0, app = 0, accepted = 0, falseAccepts = 0, allowed = 0
        var prompts = [String:[Int]](), shown = [String:[Int]]()
        let verbose = ProcessInfo.processInfo.environment["DETAILS"] == "1"
        for file in CommandLine.arguments.dropFirst() {
            let data = try Data(contentsOf:URL(fileURLWithPath:file))
            let rows = try JSONSerialization.jsonObject(with:data) as! [[Any]]
            for row in rows {
                let label = InkCandidates.preferred(row[0] as! String)
                let p = (row[1] as! [[[Double]]]).map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
                let b = p.map { $0.reduce(CGRect.null) { $0.union(CGRect(x:$1.x-0.5,y:$1.y-0.5,width:1,height:1)) } }
                let decoder = LayoutDecoder(boxes:b,paths:p)
                let choices = decoder.candidates().filter { InkGrammar.plausible($0.text) }
                precondition(choices.allSatisfy { $0.covers(p.count) })
                let reading = await InkRecognition(boxes:b,paths:p,trailingEquals:false).read { _ in InkSample(heads:[]) }
                let hit = choices.first?.text == label
                let best = reading.best == label
                count += 1
                if InkGrammar.plausible(label) { allowed += 1 }
                if hit { first += 1 }
                if choices.prefix(3).contains(where: { $0.text == label }) { three += 1 }
                if best { app += 1 }
                if reading.approved != nil { accepted += 1; if !best { falseAccepts += 1 } }
                prompts[label,default:[]].append(hit ? 1 : 0)
                shown[label,default:[]].append(best ? 1 : 0)
                if verbose && (!hit || !best) {
                    print(label,choices.prefix(3).map { $0.text },reading.best,reading.approved != nil ? "APPROVED" : "review", choices.first?.weakest ?? -1)
                }
            }
        }
        let macro = prompts.values.reduce(0.0) { $0 + Double($1.reduce(0,+))/Double($1.count) }/Double(max(1,prompts.count))
        print("rows",count,"unique prompts",prompts.count,"grammar accepts",allowed,"first",first,"top3",three,"equal-prompt average",macro)
        let shownMean = shown.values.reduce(0.0) { $0 + Double($1.reduce(0,+))/Double($1.count) }/Double(max(1,shown.count))
        print("no OCR, app first",app,"equal-prompt average",shownMean,"approved transcripts",accepted,"wrong approved",falseAccepts)
    }
}
