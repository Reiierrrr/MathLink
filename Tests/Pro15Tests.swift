import Foundation
@main struct Pro15Tests {
 static func main() throws {
  let c = try ProMath15.polynomial("(x+1)^2")
  precondition(c == [1,2,1]); precondition(ProMath15.value(c, at: 2) == 9)
  precondition(ProMath15.derivative(c) == [2,2]); precondition(abs(ProMath15.integral([0,0,3], from:0,to:2)-8)<1e-9)
  precondition(ProMath15.checkIdentities("(x+1)^2=x^2+2x+1").issueLine == nil)
  precondition(ProMath15.checkIdentities("x=x+1").issueLine == 1)
  let speed = try ProMath15.convert(72,from:"km/h",to:"m/s"); precondition(abs(speed-20)<1e-9)
  precondition((try? ProMath15.convert(1,from:"kg",to:"m")) == nil)
  let force = try ProMath15.physics("F=ma",2,3); precondition(force == 6)
  let strokes = [[[0.0,0.0],[1,2],[2,3]]]; var personal = PersonalInk15(); personal.learn("7",strokes:strokes)
  precondition(personal.suggest([[[10,10],[12,14],[14,16]]]) == "7")
  precondition(personal.suggest([[[0,0],[0,1],[0,2]]]) == nil)
  let data = try JSONEncoder().encode(personal); let decoded = try JSONDecoder().decode(PersonalInk15.self,from:data); precondition(decoded.suggest(strokes) == "7")
  let sinValue = try Elementary15.evaluate("sin(x)", at: 0)
  precondition(sinValue.derivative == 1)
  let area = try Elementary15.integral("sin(x)", from: 0, to: .pi)
  precondition(abs(area-2)<1e-10)
  precondition((try? Elementary15.integral("1/x", from: -1, to: 1)) == nil)
  precondition((try? Elementary15.evaluate("ln(x)", at: -1)) == nil)
  let expArea = try Elementary15.integral("exp(x)", from: 0, to: 1)
  precondition(abs(expArea-(exp(1.0)-1))<1e-10)
  precondition(InkMathReview.review("2x+6=14\n2x=8\nx=3").issueLine == 3)
  print("18 P15 checks passed")
 }
}
