import Foundation

struct Matrix17 {
    typealias Row = [Q17]
    static func parse(_ source:String) throws -> [Row] {
        let rows = source.split { $0 == ";" || $0.isNewline }
        guard (1...8).contains(rows.count) else { throw MathIssue.invalid("Use 1–8 rows.") }
        let m = try rows.map { row in try row.split(whereSeparator:{$0 == "," || $0.isWhitespace}).map { try Q17.exact(Expr15.parse(String($0))) } }
        guard (1...9).contains(m[0].count),m.allSatisfy({ $0.count == m[0].count }) else { throw MathIssue.invalid("Use equally long rows.") }
        return m
    }
    static func eliminate(_ input:[Row],columns:Int) throws -> ([Row],Q17,Int) {
        var m = input,det = Q17.one,rank = 0
        for j in 0..<columns {
            guard let pivot = (rank..<m.count).first(where:{ m[$0][j].n != 0 }) else { det = .zero; continue }
            if pivot != rank { m.swapAt(pivot,rank);det = det.neg }
            let divisor = m[rank][j]
            det = try det.times(divisor)
            m[rank] = try m[rank].map { try $0.over(divisor) }
            for i in m.indices where i != rank {
                let factor = m[i][j].neg
                for k in m[i].indices { m[i][k] = try m[i][k].plus(factor.times(m[rank][k])) }
            }
            rank += 1
        }
        return (m,det,rank)
    }
    static func matrix(_ source:String) throws -> String {
        var m = try parse(source)
        let n = m.count
        guard n == m[0].count else { throw MathIssue.invalid("The matrix must be square.") }
        for i in m.indices { m[i] += m.indices.map { $0 == i ? Q17.one : .zero } }
        let (result,det,rank) = try eliminate(m,columns:n)
        if rank<n { return "det = 0 · no inverse" }
        return "det = "+det.text+"\nInverse\n"+result.map { $0.dropFirst(n).map(\.text).joined(separator:"   ") }.joined(separator:"\n")
    }
    // Extract affine coefficients recursively, rejecting nonlinear cancellations.
    static func system(_ source:String) throws -> String {
        let lines = source.split { $0.isNewline || $0 == ";" }
        guard (1...8).contains(lines.count) else { throw MathIssue.invalid("Enter up to 8 equations.") }
        let nodes = try lines.map { line -> Expr15 in
            let sides = line.components(separatedBy:"=")
            guard sides.count==2 else { throw MathIssue.invalid("Use one = per equation.") }
            return .binary("-",try Expr15.parse(sides[0]),try Expr15.parse(sides[1]))
        }
        let keys = Set(nodes.flatMap { $0.variables }).sorted()
        guard (1...8).contains(keys.count) else { throw MathIssue.invalid("Use 1–8 different variables.") }
        func terms(_ node:Expr15) throws -> Row {
            var c = Row(repeating:.zero,count:keys.count+1)
            if node.variables.isEmpty { c[keys.count] = try Q17.exact(node); return c }
            switch node {
            case .symbol(let name): c[keys.firstIndex(of:name)!] = .one;return c
            case .binary(let op,let lhs,let rhs):
                let a = try terms(lhs), b = try terms(rhs)
                if op == "+" || op == "-" { return try zip(a,b).map { try $0.plus(op == "+" ? $1 : $1.neg) } }
                if op == "*" && lhs.variables.isEmpty { return try b.map { try $0.times(a.last!) } }
                if op == "*" && rhs.variables.isEmpty { return try a.map { try $0.times(b.last!) } }
                if op == "/" && rhs.variables.isEmpty { return try a.map { try $0.over(b.last!) } }
            default:break
            }
            throw MathIssue.invalid("Only linear equations are supported in a system.")
        }
        let (result,_,rank) = try eliminate(nodes.map(terms),columns:keys.count)
        if result.contains(where:{ $0.dropLast().allSatisfy({ $0.n==0 }) && $0.last!.n != 0 }) { return "No solution" }
        if rank<keys.count { return "Infinitely many solutions" }
        return keys.indices.map { keys[$0]+" = "+result[$0].last!.neg.text }.joined(separator:"\n")
    }
    static func vectors(_ source:String) throws -> String {
        let m = try parse(source)
        guard m.count==2,[2,3].contains(m[0].count) else { throw MathIssue.invalid("Enter two 2D or 3D vectors.") }
        let a = m[0],b = m[1]
        let dot = try zip(a,b).reduce(Q17.zero) { try $0.plus($1.0.times($1.1)) }
        func minor(_ i:Int,_ j:Int) throws -> Q17 { try a[i].times(b[j]).plus(a[j].times(b[i]).neg) }
        var output = "Dot product = "+dot.text
        if a.count == 3 { output += "\nCross product = (" + (try [minor(1,2),minor(2,0),minor(0,1)]).map(\.text).joined(separator:", ")+")" }
        else { output += "\nSigned area = "+(try minor(0,1)).text }
        return output
    }
}
