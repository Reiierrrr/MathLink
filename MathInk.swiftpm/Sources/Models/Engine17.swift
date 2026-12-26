import Foundation

enum Engine17:String,CaseIterable {
    case solve = "Solve", expand = "Expand", factor = "Factor", inequality = "Inequality", system = "Simultaneous equations"
    case primitive = "Indefinite integral", definite = "Definite integral", derivative = "Derivative",partial = "Partial derivative", limit = "Limit",taylor = "Taylor polynomial"
    case matrix = "Determinant & inverse",vector = "Vector products",complex = "Complex arithmetic",surd = "Simplify square root",sum = "Finite sum",binomial = "Binomial probability"
    var example:String {
        switch self {
        case .solve:return "x^3-6x^2+11x=6"
        case .expand:return "(x+1/3)^3"
        case .factor:return "x^3-4x"
        case .inequality:return "x^2-5x+6<=0"
        case .system:return "2x+y=7\nx-y=2"
        case .primitive:return "x*exp(2x)"
        case .definite:return "3x^2+1"
        case .derivative:return "sin(x^2)"
        case .partial:return "x^2*y+sin(y)"
        case .limit:return "sin(x)/x"
        case .taylor:return "exp(x)"
        case .matrix:return "1 2\n3 4"
        case .vector:return "1 0 0\n0 1 0"
        case .complex:return "(1+2i)/(3-i)"
        case .surd:return "72"
        case .sum:return "x^2"
        case .binomial:return "10,0.5,3"
        }
    }
    var hint:String {
        switch self {
        case .matrix:return "Square matrix. Separate entries with spaces and rows with semicolons or new lines."
        case .system:return "One linear equation per line. Use single-letter variables. e is reserved."
        case .vector:return "Enter two vectors, one per line. Separate components with spaces."
        case .binomial:return "Trials, probability, number of successes. Computes P(X = k)."
        case .limit:return "Two-sided limit at a finite point. Use a rational point."
        case .taylor:return "Through order eight, using radians."
        case .sum:return "Integer endpoints, inclusive. Use x as the index."
        case .definite:return "Use continuous integrands. Numerical checks cannot detect every pole."
        case .factor:return "Extract rational linear factors. Remaining terms may still factor over the reals."
        case .complex:return "Use i for √(−1). Integer powers from 0 to 32."
        case .surd:return "Enter the quantity inside the square root."
        default:return "Use x, integer fractions and parentheses. Angles are in radians."
        }
    }
    func run(_ input:String,_ lower:String="0",_ upper:String="2",_ variable:String="y") throws -> String {
        guard input.count <= 2000 else { throw MathIssue.tooLarge }
        let text = input.trimmingCharacters(in:.whitespacesAndNewlines)
        func q(_ s:String) throws -> Q17 { try Q17.exact(Expr15.parse(s)) }
        switch self {
        case .system:return try Matrix17.system(text)
        case .matrix:return try Matrix17.matrix(text)
        case .vector:return try Matrix17.vectors(text)
        case .inequality:return try Algebra17.inequality(text)
        case .solve:
            let sides = text.components(separatedBy:"=")
            guard sides.count<=2 else { throw MathIssue.invalid("Enter a single equation.") }
            let rhs = sides.count==2 ? sides[1] : "0"
            return try Poly17.make(Expr15.parse("("+sides[0]+")-("+rhs+")")).solutions()
        case .binomial:
            let a = text.components(separatedBy:",").map{$0.trimmingCharacters(in:.whitespaces)}
            guard a.count==3,let n=Int(a[0]),let p=Double(a[1]),let k=Int(a[2]),(0...100000).contains(n),(0...n).contains(k),(0...1).contains(p) else { throw MathIssue.invalid(hint) }
            if p==0 || p==1 { return (p==0 ? k==0 : k==n) ? "1":"0" }
            let logC = lgamma(Double(n+1))-lgamma(Double(n-k+1))-lgamma(Double(k+1))
            return "≈ "+LinearMath.format(exp(logC+Double(k)*log(p)+Double(n-k)*log1p(-p)))
        default:break
        }
        let node = try Expr15.parse(text)
        guard self == .partial || self == .complex || node.variables.isSubset(of:["x"]) else { throw MathIssue.invalid("This operation uses x only.") }
        switch self {
        case .surd:
            let r = try Q17.exact(node)
            return try Algebra17.surd(r.n<0 ? r.neg : r)+(r.n<0 ? "i":"")
        case .expand:return try Poly17.make(node).text
        case .factor:return try Poly17.make(node).factor().0
        case .primitive:return try Calculus17.primitive(node)+" + C"
        case .definite:
            let a = try q(lower),b = try q(upper)
            if let p = try? Poly17.make(node).primitive() { return try p.value(b).plus(p.value(a).neg).text }
            return try "≈ "+LinearMath.format(node.integral(a.value,b.value))
        case .derivative,.partial:
            let key = self == .partial ? variable : "x"
            guard key.count == 1,key.first!.isLetter else { throw MathIssue.invalid("Enter a single variable.") }
            if key == "x",let p = try? Poly17.make(node) { return try p.derivative().text }
            return try node.derivative(key).text+"\nWhere differentiable on the original domain."
        case .limit:return try Calculus17.limit(node,at:q(lower))
        case .taylor:
            let x = try q(lower),series = try Calculus17.series(node,at:x.value)
            var terms = [String]()
            for i in series.indices where series[i] != 0 {
                let base = x.n == 0 ? "x" : "(x-("+x.text+"))"
                let power = i==0 ? "" : "·"+base+(i==1 ? "" : "^"+String(i))
                terms.append((series[i]<0 ? "− " : terms.isEmpty ? "" : "+ ")+LinearMath.format(abs(series[i]))+power)
            }
            return "P₈(x) ≈ "+(terms.isEmpty ? "0" : terms.joined(separator:" "))
        case .sum:
            guard let a=Int(lower),let b=Int(upper),a<=b,a >= -100000,b<=100000,b-a<=10000 else { throw MathIssue.invalid("Use up to 10,001 terms within ±100,000.") }
            if let p = try? Poly17.make(node) { return try (a...b).reduce(Q17.zero) { try $0.plus(p.value(Q17(Int64($1)))) }.text }
            let result = (a...b).reduce(0.0){ $0+node.eval(Double($1)) }
            guard result.isFinite else { throw MathIssue.tooLarge }
            return "≈ "+LinearMath.format(result)
        case .complex:return try Complex17.read(node).text
        default:throw Calculus17.unsupported
        }
    }
}

struct Complex17 {
    let a:Q17,b:Q17
    var text:String {
        if b.n == 0 { return a.text }
        let mag = b.n<0 ? b.neg : b
        return (a.n==0 ? (b.n<0 ? "-" : "") : a.text+(b.n<0 ? " - " : " + "))+(mag.text=="1" ? "" : mag.text)+"i"
    }
    func multiply(_ v:Self) throws -> Self {
        try Self(a:a.times(v.a).plus(b.times(v.b).neg),b:a.times(v.b).plus(b.times(v.a)))
    }
    static func read(_ node:Expr15) throws -> Self {
        if case .symbol("i") = node { return Self(a:.zero,b:.one) }
        if case .binary(let op,let l,let r) = node {
            let u = try read(l),v = try read(r)
            switch op {
            case "+","-":return try Self(a:u.a.plus(op=="+" ? v.a:v.a.neg),b:u.b.plus(op=="+" ? v.b:v.b.neg))
            case "*":return try u.multiply(v)
            case "/":
                let scale = try v.a.times(v.a).plus(v.b.times(v.b))
                let m = try u.multiply(Self(a:v.a,b:v.b.neg))
                return try Self(a:m.a.over(scale),b:m.b.over(scale))
            default:
                guard v.b.n==0,v.a.d==1,(0...32).contains(v.a.n),u.a.n != 0 || u.b.n != 0 || v.a.n>0 else { throw Calculus17.unsupported }
                return try (0..<Int(v.a.n)).reduce(Self(a:.one,b:.zero)){ value,_ in try value.multiply(u) }
            }
        }
        return try Self(a:Q17.exact(node),b:.zero)
    }
}
