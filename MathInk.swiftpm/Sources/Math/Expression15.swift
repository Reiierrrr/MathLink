import Foundation

/// The graph and calculator share the same syntax tree. Domain failures
/// propagate as NaN internally and must never be printed as solutions.
indirect enum Expr15 {
    case split(Double,Expr15,Expr15)
    case number(Double), symbol(String), call(String,Expr15), binary(Character,Expr15,Expr15)
    static func parse(_ source:String) throws -> Expr15 {
        if source.hasPrefix("if(x<"),source.hasSuffix(")"),source.count <= 180 {
            let fields = source.dropFirst(5).dropLast().components(separatedBy:",")
            guard fields.count == 3,let cut = Double(fields[0]),cut.isFinite else { throw MathIssue.invalid("Use if(x<0,-x,x).") }
            return .split(cut,try parse(fields[1]),try parse(fields[2]))
        }
        var parser = try Reader15(source)
        let result = try parser.expression()
        guard parser.peek == nil else { throw MathIssue.invalid("Unexpected trailing input.") }
        return result
    }
    var variables: Set<String> {
        switch self {
        case .split(_,let a,let b): return a.variables.union(b.variables).union(["x"])
        case .number: return []
        case .symbol(let name): return [name]
        case .call(_,let arg): return arg.variables
        case .binary(_,let a,let b): return a.variables.union(b.variables)
        }
    }
    func eval(_ x:Double = 0,_ env:[String:Double] = [:]) -> Double {
        switch self {
        case .split(let k,let l,let r): return ((env["x"] ?? x) < k ? l : r).eval(x,env)
        case .number(let n): return n
        case .symbol(let k): return env[k] ?? (k == "x" ? x : .nan)
        case .binary(let op,let a,let b):
            let l = a.eval(x,env), r = b.eval(x,env)
            guard l.isFinite,r.isFinite else { return .nan }
            switch op {
            case "+": return l+r
            case "-": return l-r
            case "*": return l*r
            case "/": return r == 0 ? .nan : l/r
            default: return l == 0 && r <= 0 ? .nan : pow(l,r)
            }
        case .call(let f,let a):
            let u = a.eval(x,env)
            guard u.isFinite else { return .nan }
            switch f {
            case "sin": return sin(u)
            case "cos": return cos(u)
            case "tan": return abs(cos(u)) > 1e-12 ? tan(u) : .nan
            case "exp": return exp(u)
            case "ln": return u > 0 ? log(u) : .nan
            case "log": return u > 0 ? log10(u) : .nan
            case "sqrt": return sqrt(u)
            case "abs": return abs(u)
            case "!":
                guard u >= 0,u <= 170,u.rounded() == u else { return .nan }
                return (1..<(Int(u)+1)).reduce(1.0){$0*Double($1)}
            default: return .nan
            }
        }
    }
    var text: String {
        switch self {
        case .split(let k,let l,let r): return "if(x<"+LinearMath.format(k)+","+l.text+","+r.text+")"
        case .number(let n): return LinearMath.format(n)
        case .symbol(let k): return k
        case .binary(let op,let a,let b): return "(\(a.text)\(op)\(b.text))"
        case .call(let name,let a): return name == "!" ? "(\(a.text))!" : name+"("+a.text+")"
        }
    }
    private static func join(_ op:Character,_ a:Self,_ b:Self) -> Self {
        if case .number(let n) = b {
            if n == 1 && "*/^".contains(op) { return a }
            if n == 0 && "+-".contains(op) { return a }
            if n == 0 && op == "*" { return b }
        }
        if case .number(let n) = a {
            if n == 0 && op == "*" { return a }
            if (n == 0 && op == "+") || (n == 1 && op == "*") { return b }
        }
        return .binary(op,a,b)
    }
    func derivative(_ variable:String = "x") throws -> Self {
        let j = Self.join, one = Self.number(1), zero = Self.number(0)
        switch self {
        case .split: throw MathIssue.invalid("Differentiate each branch separately.")
        case .number: return zero
        case .symbol(let name): return name == variable ? one : zero
        case .binary(let op,let a,let b):
            let da = try a.derivative(variable), db = try b.derivative(variable)
            switch op {
            case "+","-": return j(op,da,db)
            case "*": return j("+",j("*",da,b),j("*",a,db))
            case "/": return j("/",j("-",j("*",da,b),j("*",a,db)),j("^",b,.number(2)))
            default:
                if case .number(let n) = b {
                    if n == 1 { return da }
                    return j("*",j("*",b,j("^",a,.number(n-1))),da)
                }
                return j("*",self,j("+",j("*",db,.call("ln",a)),j("/",j("*",b,da),a)))
            }
        case .call(let f,let a):
            let outer: Self
            switch f {
            case "sin": outer = .call("cos",a)
            case "cos": outer = j("*",.number(-1),.call("sin",a))
            case "tan": outer = j("/",one,j("^",.call("cos",a),.number(2)))
            case "exp": outer = self
            case "ln": outer = j("/",one,a)
            case "log": outer = j("/",one,j("*",a,.call("ln",.number(10))))
            case "sqrt": outer = j("/",one,j("*",.number(2),self))
            case "abs": outer = j("/",a,self)
            default: throw MathIssue.invalid("No derivative for this operation.")
            }
            return j("*",outer,try a.derivative(variable))
        }
    }
    /// Composite Simpson with refinement check. Reject detected poles.
    func integral(_ lo:Double,_ hi:Double,_ env:[String:Double] = [:]) throws -> Double {
        func estimate(_ n:Int) throws -> Double {
            let h = (hi-lo)/Double(n)
            var sum = 0.0
            for i in 0...n {
                let y = eval(lo+Double(i)*h,env)
                guard y.isFinite else { throw MathIssue.invalid("Undefined inside these bounds.") }
                sum += y * (i == 0 || i == n ? 1 : i%2 == 1 ? 4 : 2)
            }
            return sum*h/3
        }
        let a = try estimate(499*4), b = try estimate(2048)
        guard b.isFinite, abs(a-b) < 1e-6*max(1,abs(b)) else { throw MathIssue.invalid("Integral did not converge. Check for a pole.") }
        return b
    }
}

private struct Reader15 {
    var chars:[Character]
    var pos = 0
    var peek:Character? { pos < chars.count ? chars[pos] : nil }
    init(_ s:String) throws {
        guard !s.isEmpty,s.count <= 180 else { throw MathIssue.invalid("Enter 1–180 characters.") }
        var z = s
        for (a,b) in [("×","*"),("·","*"),("÷","/"),("−","-"),("²","^2"),("³","^3"),("√","sqrt"),("π","pi")] { z = z.replacingOccurrences(of:a,with:b) }
        chars = Array(z.filter { !$0.isWhitespace })
    }
    mutating func eat(_ token:Character) -> Bool {
        guard peek == token else { return false }
        pos += 1; return true
    }
    mutating func expression(_ minPrec:Int = 0) throws -> Expr15 {
        var left:Expr15
        if eat("-") { left = .binary("*",.number(-1),try expression(3)) }
        else if eat("+") { left = try expression(3) }
        else if eat("(") {
            left = try expression()
            guard eat(")") else { throw MathIssue.invalid("Close the parenthesis.") }
        } else if let ch = peek, ch.isNumber || ch == "." {
            let start = pos
            while let c = peek, c.isNumber || c == "." { pos += 1 }
            if peek == "E" || peek == "e" {
                let e = pos; pos += 1
                if peek == "+" || peek == "-" { pos += 1 }
                if peek?.isNumber == true { while peek?.isNumber == true { pos += 1 } }
                else { pos = e }
            }
            guard let n = Double(String(chars[start..<pos])), n.isFinite else { throw MathIssue.invalid("Check the number.") }
            left = .number(n)
        } else if let ch = peek,ch.isLetter {
            let suffix = String(chars[pos...])
            if let f = ["sin","cos","tan","ln","log","exp","abs","sqrt"].first(where:{suffix.hasPrefix($0)}) {
                pos += f.count
                guard eat("(") else { throw MathIssue.invalid("Use \(f)(…).") }
                left = .call(f,try expression())
                guard eat(")") else { throw MathIssue.invalid("Close \(f)(…).") }
            } else if suffix.hasPrefix("pi") { pos += 2; left = .number(.pi) }
            else { pos += 1; left = ch == "e" ? .number(exp(1)) : .symbol(String(ch)) }
        } else { throw MathIssue.invalid("Expected a number, variable or function.") }
        while let c = peek {
            if eat("!") { left = .call("!",left); continue }
            if eat("%") { left = .binary("/",left,.number(100)); continue }
            let implied = c.isLetter || c == "("
            let op:Character = implied ? "*" : c
            let prec = op == "^" ? 4 : "*/".contains(op) ? 2 : "+-".contains(op) ? 1 : -1
            if prec < minPrec { break }
            if !implied { pos += 1 }
            left = .binary(op,left,try expression(prec + (op == "^" ? 0 : 1)))
        }
        return left
    }
}

enum Live15 {
    static func resolve(_ text:String, overrides:[String:Double] = [:]) throws -> [String:Double] {
        guard text.count <= 2500 else { throw MathIssue.tooLarge }
        var defs = [String:Expr15](), values = overrides, active = Set<String>()
        var functions = [String:String]()
        let lines = text.split(whereSeparator:\.isNewline)
        for line in lines {
            let parts = line.components(separatedBy:"=").map { $0.trimmingCharacters(in:.whitespaces) }
            if parts.count == 2, ["f(x)","g(x)","h(x)"].contains(parts[0]) {
                let name = String(parts[0].prefix(1))
                guard functions[name] == nil else { throw MathIssue.invalid("Repeated function.") }
                _ = try Expr15.parse(parts[1])
                functions[name] = parts[1]
            }
        }
        func expand(_ raw:String) throws -> String {
            var s = raw
            for _ in 0..<10 {
                guard let k = ["f","g","h"].first(where:{ s.contains($0+"(") }) else { return s }
                guard let body = functions[k],let start = s.range(of:k+"(") else { throw MathIssue.invalid("Define "+k+"(x) first.") }
                var depth = 1, i = start.upperBound
                while i < s.endIndex {
                    if s[i] == "(" { depth += 1 }
                    if s[i] == ")" { depth -= 1 }
                    if depth == 0 { break }
                    i = s.index(after:i)
                }
                guard depth == 0 else { throw MathIssue.invalid("Close the function.") }
                let argument = String(s[start.upperBound..<i])
                _ = try Expr15.parse(argument)
                var replacement = ""
                var rest = body[...]
                while !rest.isEmpty {
                    if rest.hasPrefix("exp(") { replacement += "exp("; rest = rest.dropFirst(4) }
                    else { let c = rest.removeFirst(); replacement += c == "x" ? "("+argument+")" : String(c) }
                }
                s.replaceSubrange(start.lowerBound...i,with:"("+replacement+")")
                guard s.count <= 180 else { throw MathIssue.tooLarge }
            }
            throw MathIssue.invalid("Circular or excessively nested function.")
        }
        guard text.count <= 2500 else { throw MathIssue.tooLarge }
        for line in text.split(whereSeparator:\.isNewline) {
            let pair = line.components(separatedBy:"=").map { $0.trimmingCharacters(in:.whitespaces) }
            if pair.count == 2, ["f(x)","g(x)","h(x)"].contains(pair[0]) { _ = try expand(pair[1]); continue }
            guard pair.count == 2, pair[0].count == 1, pair[0].first!.isLetter, pair[0] != "e", defs[pair[0]] == nil else {
                throw MathIssue.invalid("Use one definition per letter, such as x=5. The constant e is reserved.")
            }
            defs[pair[0]] = try Expr15.parse(expand(pair[1]))
        }
        func visit(_ key:String) throws {
            if values[key] != nil { return }
            guard let node = defs[key] else { throw MathIssue.invalid("Define \(key) first.") }
            guard active.insert(key).inserted else { throw MathIssue.invalid("Circular dependency through \(key).") }
            for k in node.variables.sorted() { try visit(k) }
            let value = node.eval(0,values)
            guard value.isFinite else { throw MathIssue.invalid("Undefined value for \(key).") }
            values[key] = value; active.remove(key)
        }
        for key in defs.keys.sorted() { try visit(key) }
        return values
    }
}

enum Tutor15 {
    static func hint(_ lines:String,level:Int) -> String {
        let report = InkMathReview.review(lines)
        guard let n = report.issueLine,n > 1 else { return report.summary }
        let rows = lines.split(whereSeparator:\.isNewline).map(String.init)
        guard n <= rows.count, let prior = try? LinearMath.solve(rows[n-2]),
              let next = try? LinearMath.solve(rows[n-1]), !prior.same(as:next)
        else { return report.summary }
        if level == 0 { return "Line \(n) changes the solution. Which operation did you apply to both sides?" }
        if level == 1 { return "Substitute your new value into line \(n-1). Do the two sides agree?" }
        if case .unique(let v) = prior,let c = try? ProMath15.polynomial(rows[n-2].components(separatedBy:"=")[0]),
           c.count == 2, c[0] == 0, c[1] != 0, let rhs = try? LinearMath.calculate(rows[n-2].components(separatedBy:"=")[1]) {
            return "Line \(n) · Divide both sides by \(LinearMath.format(c[1])). \(LinearMath.format(rhs)) ÷ \(LinearMath.format(c[1])) = \(LinearMath.format(v))."
        }
        return report.summary
    }
}

struct Rational15 {
    let n:Int64, d:Int64
    init(_ n:Int64,_ d:Int64 = 1) throws {
        guard d != 0 else { throw MathIssue.divisionByZero }
        guard n != .min,d != .min else { throw MathIssue.tooLarge }
        var a = abs(n), b = abs(d)
        while b != 0 { (a,b) = (b,a%b) }
        self.n = (d < 0 ? -n : n)/a; self.d = abs(d)/a
    }
    var text:String { d == 1 ? String(n) : "\(n)/\(d)" }
    static func exact(_ node: Expr15) throws -> Self {
        func safe(_ r:(Int64,Bool)) throws -> Int64 {
            guard !r.1 else { throw MathIssue.tooLarge }
            return r.0
        }
        func mul(_ a:Int64,_ b:Int64) throws -> Int64 { try safe(a.multipliedReportingOverflow(by:b)) }
        switch node {
        case .number(let x):
            guard x.rounded() == x, abs(x) < 1e15 else { throw MathIssue.invalid("Use integer fraction terms.") }
            return try Self(Int64(x))
        case .binary(let op,let l,let r):
            let a = try exact(l), b = try exact(r)
            switch op {
            case "*": return try Self(mul(a.n,b.n),mul(a.d,b.d))
            case "/": return try Self(mul(a.n,b.d),mul(a.d,b.n))
            case "+","-":
                let i = try mul(a.n,b.d), j = try mul(a.d,b.n)
                let n = try safe(op == "+" ? i.addingReportingOverflow(j) : i.subtractingReportingOverflow(j))
                return try Self(n,mul(a.d,b.d))
            default:
                guard b.d == 1,abs(b.n) <= 32, a.n != 0 || b.n > 0 else { throw MathIssue.tooLarge }
                var u:Int64 = 1,v:Int64 = 1
                for _ in 0..<abs(b.n) { u = try mul(u,a.n); v = try mul(v,a.d) }
                return try b.n >= 0 ? Self(u,v) : Self(v,u)
            }
        default: throw MathIssue.invalid("Use integer fraction terms.")
        }
    }
}

struct Units15 {
    // SI dimension exponents in mass, length, time, current and temperature order.
    var scale = 1.0
    var dims = [0,0,0,0,0]
    static let units:[String:(Double,[Int])] = [
        "1":(1,[0,0,0,0,0]),"g":(0.001,[1,0,0,0,0]),"m":(1,[0,1,0,0,0]),"s":(1,[0,0,1,0,0]),
        "min":(60,[0,0,1,0,0]),"h":(3600,[0,0,1,0,0]),"ft":(0.3048,[0,1,0,0,0]),"in":(0.0254,[0,1,0,0,0]),
        "mi":(1609.344,[0,1,0,0,0]),"lb":(0.45359237,[1,0,0,0,0]),"A":(1,[0,0,0,1,0]),"K":(1,[0,0,0,0,1]),
        "N":(1,[1,1,-2,0,0]),"J":(1,[1,2,-2,0,0]),"W":(1,[1,2,-3,0,0]),"V":(1,[1,2,-3,-1,0]),
        "C":(1,[0,0,1,1,0]),"Ω":(1,[1,2,-3,-2,0]),"Hz":(1,[0,0,-1,0,0]),"Pa":(1,[1,-1,-2,0,0]),"T":(1,[1,0,-2,-1,0])]
    static func unit(_ source:String) throws -> Self {
        var current = Self(), sign = 1, token = ""
        guard source.count <= 64 else { throw MathIssue.tooLarge }
        let s = source.trimmingCharacters(in:.whitespaces).replacingOccurrences(of:"²",with:"^2").replacingOccurrences(of:"³",with:"^3")
        for c in s+"*" {
            if !"*/· ".contains(c) { token.append(c); continue }
            let bits = token.components(separatedBy:"^")
            guard bits.count <= 2,let exp = Int(bits.count == 1 ? "1" : bits[1]),(-6...6).contains(exp) else { throw MathIssue.invalid("Check unit exponent.") }
            var name = bits[0], prefix = 1.0
            if units[name] == nil, let first = name.first,
               let factor = ["k":1e3,"c":1e-2,"m":1e-3,"M":1e6,"µ":1e-6,"u":1e-6,"n":1e-9][String(first)] {
                name.removeFirst(); prefix = factor
                if ["min","h","ft","in","mi","lb","1"].contains(name) { throw MathIssue.invalid("Invalid prefix.") }
            }
            guard let (scale,dims) = units[name] else { throw MathIssue.invalid("Unknown unit “\(name)”.") }
            current.scale *= pow(scale*prefix,Double(sign*exp))
            for i in dims.indices { current.dims[i] += dims[i]*sign*exp }
            token = ""; sign = c == "/" ? -1 : 1
        }
        guard current.scale.isFinite,current.scale > 0 else { throw MathIssue.tooLarge }
        return current
    }
    static func convert(_ x:Double,_ from:String,_ to:String) throws -> Double {
        let a = try unit(from), b = try unit(to)
        guard a.dims == b.dims else { throw MathIssue.invalid("Incompatible dimensions.") }
        let value = x*a.scale/b.scale
        guard value.isFinite else { throw MathIssue.tooLarge }
        return value
    }
    // Formula, input units, output unit and expression.
    static let formulas:[(String,[String],String,String)] = [
        ("F=ma",["kg","m/s²"],"N","a*b"),("p=mv",["kg","m/s"],"kg*m/s","a*b"),
        ("v=u+at",["m/s","m/s²","s"],"m/s","a+b*c"),("s=ut+at²/2",["m/s","s","m/s²"],"m","a*b+c*b^2/2"),
        ("E=mv²/2",["kg","m/s"],"J","a*b^2/2"),("E=mgh",["kg","m/s²","m"],"J","a*b*c"),
        ("V=IR",["A","Ω"],"V","a*b"),("P=VI",["V","A"],"W","a*b"),("Q=It",["A","s"],"C","a*b"),
        ("v=fλ",["Hz","m"],"m/s","a*b"),("Q=mcΔT",["kg","J/kg/K","K"],"J","a*b*c"),
        ("F=BIL",["T","A","m"],"N","a*b*c"),("v=d/t",["m","s"],"m/s","a/b")]
    static func keysFor(_ index:Int) -> [String] {
        let symbols = ["ma","mv","uat","uta","mv","mgh","IR","VI","It","fλ","mcΔ","BIL","dt"]
        return symbols[index].map { $0 == "Δ" ? "ΔT" : String($0) }
    }
    static func example(_ index:Int) -> String {
        let f = formulas[index]
        return ([f.0]+zip(keysFor(index),f.1).map { $0+"=1 "+$1 }).joined(separator:"\n")
    }
    static func solve(_ input:String) throws -> String {
        let lines = input.split(whereSeparator:\.isNewline).map { $0.trimmingCharacters(in:.whitespaces) }
        guard let first = lines.first, let f = formulas.first(where:{$0.0 == first.replacingOccurrences(of:" ",with:"")}) else { throw MathIssue.invalid("Choose a formula.") }
        let keys = keysFor(formulas.firstIndex { $0.0 == f.0 }!)
        var env = [String:Double]()
        for line in lines.dropFirst() {
            let pair = line.components(separatedBy:"=").map { $0.trimmingCharacters(in:.whitespaces) }
            guard pair.count == 2, let i = keys.firstIndex(of:pair[0]), let split = pair[1].firstIndex(of:" "),
                  let amount = Double(pair[1][..<split]) else { throw MathIssue.invalid("Enter a value and unit, such as m=5 kg.") }
            let k = ["a","b","c"][i]
            guard env[k] == nil else { throw MathIssue.invalid("Repeated value.") }
            env[k] = try convert(amount,String(pair[1][split...]),f.1[i])
        }
        guard env.count == keys.count else { throw MathIssue.invalid("Supply "+keys.joined(separator:", ")+".") }
        let result = try Expr15.parse(f.3).eval(0,env)
        guard result.isFinite else { throw MathIssue.invalid("Undefined result.") }
        return String(f.0.prefix(1))+" = "+LinearMath.format(result)+" "+f.2
    }
}
