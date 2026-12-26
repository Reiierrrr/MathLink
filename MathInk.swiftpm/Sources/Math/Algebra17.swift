import Foundation

typealias Q17 = Rational15
extension Rational15 {
    static var zero:Self { try! Self(0) }
    static var one:Self { try! Self(1) }
    var value:Double { Double(n)/Double(d) }
    var neg:Self { try! Self(-n,d) }
    func plus(_ b:Self) throws -> Self {
        let (p,a1) = n.multipliedReportingOverflow(by:b.d)
        let (q,a2) = d.multipliedReportingOverflow(by:b.n)
        let (r,a3) = d.multipliedReportingOverflow(by:b.d)
        let (s,a4) = p.addingReportingOverflow(q)
        guard !(a1 || a2 || a3 || a4) else { throw MathIssue.tooLarge }
        return try Self(s,r)
    }
    func times(_ b:Self) throws -> Self {
        let (p,a) = n.multipliedReportingOverflow(by:b.n)
        let (q,c) = d.multipliedReportingOverflow(by:b.d)
        guard !a && !c else { throw MathIssue.tooLarge }
        return try Self(p,q)
    }
    func over(_ b:Self) throws -> Self { try times(Self(b.d,b.n)) }
}

struct Poly17 {
    var c:[Q17]
    init(_ terms:[Q17]) {
        c = terms.isEmpty ? [.zero] : terms
        while c.count>1 && c.last!.n == 0 { c.removeLast() }
    }
    var degree:Int { c.count-1 }
    var zero:Bool { degree == 0 && c[0].n == 0 }
    subscript(_ k:Int)->Q17 { k<c.count ? c[k] : .zero }
    func plus(_ other:Self) throws -> Self {
        try Self((0..<max(c.count,other.c.count)).map { try self[$0].plus(other[$0]) })
    }
    func times(_ other:Self) throws -> Self {
        guard degree+other.degree <= 24 else { throw MathIssue.tooLarge }
        var out = [Q17](repeating:.zero,count:degree+other.degree+1)
        for i in c.indices { for j in other.c.indices {
            out[i+j] = try out[i+j].plus(c[i].times(other.c[j]))
        }}
        return Self(out)
    }
    func value(_ x:Q17) throws -> Q17 {
        try c.reversed().reduce(Q17.zero) { try $0.times(x).plus($1) }
    }
    func derivative() throws -> Self {
        try Self(c.indices.dropFirst().map { try c[$0].times(Q17(Int64($0))) })
    }
    func primitive() throws -> Self {
        try Self([.zero]+c.indices.map { try c[$0].over(Q17(Int64($0+1))) })
    }
    static func make(_ node:Expr15) throws -> Self {
        switch node {
        case .symbol("x"): return Self([.zero,.one])
        case .number: return try Self([Q17.exact(node)])
        case .binary(let op,let l,let r):
            let a = try make(l),b = try make(r)
            switch op {
            case "+":return try a.plus(b)
            case "-":return try a.plus(Self(b.c.map(\.neg)))
            case "*":return try a.times(b)
            case "/" where b.degree == 0: return try Self(a.c.map { try $0.over(b.c[0]) })
            case "^" where b.degree == 0 && b.c[0].d == 1 && (0...24).contains(b.c[0].n):
                if b.c[0].n == 0 && (a.zero || a.degree > 0) { throw MathIssue.invalid("Check the domain of the zero power.") }
                return try (0..<Int(b.c[0].n)).reduce(Self([.one])) { p,_ in try p.times(a) }
            default: break
            }
        default: break
        }
        throw MathIssue.invalid("Use a polynomial in x with integer or fractional coefficients.")
    }
    var text:String {
        var result = ""
        for i in c.indices.reversed() where c[i].n != 0 {
            let q = c[i].n < 0 ? c[i].neg : c[i]
            result += c[i].n<0 ? (result.isEmpty ? "-" : " - ") : (result.isEmpty ? "" : " + ")
            if i == 0 || q.n != 1 || q.d != 1 { result += q.text }
            if i>0 { result += i == 1 ? "x" : "x^"+String(i) }
        }
        return result.isEmpty ? "0" : result
    }
    func divideLinear(_ root:Q17) throws -> Self {
        guard degree>0 else { throw MathIssue.tooLarge }
        var copy = c
        for j in stride(from:degree,through:1,by:-1) {
            copy[j-1] = try copy[j-1].plus(copy[j].times(root))
        }
        guard copy[0].n == 0 else { throw MathIssue.invalid("Nonzero remainder.") }
        return Self(Array(copy.dropFirst()))
    }
    func factor() throws -> (String,[Q17],Self) {
        var rest = self,roots = [Q17](),parts = [String]()
        func divisors(_ v:Int64) throws -> [Int64] {
            guard v<=1_000_000 else { throw MathIssue.tooLarge }
            var result = [Int64](),i:Int64 = 1
            while i*i<=v { if v%i == 0 { result.append(i); if i*i != v { result.append(v/i) } }; i+=1 }
            return result
        }
        while rest.degree>0 {
            var root:Q17?
            if rest.c[0].n == 0 { root = .zero }
            else if rest.degree == 1 { root = try rest.c[0].neg.over(rest.c[1]) }
            else {
                var scale:Int64 = 1
                for q in rest.c {
                    var a = scale,b = q.d
                    while b != 0 { (a,b) = (b,a%b) }
                    guard scale/a <= 1_000_000/q.d else { throw MathIssue.tooLarge }
                    scale = scale/a*q.d
                }
                let first = try rest.c[0].times(Q17(scale)), last = try rest.c.last!.times(Q17(scale))
                let ps = try divisors(abs(first.n)),qs = try divisors(abs(last.n))
                search: for p in ps { for q in qs { for signed in [p,-p] {
                    let r = try Q17(signed,q)
                    if try rest.value(r).n == 0 { root = r; break search }
                }}}
            }
            guard let root else { break }
            roots.append(root)
            parts.append(root.n == 0 ? "(x)" : "(x"+(root.n<0 ? "+"+root.neg.text : "-"+root.text)+")")
            rest = try rest.divideLinear(root)
        }
        if rest.text != "1" || parts.isEmpty { parts.insert(rest.degree>0 ? "("+rest.text+")" : rest.text,at:0) }
        return (parts.joined(separator:"·"),roots,rest)
    }
    func solutions() throws -> String {
        if degree == 0 { return zero ? "All real x" : "No solution" }
        let (_,roots,rest) = try factor()
        var output = roots.map(\.text)
        if rest.degree == 2 {
            let a = rest[2],b = rest[1],c = rest[0]
            let disc = try b.times(b).plus(a.times(c).times(Q17(-4)))
            let mid = try b.neg.over(a.times(Q17(2)))
            let radius = try (disc.n<0 ? disc.neg : disc).over(a.times(a).times(Q17(4)))
            let radical = try Algebra17.surd(radius)
            output.append(mid.text+" ± "+radical+(disc.n<0 ? "i" : ""))
        }
        if rest.degree>2 {
            return (output.isEmpty ? "" : "Rational roots: "+output.joined(separator:", ")+"\n")+"Unsolved factor: "+rest.text
        }
        return "x = "+output.joined(separator:", ")
    }
}

enum Algebra17 {
    static func surd(_ q:Q17) throws -> String {
        if q.n == 0 { return "0" }
        guard q.n>0,q.n <= 10_000_000/q.d else { throw MathIssue.tooLarge }
        var rad = q.n*q.d, factor:Int64 = 1,k:Int64 = 2
        while k*k<=rad {
            while rad%(k*k) == 0 { rad /= k*k; factor *= k }
            k += 1
        }
        let scale = try Q17(factor,q.d)
        if rad == 1 { return scale.text }
        return (scale.text=="1" ? "" : scale.text+"·")+"√"+String(rad)
    }
    static func inequality(_ raw:String) throws -> String {
        let source = raw.replacingOccurrences(of:"≤",with:"<=").replacingOccurrences(of:"≥",with:">=")
        guard let op = ["<=",">=","<",">"].first(where:{source.contains($0)}) else { throw MathIssue.invalid("Enter an inequality.") }
        let sides = source.components(separatedBy:op)
        guard sides.count == 2 else { throw MathIssue.invalid("Use a single comparison.") }
        let p = try Poly17.make(Expr15.parse("("+sides[0]+")-("+sides[1]+")"))
        guard p.degree <= 2 else { throw MathIssue.invalid("Use degree one or two.") }
        let positive = op.hasPrefix(">"), inclusive = op.hasSuffix("=")
        let outside = (p.c.last!.n>0) == positive
        if p.degree==0 { return (p.zero ? inclusive : outside) ? "All real x" : "No solution" }
        let sign = inclusive ? "≤" : "<"
        if p.degree == 1 {
            let root = try p[0].neg.over(p[1]).text
            return outside ? root+" "+sign+" x" : "x "+sign+" "+root
        }
        let a = p[2],b = p[1]
        let disc = try b.times(b).plus(a.times(p[0]).times(Q17(-4)))
        if disc.n<0 { return outside ? "All real x" : "No solution" }
        let m = try b.neg.over(a.times(Q17(2))).text
        if disc.n==0 { return outside ? (inclusive ? "All real x":"x ≠ "+m) : (inclusive ? "x = "+m:"No solution") }
        let s = try surd(disc.over(a.times(a).times(Q17(4))))
        let lo = "("+m+" − "+s+")",hi = "("+m+" + "+s+")"
        if outside { return "x "+sign+" "+lo+" or "+hi+" "+sign+" x" }
        return lo+" "+sign+" x "+sign+" "+hi
    }
}
