import Foundation
@main struct GraphTests {
    static func main() throws {
        var p = Plot16(seed:"y=ax²+bx+c")
        precondition(p.sliderKeys() == ["a","b","c"])
        p.parameters = ["a":2,"b":1,"c":-3]
        let first = try p.curves()[0]
        precondition(first.value(2) == 7)
        let roots = Curve16.roots(-4,4,first.value)
        precondition(roots.count == 2 && abs(roots[0]+1.5)<1e-6 && abs(roots[1]-1)<1e-6)
        let rational = try Curve16("1/(x-0.031)")
        precondition(rational.segments(p).count == 2)
        precondition(Curve16.roots(-3,3,rational.value).isEmpty)
        let pole = try Curve16("tan(x)")
        precondition(pole.segments(p).count >= 5)
        let circle = try Curve16("cos(t);sin(t)")
        precondition(abs(circle.point(.pi/2).y-1)<1e-8)
        let polar = try Curve16("r=2")
        precondition(abs(polar.point(.pi).x+2)<1e-8)
        let shade = try Curve16("y>=sin(x)")
        precondition(shade.kind == "above")
        let stats = try Stats16("1,3\n2,5\n3,7")
        precondition(stats.mean == 5 && stats.median == 5 && stats.fit?.slope == 2 && stats.correlation == 1)
        let equal = try Stats16("2\n2\n2")
        precondition(equal.variance == 0 && equal.modes == [2] && equal.correlation == nil)
        precondition((try? Stats16("1,2\nx,3")) == nil)
        let saved = try JSONEncoder().encode(p)
        precondition(Plot16.read(saved) == p)
        p.definitions = "a=3\nb=2a\nc=1"
        let linked = try p.curves()[0]
        precondition(linked.value(2) == 25 && p.sliderKeys().isEmpty)
        p.fill = 2; let second = try Curve16("x")
        let simple = try Curve16("0")
        precondition(simple.analysis(p,second).contains("Area ≈ 1"))
        var ms = [Double]()
        for i in 0..<100 {
            let t = ProcessInfo.processInfo.systemUptime
            p.centerX = Double(i)/50
            precondition(!first.segments(p).isEmpty)
            ms.append(1000*(ProcessInfo.processInfo.systemUptime-t))
        }
        print("Graph checks passed. One 480-segment quadratic, Linux CPU median/p95 ms",ms.sorted()[50],ms.sorted()[95])
    }
}
