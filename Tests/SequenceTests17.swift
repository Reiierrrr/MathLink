import Foundation
@main struct SequenceTests17 {
    struct Sample:Decodable { let features:[Float];let logits:[Float];let text:String }
    static func main() async throws {
        let model = Sequence17(URL(fileURLWithPath:"MathInk.swiftpm/Sources/Resources/Sequence17.bin"))!
        let ref = try JSONDecoder().decode(Sample.self,from:Data(contentsOf:URL(fileURLWithPath:"Tests/parity17.json")))
        let z = model.logits(ref.features)!
        let error = zip(z,ref.logits).map{abs($0-$1)}.max()!
        print("Max logit error",error)
        precondition(error<0.001 && z.count==ref.logits.count)
        precondition(model.decode(z,Array(0..<(ref.features.count/128))).text==ref.text)
        for file in CommandLine.arguments.dropFirst() {
            let items = try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:file))) as! [[Any]]
            var old=0,new=0,both=0,eligible=0,accepted=0,wrong=0
            var times = [Double]()
            for item in items {
                let raw = item[0] as! String
                let p = (item[1] as! [[[Double]]]).map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
                let boxes = p.map { $0.reduce(CGRect.null) { $0.union(CGRect(x:$1.x-0.5,y:$1.y-0.5,width:1,height:1)) } }
                let reading = await InkRecognition(boxes:boxes,paths:p,trailingEquals:false).read { _ in InkSample(heads:[]) }
                let t = ProcessInfo.processInfo.systemUptime
                let prediction = model.read(p)?.text ?? ""
                times.append((ProcessInfo.processInfo.systemUptime-t)*1000)
                if reading.best == raw { old += 1 }
                if prediction == raw { new += 1 }
                if prediction == raw || reading.best == raw { both += 1 }
                if reading.approved != nil { accepted += 1; if reading.best != raw { wrong+=1 } }
                if InkGrammar.plausible(raw) { eligible+=1 }
            }
            times.sort()
            print(file,items.count,"grammar",eligible,"old",old,"sequence",new,"either (oracle)",both,"old approved",accepted,"wrong",wrong,"sequence ms p50 p95",times[times.count/2],times[times.count*95/100])
        }
    }
}
