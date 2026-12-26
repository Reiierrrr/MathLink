import Foundation
@main struct WorkedTests {
 static func main() {
    func check(_ s:String,_ m:Int)->String { Worked15.review(s,level:2,mode:m) }
    precondition(check("x^2=x\nx=1",1).contains("loses"))
    precondition(check("x=1\nx^2=1",1).contains("adds"))
    precondition(check("x^2-1=0\n(x-1)(x+1)=0",1).contains("match"))
    precondition(check("x^3+1\n3x^2\n6x",2).contains("match"))
    precondition(check("x^3\n2x^2",2).contains("Expected"))
    precondition(check("2x\nx^2+7",3).contains("match"))
    precondition(check("2x\nx^3",3).contains("Expected"))
    print("7 algebra and calculus step checks passed")
 }
}
