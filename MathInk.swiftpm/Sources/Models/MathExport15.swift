import Foundation

enum MathExport15 {
    private static func render(_ node:Expr15) -> String? {
        switch node {
        case .number(let n):
            if n == .pi { return "\\pi " }
            if n == exp(1) { return "e" }
            if n.rounded() == n && abs(n)<1e15 { return String(Int64(n)) }
            let parts = String(n).components(separatedBy:"e")
            return parts.count == 2 ? parts[0]+"\\times 10^{"+parts[1]+"}" : parts[0]
        case .symbol(let k): return k
        case .binary(let op,let a,let b):
            guard let x = render(a),let y = render(b) else { return nil }
            switch op {
            case "/": return "\\frac{"+x+"}{"+y+"}"
            case "^": return "{"+x+"}^{"+y+"}"
            default: return "\\left("+x+(op == "*" ? "\\cdot " : String(op))+y+"\\right)"
            }
        case .call(let name,let arg):
            guard let x = render(arg) else { return nil }
            switch name {
            case "!": return "{"+x+"}!"
            case "sqrt": return "\\sqrt{"+x+"}"
            case "abs": return "\\left|"+x+"\\right|"
            default: return "\\"+name+"\\left("+x+"\\right)"
            }
        case .split: return nil
        }
    }
    static func latex(_ source:String) -> String? {
        guard !source.isEmpty,source.count <= 500 else { return nil }
        var rows = [String]()
        for line in source.split(whereSeparator:\.isNewline) {
            let parts = line.components(separatedBy:"=")
            guard parts.count <= 2, !parts[0].isEmpty else { return nil }
            var result = [String]()
            for part in parts {
                if part.isEmpty { result.append(""); continue }
                guard let node = try? Expr15.parse(part),let tex = render(node) else { return nil }
                result.append(tex)
            }
            rows.append(result.joined(separator:"="))
        }
        return rows.isEmpty ? nil : rows.joined(separator:" \\\\ ")
    }
}
