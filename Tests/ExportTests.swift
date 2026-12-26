import Foundation
@main struct ExportTests {
    static func main() {
        precondition(MathExport15.latex("1/2=") == "\\frac{1}{2}=")
        precondition(MathExport15.latex("x^2") == "{x}^{2}")
        precondition(MathExport15.latex("sqrt(2)") == "\\sqrt{2}")
        precondition(MathExport15.latex("x=?") == nil)
        print("4 LaTeX checks passed")
    }
}
