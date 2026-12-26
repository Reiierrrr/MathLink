import Foundation

/// Compare real solution sets of polynomial equations without dividing by a
/// possibly zero variable. Unsupported domains are left for manual review.
enum Worked15 {
    static func roots(_ line:String) throws -> [Double]? {
        let sides = line.components(separatedBy:"=")
        guard sides.count == 2, !line.contains("^0") else { throw MathIssue.invalid("Check the equation and its domain.") }
        let c = try ProMath15.polynomial("("+sides[0]+")-("+sides[1]+")")
        if c.count == 1 { return c[0] == 0 ? nil : [] }
        if c.count == 2 { return [-c[0]/c[1]] }
        guard c.count == 3 else { throw MathIssue.invalid("Use degree two or lower.") }
        let d = c[1]*c[1]-4*c[2]*c[0]
        if d < 0 { return [] }
        if d == 0 { return [-c[1]/(2*c[2])] }
        let q = -0.5*(c[1]+(c[1] < 0 ? -sqrt(d) : sqrt(d)))
        return [q/c[2],c[0]/q].sorted()
    }
    static func review(_ source:String,level:Int,mode:Int) -> String {
        if mode == 0 { return Tutor15.hint(source,level:level) }
        let lines = source.split(whereSeparator:\.isNewline).map(String.init)
        guard (2...50).contains(lines.count) else { return "Enter two or more lines." }
        func same(_ a:Double,_ b:Double) -> Bool { abs(a-b) <= 1e-9*max(1,abs(a),abs(b)) }
        do {
            for i in 1..<lines.count {
                let prior = lines[i-1],next = lines[i]
                if mode == 1 {
                    let a = try roots(prior), b = try roots(next)
                    if a == nil && b == nil { continue }
                    guard let a, let b else { return "Line \(i+1) changes whether every real x works." }
                    guard (a+b).allSatisfy(\.isFinite) else { throw MathIssue.tooLarge }
                    let lost = a.filter { x in !b.contains { same($0,x) } }
                    let added = b.filter { x in !a.contains { same($0,x) } }
                    if let root = lost.first ?? added.first {
                        let base = "Line \(i+1) "+(lost.isEmpty ? "adds a solution." : "loses a solution.")
                        if level == 0 { return base }
                        if level == 1 { return base+" Check for division by zero or squaring both sides." }
                        return base+" Test x ≈ "+LinearMath.format(root)+" in both equations."
                    }
                } else {
                    let old = try ProMath15.polynomial(prior)
                    let new = try ProMath15.polynomial(next)
                    let a = mode == 2 ? ProMath15.derivative(old) : old
                    let b = mode == 2 ? new : ProMath15.derivative(new)
                    for k in 0..<max(a.count,b.count) {
                        let x = k < a.count ? a[k] : 0, y = k < b.count ? b[k] : 0
                        if !same(x,y) {
                            var hint = "Check line \(i+1)."
                            if level >= 1 { hint += " Compare the x^\(k) coefficient after differentiating." }
                            if level >= 2 { hint += " Expected \(LinearMath.format(x)), found \(LinearMath.format(y))." }
                            return hint
                        }
                    }
                }
            }
            return mode == 1 ? "Real solution sets match numerically." : "Polynomial coefficients match. Constants of integration may differ."
        } catch { return error.localizedDescription }
    }
}
