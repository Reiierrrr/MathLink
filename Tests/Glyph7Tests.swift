import Foundation

@main struct Glyph7Tests {
    static func main() throws {
        func fixtures(_ name: String) throws -> [[String:Any]] {
            let bytes = try Data(contentsOf:URL(fileURLWithPath:"ML/"+name+"_metrics.json"))
            let result = try JSONSerialization.jsonObject(with:bytes) as! [String:Any]
            return result["parity"] as! [[String:Any]]
        }
        let old = try fixtures("compact"), current = try fixtures("glyph7")
        guard let model = Glyph7.shared else { fatalError("CNN missing") }
        precondition(old.count == current.count && old.count == 10)
        var f: Float = 0, z: Float = 0
        for (a,b) in zip(old,current) {
            let paths = (a["paths"] as! [[[Double]]]).map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
            let x = Glyph7.features(paths)!
            let out = model.logits(x)!
            precondition(x.count == 808 && out.count == 21)
            f = max(f,zip(x,b["features"] as! [Double]).map { abs($0-Float($1)) }.max()!)
            z = max(z,zip(out,b["logits"] as! [Double]).map { abs($0-Float($1)) }.max()!)
        }
        print("CNN parity",current.count,"max feature error",f,"max logit error",z)
        precondition(f < 0.0001 && z < 0.005)
        precondition(Glyph7(Data()) == nil && model.logits([1]) == nil)
        precondition(Glyph7.features([[]]) == nil)
        precondition(Glyph7.features([[CGPoint(x:Double.nan,y:0)]]) == nil)
        precondition(Glyph7.features([[CGPoint.zero]])?.allSatisfy { $0.isFinite } == true)
    }
}
