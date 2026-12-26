import Foundation

var passed = 0
func expect(_ description: String, _ test: () throws -> Bool) {
    do {
        guard try test() else {
            fatalError("FAIL: \(description)")
        }
        passed += 1
        print("PASS: \(description)")
    } catch {
        fatalError("FAIL: \(description) — \(error)")
    }
}
func rejects(_ expression: String, solve: Bool = true) -> Bool {
    do {
        if solve { _ = try LinearMath.solve(expression) }
        else { _ = try LinearMath.calculate(expression) }
        return false
    } catch { return true }
}

expect("linear equation") { try LinearMath.solve("2x + 6 = 18").same(as: .unique(6)) }
expect("brackets and negative numbers") { try LinearMath.solve("-2(x - 4) = 12").same(as: .unique(-2)) }
expect("x on both sides") { try LinearMath.solve("4x + 1 = 2x + 7").same(as: .unique(3)) }
expect("fractional solution") { try LinearMath.solve("3x = 1").same(as: .unique(1.0 / 3.0)) }
expect("all real solutions") { try LinearMath.solve("2(x+3) = 2x+6") == .all }
expect("no solution") { try LinearMath.solve("x+1=x+2") == .none }
expect("valid algebra step") { try LinearMath.check("2x = 18 - 6", against: "2x + 6 = 18") }
expect("invalid arithmetic step") { try !LinearMath.check("2x = 14", against: "2x + 6 = 18") }
expect("standard precedence") { try LinearMath.calculate("2 + 3 * 4") == 14 }
expect("power before unary minus") { try LinearMath.calculate("-2^2") == -4 }
expect("right-associative exponent") { try LinearMath.calculate("2^3^2") == 512 }
expect("Unicode operators") { try LinearMath.calculate("8÷2×3−1") == 11 }
expect("decimal cancellation") { try LinearMath.solve("0.1x+0.2x=0.3x") == .all }
expect("reject division by zero") { rejects("x/0 = 2") }
expect("reject nonlinear equation") { rejects("x^2=4") }
expect("reject variable denominator") { rejects("1/x=2") }
expect("reject wrong variable") { rejects("y = 4") }
expect("reject malformed equation") { rejects("x=4=5") }
expect("reject incomplete input") { rejects("2 +", solve: false) }
expect("reject ambiguous digit sequences") { rejects("1 2", solve: false) }

expect("two real roots") { Quadratic("1", "-4", "3")?.roots == [1, 3] }
expect("descending parabola") { Quadratic("-1", "4", "-4")?.roots == [2] }
expect("decimal repeated root") { Quadratic("0.1", "0.6", "0.9")?.discriminant == 0 }
expect("no real roots") { Quadratic("1", "0", "2")?.roots == [] }
expect("zero root") { Quadratic("2", "6", "0")?.roots == [-3, 0] }
expect("zero leading coefficient") { Quadratic("0", "1", "2") == nil }
expect("decimal input") { Quadratic("0,5", "−2", "0")?.roots == [0, 4] }
expect("out-of-range rejected") { Quadratic("1001", "1", "1") == nil }
expect("non-finite rejected") { Quadratic("nan", "1", "1") == nil }
expect("limited precision") { Quadratic("0.0001", "1", "1") == nil }
expect("vertex and gradient") {
    guard let curve = Quadratic("1", "-4", "3") else { return false }
    return curve.vertexX == 2 && curve.vertexY == -1 && curve.slope(at: 2) == 0
        && curve.slope(at: 3) == 2 && curve.value(at: 1) == 0
}
expect("scanned calculation") { InkMathReview.evaluate("18 ÷ 3 =") == "= 6" }
expect("scanned equation") { InkMathReview.evaluate("2X + 6 ＝ 18") == "x = 6" }
expect("scanned steps") { InkMathReview.evaluate("2x + 6 = 18\n2x = 12\nx = 6").hasPrefix("All lines") }
expect("scanned step error") { InkMathReview.evaluate("2x + 6 = 18\n2x = 14").hasPrefix("Line 2") }
expect("empty scan") { InkMathReview.evaluate("   ").hasPrefix("Enter") }
expect("explain balance") {
    let r = InkMathReview.review("2x + 6 = 18\n2x = 14\nx = 7")
    return r.issueLine == 2 && r.answer == "x = 6" && r.detail.contains("18 − 6 = 12")
}
expect("first incorrect step only") {
    let r = InkMathReview.review("2x+6=18\n2x=12\nx=7\nx=6")
    return r.issueLine == 3 && r.expression == "x=7" && r.detail.contains("right side should be 6")
}
expect("wrong numeric equality") {
    let r = InkMathReview.review("8+4=10")
    return r.issueLine == 1 && r.answer == "= 12"
}
expect("chained arithmetic lines") {
    let r = InkMathReview.review("8+4\n= 6*2\n=12")
    return r.issueLine == nil && r.answer == "= 12"
}
expect("undefined numeric step") { InkMathReview.review("8/0").answer == nil }
expect("malformed line cannot be inserted") { InkMathReview.review("x=2\nx=").answer == nil }
expect("no unique solution") {
    let r = InkMathReview.review("2x=2x\nx=0")
    return r.issueLine == 2 && r.answer == "All real values of x"
}
expect("invalid scan") { InkMathReview.review("x²=9").answer == nil }
expect("unbalanced right side") { InkMathReview.review("4x-3=9\n4x=6").detail.contains("9 + 3 = 12") }
expect("identity replacing equation") { InkMathReview.review("x=3\n1=1").issueLine == 2 }
expect("Arabic numerals") { InkCandidates.rank(["١٢＋٣"], trailingEquals: true).first == "12+3=" }
expect("alternate multiplication") { InkCandidates.rank(["6x7"], trailingEquals: true).first == "6×7=" }
expect("variable preserved") { InkCandidates.rank(["2X + 6 = 18"], trailingEquals: false).first == "2x+6=18" }
expect("one equals") { InkCandidates.rank(["12+3="], trailingEquals: true).first == "12+3=" }
expect("wrong step preserved") { InkCandidates.rank(["2x=14", "2x=12"], trailingEquals: false).first == "2x=14" }
expect("ambiguous zero") { InkCandidates.rank(["1O+5"], trailingEquals: true).first == "10+5=" }
expect("empty scan") { InkCandidates.rank([], trailingEquals: true).isEmpty }
expect("differentiate") { InkMathReview.review("d/dx(3x³+2x)=").answer == "= 9x² + 2" }
expect("stacked dy dx") { InkMathReview.review("y=3x^3 + 2x\ndy\ndx=").answer == "= 9x² + 2" }
expect("contextual derivative") { InkMathReview.review("y=x²+7\ndy/dx=").answer == "= 2x" }
expect("require function") { InkMathReview.review("dy/dx=").answer == nil }
expect("integrate") { InkMathReview.review("∫(6x²+4)dx=").answer == "= 2x³ + 4x + C" }
expect("power of bracket") { InkMathReview.review("d/dx((x+1)^2)").answer == "= 2x + 2" }
expect("superscript 10") { InkMathReview.review("2¹⁰=").answer == "= 1024" }
expect("numeric superscript 4") { InkMathReview.review("3⁴=").answer == "= 81" }
expect("power of constant") { InkMathReview.review("d/dx(5)").answer == "= 0" }
expect("polynomial limits") { InkMathReview.review("d/dx(x^13)").answer == nil }
expect("reject variable division") { InkMathReview.review("∫1/x dx").answer == nil }
expect("no unsupported function") { InkMathReview.review("d/dx(sin(x))").answer == nil }
expect("solve with trailing equals") { InkMathReview.review("2x+6=18=").answer == "x = 6" }
expect("fraction stack aligned with equals") {
    let boxes = [CGRect(x: 10,y: 10,width: 18,height: 16), CGRect(x: 6,y: 30,width: 30,height: 3),
                 CGRect(x: 9,y: 38,width: 22,height: 14), CGRect(x: 44,y: 26,width: 16,height: 3)]
    let mapped = SpatialInk.baselineBoxes(boxes)
    return mapped[0].midY == mapped[2].midY && mapped[0].midY == boxes[1].midY
}
expect("isolated lines stay separate") {
    let boxes = [CGRect(x: 10,y: 10,width: 12,height: 18),CGRect(x: 10,y: 55,width: 12,height: 18)]
    return SpatialInk.baselineBoxes(boxes) == boxes
}
expect("raised exponent") {
    let boxes = [CGRect(x: 10,y: 25,width: 14,height: 24), CGRect(x: 27,y: 16,width: 8,height: 12)]
    return SpatialInk.elevated(boxes, excluding: []) == [1]
}
expect("square after spatial repair") { InkMathReview.review("2^2=").answer == "= 4" }
expect("degree mode") { InkMathReview.review("sin(30)=").answer == "= 0.5" }
expect("cosine") { InkMathReview.review("cos(60°)=").answer == "= 0.5" }
expect("undefined tangent") { InkMathReview.review("tan(90)=").answer == nil }
expect("ambiguous argument") { InkMathReview.review("sin30+5=").answer == nil }
expect("two column polynomial") { InkMathReview.review("y=3x²+x\ndy/dx=").answer == "= 6x + 1" }
expect("incomplete expression") { InkMathReview.review("3x+5=").answer == nil }
expect("no invented product") { InkCandidates.rank(["3x+5"], trailingEquals: true).first == "3x+5=" }
expect("read product") { InkCandidates.rank(["6x5"], trailingEquals: true).first == "6×5=" }
expect("columns") {
    let boxes = [CGRect(x:445,y:350,width:145,height:35),CGRect(x:816,y:328,width:24,height:22),CGRect(x:849,y:318,width:23,height:14)]
    return SpatialInk.columns([0,1,2], boxes: boxes) == [[0],[1,2]] && !SpatialInk.sameColumn(boxes[0], boxes[1])
}
expect("both raised twos") {
    let a = [CGRect(x:816,y:328,width:24,height:22),CGRect(x:849,y:318,width:23,height:14)]
    let b = [CGRect(x:812,y:416,width:16,height:25),CGRect(x:826,y:397,width:16,height:13)]
    return SpatialInk.elevated(a, excluding: []) == [1] && SpatialInk.elevated(b, excluding: []) == [1]
}
expect("flat 22") {
    SpatialInk.elevated([CGRect(x:0,y:0,width:16,height:25),CGRect(x:20,y:1,width:16,height:24)], excluding: []).isEmpty
}

expect("linked solve request") { InkMathReview.review("5x+10=5\nx=").answer == "x = -1" }

expect("linked y request") { InkMathReview.review("5y+5=0\ny=").answer == "y = -1" }
expect("standalone solve y") { InkMathReview.review("2y+4=10").answer == "y = 3" }
expect("mixed variables are not the same variable") { InkMathReview.review("5y+5x=0\ny=").answer == nil }
expect("missing right hand side") { InkMathReview.review("5y+5=").answer == nil }
expect("y binding") { InkMathReview.review("y=2\n5y+5=").answer == "= 15" }
expect("no implicit solve from a function") { PageAlgebra.solved("y=x+2", for: "y") == nil }
expect("center dot before differential") { InkMathReview.review("∫3x²+x+5·dx=").answer == "= x³ + x²/2 + 5x + C" }
expect("decimal and dot") { InkMathReview.review("∫0.5x⋅dx=").answer == "= x²/4 + C" }
expect("bounded integral") { InkMathReview.review("∫[0,2](3x²+x+5)dx=").answer == "= 20" }
expect("reversed limits") { InkMathReview.review("∫[2,0]xdx=").answer == "= -2" }
expect("malformed upper bound") { InkMathReview.review("∫[2,]xdx=").answer == nil }
expect("function power") { InkMathReview.review("f(x)=x+1\nf(x)²=").answer == "= x² + 2x + 1" }
expect("value") { InkMathReview.review("f(x)=3x²+x+5\nf(2)=").answer == "= 19" }
expect("slope") { InkMathReview.review("f(x)=3x²+x+5\nf′(2)=").answer == "= 13" }
expect("second derivative") { InkMathReview.review("f(x)=3x²+x+5\nf''(x)=").answer == "= 6" }
expect("no definition") { InkMathReview.review("f(2)=").answer == nil }
expect("invalid power") { InkMathReview.review("f(x)=x+1\nf(x)^13=").answer == nil }
print("\(passed) checks passed.")

expect("P9 worksheet dependency chain") { Worksheet9.review("x=5\ny=2x+3\nz=x+y\nz=").answer == "z = 18" }
expect("P9 worksheet redefinition") { Worksheet9.review("x=5\nx=x+1\n2x=").answer == "2x = 12" }
expect("P9 undefined variable") { Worksheet9.review("x=y+1").issueLine == 1 }
expect("P9 worksheet rejects equation") { Worksheet9.review("2x=5").answer == nil }
expect("P9 worksheet division by zero") { Worksheet9.review("x=0\n1/x=").issueLine == 2 }
expect("P9 correction candidates") { Correction9.options("5+6", alternatives:["5+8","15+6"]).first?.id == 2 }
expect("P9 correction replacement") { Correction9.replace("5+6", at:2, with:"8") == "5+8" }
