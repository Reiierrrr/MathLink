import Foundation
@main struct EngineTests17 {
 static func main() throws {
    var count = 0
    func check(_ condition:@autoclosure () throws -> Bool,_ why:String) throws {
        guard try condition() else { fatalError(why) }; count+=1
    }
    for op in Engine17.allCases { print(op.rawValue,try op.run(op.example)) }
    try check(Engine17.expand.run("(x+1/3)^3")=="x^3 + x^2 + 1/3x + 1/27","expansion")
    try check(Engine17.derivative.run("x^3/3+x/7")=="x^2 + 1/7","exact derivative")
    try check(Engine17.definite.run("x^2","0","1")=="1/3","integral")
    try check(Engine17.system.run("2x+y=7;x-y=2")=="x = 3\ny = 1","system")
    try check(Engine17.system.run("x+y=1;2x+2y=3")=="No solution","inconsistent")
    try check(Engine17.system.run("x+y=1;2x+2y=2")=="Infinitely many solutions","dependent")
    try check(Engine17.matrix.run("1 2;3 4").contains("-2   1"),"inverse")
    try check(Engine17.matrix.run("1 2;2 4").contains("no inverse"),"singular")
    try check(Engine17.vector.run("1 0 0;0 1 0").contains("(0, 0, 1)"),"cross")
    try check(Engine17.complex.run("(1+2i)/(3-i)")=="1/10 + 7/10i","complex")
    try check(Engine17.complex.run("i^4")=="1","power")
    try check(Engine17.surd.run("-72")=="6·√2i","surd")
    try check(Engine17.solve.run("x^2+4=0").contains("2i"),"imaginary roots")
    try check(Engine17.inequality.run("-2x<6")=="-3 < x","sign flip")
    try check(Engine17.inequality.run("x^2<=0")=="x = 0","double root")
    try check(Engine17.limit.run("(x^2-1)/(x-1)","1")=="2","hole")
    try check(Engine17.limit.run("sin(x)/x")=="≈ 1","limit")
    try check(Engine17.limit.run("1/x").contains("pole"),"pole")
    try check(Engine17.sum.run("x^2","1","10")=="385","sum")
    try check(Engine17.binomial.run("2,0.5,1")=="≈ 0.5","binomial")
    try check(abs(Calculus17.series(Expr15.parse("ln(1+x)"),at:0)[4]+0.25)<1e-9,"Taylor")
    try check(abs(Calculus17.series(Expr15.parse("sin(x)"),at:0)[5]-1.0/120)<1e-9,"sine")
    for input in ["x*exp(2x)","x^2*sin(3x)","2x*cos(x^2)","x*ln(x)","2x/(x^2+1)","(2x+1)^3","x^2+cos(x)"] {
        let f = try Expr15.parse(input)
        let answer = try Calculus17.primitive(f)
        let derivative = try Expr15.parse(answer).derivative()
        for x in [0.2,0.8,1.3,2] { try check(abs(derivative.eval(x)-f.eval(x))<1e-7,input) }
    }
    for (op,input) in [(Engine17.system,"xy=1"),(.expand,"1/0"),(.matrix,"1 2;3"),(.complex,"1/0"),(.primitive,"exp(x^2)"),(.binomial,"3,2,1"),(.limit,"abs(x)/x")] {
        try check((try? op.run(input)) == nil,"must reject "+input)
    }
    for i in -6...6 { for j in -6...6 {
        let input = "(x-(\(i)))*(x-(\(j)))"
        let p = try Poly17.make(Expr15.parse(input)),fact = try p.factor()
        try check(fact.1.map(\.n).sorted()==[Int64(i),Int64(j)].sorted(),"roots")
        try check(try Poly17.make(Expr15.parse(fact.0)).text==p.text,"multiply back")
    }}
    print(count,"advanced checks passed")
 }
}
