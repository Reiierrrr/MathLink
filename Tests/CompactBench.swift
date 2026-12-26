import Foundation
@main struct CompactBench {
    static func main() throws {
        let args=CommandLine.arguments
        guard let net=CompactGlyphNet.shared else { fatalError("missing compact model") }
        let metric=try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:"ML/compact_metrics.json"))) as! [String:Any]
        let parity=metric["parity"] as! [[String:Any]]
        var maxError: Float=0
        for c in parity {
            let paths=(c["paths"] as! [[[Double]]]).map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
            let features=CompactGlyphNet.features(paths)!
            let expected=c["features"] as! [Double]
            let differences=zip(features,expected).map { abs($0-Float($1)) }
            // A sample exactly on a half pixel may differ by one raster bit due to floating operation order.
            precondition(differences.max()! < 0.0001,"feature parity")
            let logits=net.logits(features)!
            let ref=(c["logits"] as! [Double]).map(Float.init)
            maxError=max(maxError,zip(logits,ref).map{abs($0-$1)}.max()!)
        }
        precondition(maxError<0.005,"logit parity")
        print("Compact Swift/Python parity",parity.count,"max absolute logit error",maxError)
        guard args.count>1 else { return }
        for filename in args.dropFirst() {
            let rows=try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:filename))) as! [[Any]]
            var exact=0, top3=0, oldExact=0, skipped=0, oldSkipped=0
            var ms=[Double](), oldMS=[Double](), errors=[String]()
            let old=RowNet(url:URL(fileURLWithPath:"MathInk.swiftpm/Sources/Resources/RowNet.bin"))!
            for row in rows {
                let label=InkCandidates.preferred(row[0] as! String)
                let paths=(row[1] as! [[[Double]]]).map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
                let boxes=paths.map { $0.reduce(CGRect.null) { $0.union(CGRect(x:$1.x-0.5,y:$1.y-0.5,width:1,height:1)) } }
                let start=Date()
                let candidates=LayoutDecoder(boxes:boxes,paths:paths).candidates()
                ms.append(Date().timeIntervalSince(start)*1000)
                let choices=candidates.filter { InkGrammar.plausible($0.text) }
                if choices.isEmpty { skipped+=1 }
                if choices.first?.text==label { exact+=1 } else { errors.append(label+" -> "+(choices.first?.text ?? "?")) }
                if choices.prefix(3).contains(where:{$0.text==label}) { top3+=1 }
                let t=Date()
                if let out=PenLine(boxes:boxes,paths:paths).jointCandidate(using:old) {
                    if out.text==label { oldExact+=1 }
                } else { oldSkipped+=1 }
                oldMS.append(Date().timeIntervalSince(t)*1000)
            }
            func quantile(_ a:[Double],_ q:Double)->Double { a.isEmpty ? 0 : a.sorted()[min(a.count-1,Int(Double(a.count-1)*q))] }
            print(filename,"n",rows.count,"compact exact",exact,"top3",top3,"skipped",skipped,"v5 exact",oldExact,"v5 skipped",oldSkipped)
            print("median/p95 ms compact",quantile(ms,0.5),quantile(ms,0.95),"v5",quantile(oldMS,0.5),quantile(oldMS,0.95))
            print(errors.prefix(15).joined(separator:" | "))
        }
    }
}
