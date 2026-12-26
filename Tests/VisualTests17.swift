import Foundation
@main struct VisualTests17 {
    struct Digit:Decodable {let paths:[[[Double]]];let label:String}
    static func main() throws {
        let model = Visual17(URL(fileURLWithPath:"MathInk.swiftpm/Sources/Resources/Visual17.bin"))!
        let ref = try JSONDecoder().decode([String:[[Float]]].self,from:Data(contentsOf:URL(fileURLWithPath:"Tests/visual17.json")))["logits"]!
        if CommandLine.arguments.count<2 {return}
        let rows = try JSONDecoder().decode([Digit].self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
        var diff:Float=0,correct=0
        for (i,row) in rows.enumerated() {
            let p = row.paths.map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
            let z = model.logits(p)!
            if i<10 { diff = max(diff,zip(ref[i],z).map{abs($0-$1)}.max()!) }
            if String(z.firstIndex(of:z.max()!)!) == row.label { correct+=1 }
        }
        print("Visual17",correct,rows.count,"max logit difference",diff)
        precondition(diff<0.001 && correct==3441)
    }
}
