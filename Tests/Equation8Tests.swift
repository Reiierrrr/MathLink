import Foundation

@main struct Equation8Tests {
    static func main() async throws {
        let url = URL(fileURLWithPath:"ML/equation8_metrics.json")
        let meta = try JSONSerialization.jsonObject(with:Data(contentsOf:url)) as! [String:Any]
        let sample = meta["parity"] as! [String:Any]
        let paths = (sample["ink"] as! [[[Double]]]).map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
        let features = (sample["features"] as! [[Double]]).flatMap { $0.map(Float.init) }
        let output = (sample["output"] as! [[Double]]).flatMap { $0.map(Float.init) }
        guard let model = EquationNet.previous, let input = EquationNet.input(paths), let scores = model.logits(input) else {
            fatalError("Missing P8 model or invalid input")
        }
        precondition(input.order == [0,1,2,3])
        precondition(input.features.count == features.count && output.count == scores.count)
        let f = zip(input.features,features).map { abs($0-$1) }.max()!
        let z = zip(scores,output).map { abs($0-$1) }.max()!
        print("P8 Swift/Python parity · max feature error",f,"max output error",z)
        precondition(f < 0.0001 && z < 0.005)
        precondition(EquationNet(Data()) == nil)
        var corrupt = EquationWeights.data!
        corrupt[0] = 0
        precondition(EquationNet(corrupt) == nil)
        precondition(EquationNet.input([]) == nil && EquationNet.input([[]]) == nil)
        precondition(EquationNet.input([[CGPoint(x:Double.nan,y:0)]]) == nil)
        precondition(EquationNet.input(Array(repeating:[CGPoint.zero],count:65)) == nil)
        precondition(model.logits(.init(features:[0],order:[0])) == nil)
        let repeated = EquationNet.input([[CGPoint.zero,CGPoint.zero]])!
        precondition(repeated.features.allSatisfy { $0.isFinite })
        precondition(model.logits(repeated)?.count == EquationNet.alphabet.count+3)
        let reordered = [paths[3],paths[1],paths[2],paths[0]]
        precondition(EquationNet.input(reordered)?.order == [3,1,2,0])
        let scaled = paths.map { $0.map { CGPoint(x:32+3*$0.x,y:24+3*$0.y) } }
        let boxes = scaled.map { $0.reduce(CGRect.null) { $0.union(CGRect(x:$1.x-0.5,y:$1.y-0.5,width:1,height:1)) } }
        let decoder = LayoutDecoder(boxes:boxes,paths:scaled)
        let candidates = model.decode(decoder)
        print("P8 row",candidates.first?.text ?? "empty")
        precondition(candidates.first?.text == "2+7")
        precondition(candidates.allSatisfy { $0.covers(scaled.count) })
        precondition(model.decode(LayoutDecoder(boxes:[],paths:scaled)).isEmpty)
        let task = Task { () -> Bool in
            withUnsafeCurrentTask { $0?.cancel() }
            return model.decode(decoder).isEmpty && EquationNet.input(paths) == nil
        }
        let cancelled = await task.value
        precondition(cancelled)
        print("PASS P8 features, quantized output, coverage, stroke order, cancellation and invalid inputs")
    }
}
