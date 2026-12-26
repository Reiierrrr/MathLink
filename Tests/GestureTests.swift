import Foundation
@main struct Gestures {
    static func main() {
        let ink = [10,32,54].map { CGRect(x:$0,y:10,width:16,height:20) }
        let line = [0,20,50,80].map { CGPoint(x:$0,y:40) }
        let oval = (0...64).map { i -> CGPoint in
            let t = Double(i)*Double.pi/32
            return CGPoint(x:40+45*cos(t),y:20+30*sin(t))
        }
        let zigzag = (0...7).map { CGPoint(x:$0%2*85,y:6+4*$0) }
        precondition(Gesture15.detect(line,previous:ink)?.0 == .underline)
        precondition(Gesture15.detect(line,previous:ink+[CGRect(x:24,y:44,width:10,height:12)]) == nil)
        precondition(Gesture15.detect(oval,previous:ink)?.0 == .circle)
        precondition(Gesture15.detect(oval,previous:[ink[0]]) == nil)
        precondition(Gesture15.detect(zigzag,previous:ink)?.1 == [0,1,2])
        print("5 gesture geometry checks passed")
    }
}
