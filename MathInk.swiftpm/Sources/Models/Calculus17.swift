import Foundation

enum Calculus17 {
    static let unsupported = MathIssue.invalid("No verified symbolic rule applies to this expression.")
    static func proportional(_ a:Poly17,_ b:Poly17) throws -> Q17 {
        guard !b.zero,a.degree == b.degree else { throw unsupported }
        let q = try a.c.last!.over(b.c.last!)
        for i in a.c.indices {
            let v = try b[i].times(q)
            guard v.n == a[i].n && v.d == a[i].d else { throw unsupported }
        }
        return q
    }
    // Return an expression accepted by the same parser, up to an additive constant.
    static func primitive(_ node:Expr15) throws -> String {
        if let p = try? Poly17.make(node) { return try p.primitive().text }
        if case .binary(let op,let a,let b) = node {
            if op == "+" || op == "-" {
                return try "("+primitive(a)+")"+String(op)+"("+primitive(b)+")"
            }
            if op == "/" {
                let p = try Poly17.make(a),q = try Poly17.make(b)
                let scale = try proportional(p,q.derivative())
                return scale.text+"*ln(abs("+q.text+"))"
            }
            if op == "*" {
                if let p = try? Poly17.make(a) { return try product(p,b) }
                if let p = try? Poly17.make(b) { return try product(p,a) }
            }
        }
        return try product(Poly17([.one]),node)
    }
    static func product(_ p:Poly17,_ fn:Expr15) throws -> String {
        if case .binary("^",let base,let power) = fn {
            let q = try Poly17.make(base),r = try Q17.exact(power)
            let scale = try proportional(p,q.derivative()),k = try r.plus(.one)
            if k.n == 0 { return scale.text+"*ln(abs("+q.text+"))" }
            return try scale.over(k).text+"*("+q.text+")^("+k.text+")"
        }
        guard case .call(let f,let arg) = fn else { throw unsupported }
        let q = try Poly17.make(arg)
        if f=="ln",q.text=="x" {
            let s = try p.primitive()
            return try "("+s.text+")*ln(x)-("+Poly17(Array(s.c.dropFirst())).primitive().text+")"
        }
        guard ["exp","sin","cos"].contains(f) else { throw unsupported }
        if q.degree != 1 {
            let scale = try proportional(p,q.derivative())
            let outer = f=="sin" ? "-cos" : f=="cos" ? "sin" : "exp"
            return scale.text+"*"+outer+"("+q.text+")"
        }
        // Integration by parts terminates as the polynomial degree decreases.
        var name = f, polynomial = p, parts = [String]()
        repeat {
            let sign = name=="sin" ? Q17.one.neg : Q17.one
            name = name=="sin" ? "cos" : name=="cos" ? "sin" : "exp"
            let term = try polynomial.times(Poly17([sign.over(q[1])]))
            parts.append("("+term.text+")*"+name+"("+q.text+")")
            polynomial = try term.derivative().times(Poly17([Q17.one.neg]))
        } while !polynomial.zero
        return parts.joined(separator:"+")
    }
    static func limit(_ node:Expr15,at x:Q17) throws -> String {
        if case .binary("/",let a,let b) = node, var top = try? Poly17.make(a),var bottom = try? Poly17.make(b) {
            guard !bottom.zero else { throw MathIssue.divisionByZero }
            while try bottom.value(x).n == 0 {
                guard try top.value(x).n == 0 else { return "No finite two-sided limit (pole)." }
                top = try top.derivative(); bottom = try bottom.derivative()
            }
            return try top.value(x).over(bottom.value(x)).text
        }
        if let p = try? Poly17.make(node) { return try p.value(x).text }
        if case .binary("/",let a,let b) = node {
            let top = try series(a,at:x.value),bottom = try series(b,at:x.value)
            guard let k = bottom.firstIndex(where:{$0 != 0}),abs(bottom[k])>1e-10 else { throw unsupported }
            if top.prefix(k).contains(where:{$0 != 0}) { throw unsupported }
            return "≈ "+LinearMath.format(top[k]/bottom[k])
        }
        return "≈ "+LinearMath.format(try series(node,at:x.value)[0])
    }
    // Truncated power series, coefficient k equals derivative k divided by k!.
    static func series(_ node:Expr15,at x:Double) throws -> [Double] {
        let zero = [Double](repeating:0,count:9)
        func constant(_ v:Double) -> [Double] { var a = zero;a[0] = v;return a }
        func mul(_ a:[Double],_ b:[Double]) -> [Double] {
            var y = zero
            for i in y.indices { for j in 0...i { y[i] += a[j]*b[i-j] } }
            return y
        }
        func div(_ a:[Double],_ b:[Double]) throws -> [Double] {
            guard b[0] != 0 else { throw MathIssue.divisionByZero }
            var y = a
            for i in y.indices {
                for j in 0..<i { y[i] -= y[j]*b[i-j] }
                y[i] /= b[0]
            }
            return y
        }
        func coeffs(_ e:Expr15) throws -> [Double] {
            switch e {
            case .number(let n): return constant(n)
            case .symbol("x"):var s = constant(x);s[1] = 1;return s
            case .binary(let op,let a,let b):
                let u = try coeffs(a),v = try coeffs(b)
                switch op {
                case "+":return zip(u,v).map(+)
                case "-":return zip(u,v).map(-)
                case "*":return mul(u,v)
                case "/":return try div(u,v)
                default:
                    guard b.variables.isEmpty,v[0].rounded()==v[0],abs(v[0])<=32, v[0] != 0 || u[0] != 0 else { throw unsupported }
                    let p = (0..<Int(abs(v[0]))).reduce(constant(1)) { t,_ in mul(t,u) }
                    return v[0]<0 ? try div(constant(1),p) : p
                }
            case .call(let f,let a):
                let u = try coeffs(a)
                var s = constant(sin(u[0])), c = constant(cos(u[0])), ex = constant(exp(u[0]))
                for k in 1...8 {
                    for j in 1...k {
                        let scale = Double(j)*u[j]/Double(k)
                        s[k] += scale*c[k-j]; c[k] -= scale*s[k-j]; ex[k] += scale*ex[k-j]
                    }
                }
                switch f {
                case "sin":return s
                case "cos":return c
                case "exp":return ex
                case "tan" where abs(c[0])>1e-12:return try div(s,c)
                case "ln" where u[0]>0:
                    let ratio = try div(u.indices.map{Double($0)*u[$0]},u)
                    var v = constant(log(u[0]))
                    for i in 1...8 { v[i] = ratio[i]/Double(i) }
                    return v
                default:throw unsupported
                }
            default: throw unsupported
            }
        }
        let a = try coeffs(node)
        guard a.allSatisfy(\.isFinite) else { throw MathIssue.tooLarge }
        return a
    }
}
