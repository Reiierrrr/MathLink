import Foundation
@main struct Rank20Tests {
    static func main() {
        let bars = [0.0, 0.1].map { y in [CGPoint(x:0,y:y), CGPoint(x:0.3,y:y)] }
        precondition(Rank20.hasEquals(bars))
        precondition(!Rank20.hasEquals([bars[0]]))
        let candidates = [Rank20.Candidate(text:"x-1",logProbability:-1),
                          Rank20.Candidate(text:"x=1",logProbability:-1.7)]
        precondition(Rank20.choose(candidates, strokes:[]) == "x-1")
        precondition(Rank20.choose(candidates, strokes:bars) == "x=1")
        precondition(Rank20.choose(candidates, strokes:[], visual:["x=1"]) == "x=1")
        precondition(Rank20.choose(candidates, strokes:[], visual:["z=1"]) == "x-1")
        precondition(Rank20.penalty("x+",equals:false) == 0.6)
        precondition(Rank20.penalty("x[2)",equals:false) > 0)
        precondition(Rank20.choose([], strokes:[]) == nil)
        print("9 checks passed")
    }
}