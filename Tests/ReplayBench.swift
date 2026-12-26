import Foundation

@main struct ReplayBench {
    static func main() async throws {
        let args=CommandLine.arguments
        let data=try Data(contentsOf:URL(fileURLWithPath:args[1]))
        let samples=try JSONSerialization.jsonObject(with:data) as! [[String:Any]]
        var counts=[String:[Int]]()
        let start=Date()
        for item in samples {
            let paths=(item["paths"] as! [[[Double]]]).map { $0.map{CGPoint(x:$0[0],y:$0[1])} }
            let boxes=paths.map { $0.reduce(CGRect.null) { $0.union(CGRect(x:$1.x-0.5,y:$1.y-0.5,width:1,height:1)) } }
            let kind=item["kind"] as! String
            let heads=item["heads"] as! [String]
            let r=await InkRecognition(boxes:boxes,paths:paths,trailingEquals:true).read { ids in
                InkSample(heads: ids.count==paths.count ? heads : [])
            }
            var value=counts[kind] ?? [0,0,0,0,0]
            value[0]+=1
            if r.best==item["label"] as! String { value[1]+=1 }
            switch AutoDecision.evaluate(r) {
            case .answer(_,let answer):
                if answer==item["answer"] as! String { value[2]+=1 }
                else { value[3]+=1 }
            case .review: value[4]+=1
            }
            counts[kind]=value
        }
        print("category: [total, exact primary transcript, correct auto, wrong auto, review]")
        for key in counts.keys.sorted() { print(key,counts[key]!) }
        print("seconds",Date().timeIntervalSince(start))
    }
}
