import Foundation
@main struct Engine15 {
 static func main() throws {
    func test(_ x:@autoclosure () throws ->Bool) throws { let ok = try x(); precondition(ok) }
    try test(Rational15.exact(Expr15.parse("1/3+1/6")).text == "1/2")
    try test(Rational15.exact(Expr15.parse("2^-3")).text == "1/8")
    try test(Expr15.parse("5!+50%+2e-3").eval() == 120.502)
    try test(Expr15.parse("-2^2+3x²").eval(2) == 8)
    try test(abs(Expr15.parse("x*sin(x^2)").derivative().eval(1)-sin(1)-2*cos(1)) < 1e-9)
    try test(abs(Expr15.parse("x/(x+1)").derivative().eval(1)-0.25)<1e-9)
    try test(abs(Expr15.parse("sin(x)").integral(0,.pi)-2) < 1e-8)
    try test(Expr15.parse("x^2*y").derivative("y").eval(3) == 9)
    try test(Expr15.parse("x^3").derivative().derivative().eval(3) == 18)
    try test(Live15.resolve("z=x+y\ny=2x+3\nx=5")["z"] == 18)
    try test(Live15.resolve("z=x+y\ny=2x+3\nx=9")["z"] == 30)
    precondition((try? Live15.resolve("z=y\ny=z")) == nil)
    precondition((try? Live15.resolve("x=y")) == nil)
    precondition((try? Expr15.parse("1/x").integral(-1,1)) == nil)
    precondition((try? Expr15.parse("1.2.3")) == nil)
    precondition(Tutor15.hint("2x+6=14\n2x=8\nx=3",level:2).contains("8 ÷ 2 = 4"))
    try test(Units15.solve("F=ma\na=3 m/s²\nm=5000 g") == "F = 15 N")
    try test(Units15.convert(1,"kg*m/s^2","N") == 1)
    try test(Units15.convert(1,"ft","m") == 0.3048)
    try test(Units15.solve("V=IR\nI=5 mA\nR=2 kΩ") == "V = 10 V")
    precondition((try? Units15.solve("F=ma\nm=5 m\na=5 m/s²")) == nil)
    try test(Expr15.parse("if(x<0,-x,x)").eval(-2) == 2)
    try test(Live15.resolve("f(x)=x^2+1\ny=f(2+1)")["y"] == 10)
    precondition((try? Live15.resolve("f(x)=f(x)")) == nil)
    for i in Units15.formulas.indices { _ = try Units15.solve(Units15.example(i)) }
    print("24 engine checks and 13 physics examples passed")
 }
}
