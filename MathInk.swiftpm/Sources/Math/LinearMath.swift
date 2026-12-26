import Foundation

// A small offline engine. It deliberately rejects nonlinear expressions and
// domains it cannot verify. Coefficients are floating point, not exact CAS.
enum MathIssue: LocalizedError {
    case invalid(String), nonlinear, divisionByZero, tooLarge
    var errorDescription: String? {
        switch self {
        case .invalid(let reason): return reason
        case .nonlinear: return "This checker currently supports linear equations in x only."
        case .divisionByZero: return "Division by zero is undefined."
        case .tooLarge: return "This expression is outside the supported numerical range."
        }
    }
}

struct Affine: Equatable {
    var a: Double
    var b: Double
    static func number(_ n: Double) -> Affine { Affine(a: 0, b: n) }
    static let x = Affine(a: 1, b: 0)
    func checked() throws -> Affine {
        guard a.isFinite, b.isFinite, abs(a) <= 1e12, abs(b) <= 1e12 else { throw MathIssue.tooLarge }
        return self
    }
    func adding(_ rhs: Affine) throws -> Affine { try Affine(a: a + rhs.a, b: b + rhs.b).checked() }
    func subtracting(_ rhs: Affine) throws -> Affine { try Affine(a: a - rhs.a, b: b - rhs.b).checked() }
    func multiply(_ rhs: Affine) throws -> Affine {
        guard a == 0 || rhs.a == 0 else { throw MathIssue.nonlinear }
        return try Affine(a: a * rhs.b + b * rhs.a, b: b * rhs.b).checked()
    }
    func divide(_ rhs: Affine) throws -> Affine {
        guard rhs.a == 0 else { throw MathIssue.nonlinear }
        guard rhs.b != 0 else { throw MathIssue.divisionByZero }
        return try Affine(a: a / rhs.b, b: b / rhs.b).checked()
    }
    func power(_ rhs: Affine) throws -> Affine {
        guard rhs.a == 0 else { throw MathIssue.nonlinear }
        guard abs(rhs.b) <= 12 else { throw MathIssue.tooLarge }
        if a != 0 {
            if rhs.b == 1 { return self }
            // x^0 has a domain caveat at x = 0; do not claim equivalence.
            throw MathIssue.nonlinear
        }
        if b == 0 && rhs.b <= 0 { throw MathIssue.divisionByZero }
        return try Affine.number(pow(b, rhs.b)).checked()
    }
}

enum EquationSolution: Equatable {
    case unique(Double), all, none
    var text: String {
        switch self {
        case .unique(let x): return "x = " + LinearMath.format(x)
        case .all: return "All real values of x"
        case .none: return "No solution"
        }
    }
    func same(as rhs: EquationSolution) -> Bool {
        switch (self, rhs) {
        case (.all, .all), (.none, .none): return true
        case (.unique(let a), .unique(let b)):
            return abs(a - b) <= 1e-9 * max(1, max(abs(a), abs(b)))
        default: return false
        }
    }
}

enum LinearMath {
    static func solve(_ expression: String) throws -> EquationSolution {
        guard expression.count <= 250 else { throw MathIssue.tooLarge }
        let sides = expression.split(separator: "=", omittingEmptySubsequences: false)
        guard sides.count == 2 else { throw MathIssue.invalid("Enter one equation with a single = sign.") }
        var left = try ExpressionParser(String(sides[0]))
        var right = try ExpressionParser(String(sides[1]))
        let lhs = try left.parse()
        let rhs = try right.parse()
        let difference = try lhs.subtracting(rhs)
        let aScale = max(abs(lhs.a), abs(rhs.a))
        let bScale = max(abs(lhs.b), abs(rhs.b))
        if abs(difference.a) <= 1e-12 * aScale {
            return abs(difference.b) <= 1e-12 * bScale ? .all : .none
        }
        let solution = -difference.b / difference.a
        guard solution.isFinite, abs(solution) <= 1e12 else { throw MathIssue.tooLarge }
        return .unique(solution == 0 ? 0 : solution)
    }

    static func calculate(_ expression: String) throws -> Double {
        guard expression.count <= 250 else { throw MathIssue.tooLarge }
        var parser = try ExpressionParser(expression)
        let result = try parser.parse()
        guard result.a == 0 else { throw MathIssue.invalid("For an equation in x, use Solve.") }
        return result.b == 0 ? 0 : result.b
    }

    static func format(_ value: Double) -> String {
        String(format: "%.10g", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    static func check(_ proposed: String, against original: String) throws -> Bool {
        try solve(original).same(as: solve(proposed))
    }
}

private enum Token: Equatable {
    case number(Double), variable, plus, minus, times, divide, power, open, close, end
}

private protocol MathValue {
    static func number(_ n: Double) -> Self
    static var x: Self { get }
    func checked() throws -> Self
    func adding(_ rhs: Self) throws -> Self
    func subtracting(_ rhs: Self) throws -> Self
    func multiply(_ rhs: Self) throws -> Self
    func divide(_ rhs: Self) throws -> Self
    func power(_ rhs: Self) throws -> Self
}
extension Affine: MathValue {}
private typealias ExpressionParser = AlgebraParser<Affine>

private struct AlgebraParser<Value: MathValue> {
    private var tokens: [Token] = []
    private var index = 0

    init(_ input: String) throws {
        let normalized = Calculus.normalize(input).lowercased()
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "·", with: "*")
            .replacingOccurrences(of: "²", with: "^2")
            .replacingOccurrences(of: "³", with: "^3")
        let characters = Array(normalized)
        var i = 0
        while i < characters.count {
            let c = characters[i]
            if c.isWhitespace { i += 1; continue }
            if c.isASCII && (c.isNumber || c == ".") {
                let start = i
                while i < characters.count,
                      characters[i].isASCII && (characters[i].isNumber || characters[i] == ".") { i += 1 }
                guard let n = Double(String(characters[start..<i])), n.isFinite else {
                    throw MathIssue.invalid("Invalid number.")
                }
                tokens.append(.number(n))
                continue
            }
            switch c {
            case "x": tokens.append(.variable)
            case "+": tokens.append(.plus)
            case "-": tokens.append(.minus)
            case "*": tokens.append(.times)
            case "/": tokens.append(.divide)
            case "^": tokens.append(.power)
            case "(": tokens.append(.open)
            case ")": tokens.append(.close)
            default: throw MathIssue.invalid("Unsupported symbol: \(c)")
            }
            i += 1
        }
        tokens.append(.end)
    }

    private var current: Token { tokens[index] }
    private mutating func advance() { if current != .end { index += 1 } }

    mutating func parse() throws -> Value {
        let result = try sum()
        guard current == .end else { throw MathIssue.invalid("Unexpected symbol after expression.") }
        return try result.checked()
    }

    private mutating func sum() throws -> Value {
        var left = try product()
        while current == .plus || current == .minus {
            let op = current
            advance()
            let right = try product()
            if op == .plus { left = try left.adding(right) }
            else { left = try left.subtracting(right) }
        }
        return left
    }

    private mutating func product() throws -> Value {
        var left = try unary()
        while true {
            if current == .times {
                advance(); let right = try unary(); left = try left.multiply(right)
            } else if current == .divide {
                advance(); let right = try unary(); left = try left.divide(right)
            } else if current == .variable || current == .open {
                let right = try unary(); left = try left.multiply(right)
            } else { return left }
        }
    }

    private mutating func unary() throws -> Value {
        if current == .plus { advance(); return try unary() }
        if current == .minus {
            advance(); let value = try unary(); return try Value.number(-1).multiply(value)
        }
        return try exponent()
    }

    private mutating func exponent() throws -> Value {
        let base = try atom()
        if current == .power {
            advance(); let power = try unary(); return try base.power(power)
        }
        return base
    }

    private mutating func atom() throws -> Value {
        switch current {
        case .number(let n): advance(); return try Value.number(n).checked()
        case .variable: advance(); return .x
        case .open:
            advance()
            let value = try sum()
            guard current == .close else { throw MathIssue.invalid("Missing closing parenthesis.") }
            advance(); return value
        default: throw MathIssue.invalid("Expected a number, x or parentheses.")
        }
    }
}

// Fixed-point input keeps the sign of b² − 4ac exact for decimal coefficients.
struct Quadratic {
    let a: Double
    let b: Double
    let c: Double
    let discriminant: Double

    init?(_ first: String, _ second: String, _ third: String) {
        func scaled(_ input: String) -> Int64? {
            let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "−", with: "-")
                .replacingOccurrences(of: ",", with: ".")
            guard text.count <= 12, let number = Double(text), number.isFinite,
                  abs(number) <= 1000 else { return nil }
            let digits = text.drop(while: { $0 == "+" || $0 == "-" })
            guard digits.allSatisfy({ $0.isNumber || $0 == "." }) else { return nil }
            if let dot = digits.firstIndex(of: "."), digits[dot...].count > 4 { return nil }
            return Int64((number * 1000).rounded())
        }
        guard let u = scaled(first), let v = scaled(second), let w = scaled(third), u != 0 else { return nil }
        a = Double(u) / 1000
        b = Double(v) / 1000
        c = Double(w) / 1000
        let square: Int64 = v * v
        let product: Int64 = 4 * u * w
        discriminant = Double(square - product) / 1_000_000.0
    }

    var vertexX: Double { -b / (2 * a) }
    var vertexY: Double { -discriminant / (4 * a) }
    func value(at x: Double) -> Double { (a * x + b) * x + c }
    func slope(at x: Double) -> Double { 2 * a * x + b }
    var roots: [Double] {
        if discriminant < 0 { return [] }
        if discriminant == 0 { return [vertexX] }
        let d = sqrt(discriminant)
        let q = -0.5 * (b + (b < 0 ? -d : d))
        return [q / a, c / q].sorted()
    }
    var span: Double {
        max(2, 1.35 * sqrt(abs(vertexY / a)))
    }
}

struct MathReport {
    let problem: String
    let answer: String?
    let detail: String
    var issueLine: Int? = nil
    var expression: String? = nil

    var summary: String {
        if let line = issueLine { return "Line \(line) · " + detail }
        return detail.isEmpty ? (answer ?? "") : detail
    }
}

enum InkMathReview {
    static func evaluate(_ input: String) -> String { review(input).summary }

    private static func fmt(_ number: Double) -> String {
        LinearMath.format(number == 0 ? 0 : number)
    }

    private static func parse(_ equation: String) throws -> (Affine, Affine) {
        guard equation.count <= 250 else { throw MathIssue.tooLarge }
        let parts = equation.split(separator: "=", omittingEmptySubsequences: false)
        guard parts.count == 2 else { throw MathIssue.invalid("Use one equals sign per line.") }
        var l = try ExpressionParser(String(parts[0]))
        var r = try ExpressionParser(String(parts[1]))
        return (try l.parse(), try r.parse())
    }

    private static func mismatch(_ line: String, previous: String, expected: EquationSolution, actual: EquationSolution) throws -> String {
        let (lhs, rhs) = try parse(line)
        guard case let .unique(x) = expected else {
            return "The original gives “\(expected.text)”. This step gives “\(actual.text)”. Check for a lost term or an invalid division."
        }
        let left = lhs.a * x + lhs.b
        let right = rhs.a * x + rhs.b
        let (oldLeft, oldRight) = try parse(previous)
        if oldLeft.a == lhs.a && lhs.a != 0 && oldRight.a == 0 && rhs.a == 0 {
            let delta = lhs.b - oldLeft.b
            let correct = oldRight.b + delta
            if delta != 0 {
                let action = delta < 0 ? "Subtract" : "Add"
                let direction = delta < 0 ? "from" : "to"
                let sign = delta < 0 ? "−" : "+"
                return "\(action) \(fmt(abs(delta))) \(direction) both sides. On the right, \(fmt(oldRight.b)) \(sign) \(fmt(abs(delta))) = \(fmt(correct)). Your right side gives \(fmt(right))."
            }
        }
        if lhs.a != 0 && rhs.a == 0 {
            return "Substituting \(expected.text) gives \(fmt(left)) on the left and \(fmt(right)) on the right. With this left side, the right side should be \(fmt(left))."
        }
        if rhs.a != 0 && lhs.a == 0 {
            return "Substituting \(expected.text) gives \(fmt(left)) on the left. The right side gives \(fmt(right)). Check the left side."
        }
        if left == right {
            return "This step loses the unique solution and gives “\(actual.text)”. Keep the variable until you isolate it."
        }
        return "Substituting \(expected.text) gives \(fmt(left)) on the left and \(fmt(right)) on the right. Check that you applied the same operation to both sides."
    }

    static func review(_ input: String) -> MathReport {
        let normalized = input.replacingOccurrences(of: "X", with: "x")
            .replacingOccurrences(of: "＝", with: "=")
            .replacingOccurrences(of: "–", with: "-")
        let lines = normalized.split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let first = lines.first else {
            return MathReport(problem: "", answer: nil, detail: "Enter an expression or equation.")
        }
        guard lines.count <= 50 else {
            return MathReport(problem: first, answer: nil, detail: "Check up to 50 lines at once.")
        }
        if let linked = PageAlgebra.review(lines) { return linked }
        if lines.count == 2, let applied = InkBinding.evaluate(lines[0], lines[1]) { return applied }
        if lines.count == 1, let trig = DegreeTrig.review(first) { return trig }
        if lines.count == 1 && InkCandidates.isDefinition(InkCandidates.clean(first)) {
            return MathReport(problem: first, answer: nil, detail: "Choose Differentiate or Integrate, or write dy/dx = or ∫y dx = below this function.")
        }
        if let calculus = Calculus.review(lines) { return calculus }
        if lines.count == 1 && first.hasSuffix("=") && first.contains("x") &&
           !first.contains("d") && !first.contains("∫") && !first.dropLast().contains("=") {
            return MathReport(problem: first, answer: nil, detail: "Give x a value or finish the equation. For multiplication, use ×.", issueLine: 1, expression: first)
        }
        if lines.count == 1 && first.hasSuffix("=") && first.dropLast().contains("=") && first.contains("x") {
            let problem = String(first.dropLast())
            if let original = try? LinearMath.solve(problem) {
                return MathReport(problem: problem, answer: original.text, detail: "")
            }
        }
        var index = 0
        do {
            let algebra = first.contains("x")
            if !algebra {
                var target: Double?
                var problem = first
                for (i, line) in lines.enumerated() {
                    index = i
                    guard line.count <= 250 else { throw MathIssue.tooLarge }
                    let parts = line.split(separator: "=", omittingEmptySubsequences: false)
                    guard parts.count <= 2 else { throw MathIssue.invalid("Use one equals sign per line.") }
                    let lhs = String(parts[0]).trimmingCharacters(in: .whitespaces)
                    if i == 0 { problem = lhs }
                    if lhs.isEmpty && (i == 0 || parts.count == 1) { throw MathIssue.invalid("Missing expression.") }
                    for (j, part) in parts.enumerated() {
                        let value = String(part).trimmingCharacters(in: .whitespaces)
                        if value.isEmpty {
                            if j == 0 && i > 0 { continue }
                            if j == 1 && lines.count == 1 { continue }
                            throw MathIssue.invalid("Missing value.")
                        }
                        guard !value.contains("x") else { throw MathIssue.invalid("Start with the equation in x.") }
                        let result = try LinearMath.calculate(value)
                        if let expected = target {
                            if !EquationSolution.unique(result).same(as: .unique(expected)) {
                                let why = "\(value) evaluates to \(fmt(result)). The original expression gives \(fmt(expected))."
                                return MathReport(problem: problem, answer: "= " + fmt(expected), detail: why,
                                                  issueLine: i + 1, expression: line)
                            }
                        } else { target = result }
                    }
                }
                guard let value = target else { throw MathIssue.invalid("Missing expression.") }
                return MathReport(problem: problem, answer: "= " + fmt(value),
                                  detail: lines.count > 1 ? "All lines give the same value." : "")
            }
            let original = try LinearMath.solve(first)
            for i in lines.indices.dropFirst() {
                index = i
                let step = try LinearMath.solve(lines[i])
                if !original.same(as: step) {
                    let why = try mismatch(lines[i], previous: lines[i - 1], expected: original, actual: step)
                    return MathReport(problem: first, answer: original.text, detail: why,
                                      issueLine: i + 1, expression: lines[i])
                }
            }
            let message = lines.count > 1 ? "All lines have the same solution set." : ""
            return MathReport(problem: first, answer: original.text, detail: message)
        } catch {
            return MathReport(problem: first, answer: nil, detail: error.localizedDescription,
                              issueLine: index + 1, expression: lines[index])
        }
    }
}

enum InkCandidates {
    static let functions = ["sin", "cos", "tan"]

    static func clean(_ input: String) -> String {
        var text = ""
        for ch in Calculus.normalize(input).lowercased() {
            if ch.isWhitespace { continue }
            if let n = ch.wholeNumberValue, (0...9).contains(n) {
                text += String(n)
                continue
            }
            switch ch {
            case "−", "–", "—", "﹣": text += "-"
            case "＝": text += "="
            case "＋": text += "+"
            case "·", "∙", "⋅", "•", "✕", "✖": text += "×"
            case "𝑥", "х": text += "x"
            case "𝑦", "у": text += "y"
            case "⁄", "∕": text += "/"
            case "٫": text += "."
            case "（": text += "("
            case "）": text += ")"
            default: text.append(ch)
            }
        }
        return text
    }

    static func functionName(_ prefix: String) -> String? {
        switch clean(prefix) {
        case "sin", "s1n", "sln", "sın", "5in", "s|n": return "sin"
        case "cos", "c0s", "co5": return "cos"
        case "tan", "tаn": return "tan"
        default: return nil
        }
    }

    static func preferred(_ raw: String) -> String {
        var text = Calculus.notation(raw)
        if let name = functionName(String(text.prefix(3))) {
            let tail = String(text.dropFirst(3)).replacingOccurrences(of: "o", with: "0")
                .replacingOccurrences(of: "º", with: "°")
            return name + tail
        }
        if ["dydx", "dy/d×", "dy/dx", "dyd×"].contains(text.trimmingCharacters(in: CharacterSet(charactersIn: "="))) {
            return "dy/dx" + (text.hasSuffix("=") ? "=" : "")
        }
        if text.hasPrefix("f(×)=") { text = "f(x)=" + text.dropFirst(5) }
        if !text.contains("d") && !text.contains("∫") && !text.contains("y") && !text.contains("f") {
            let digitLike = text.allSatisfy { "0123456789oil|+-*/×÷=().^x".contains($0) }
            if digitLike && text.contains(where: { $0.isNumber }) {
                text = String(text.map { ch -> Character in
                    if ch == "o" { return "0" }
                    if "il|".contains(ch) { return "1" }
                    return ch
                })
            }
            var chars = Array(text)
            let interior = text.hasSuffix("=") ? String(text.dropLast()) : text
            if !interior.contains("=") && chars.count >= 3 {
                for i in 1..<(chars.count - 1) where chars[i] == "x" {
                    if (chars[i-1].isNumber || chars[i-1] == ")") &&
                        (chars[i+1].isNumber || chars[i+1] == "(") { chars[i] = "×" }
                }
            }
            text = String(chars)
        }
        return text
    }

    // Keep the order of the recognition evidence. A plausible numerical
    // result is never evidence that a symbol was written.
    static func rank(_ raw: [String], trailingEquals: Bool) -> [String] {
        var order: [String] = []
        var originals: [String] = []
        func formatted(_ text: String) -> String {
            trailingEquals && !text.hasSuffix("=") ? text + "=" : text
        }
        for original in raw.prefix(60) {
            let text = clean(original)
            guard !text.isEmpty, text.count <= 250 else { continue }
            let option = formatted(preferred(text))
            if !order.contains(option) { order.append(option) }
            let verbatim = formatted(text)
            if verbatim != option && !originals.contains(verbatim) { originals.append(verbatim) }
        }
        return Array((order + originals.filter { !order.contains($0) }).prefix(8))
    }

    static func isDefinition(_ text: String) -> Bool {
        text.hasPrefix("y=") || text.hasPrefix("f(x)=")
    }

    // Join raised runs against the correct base in reading order. The OCR
    // line must match in full, including all other digits and operators.
    static func restore(_ flat: String, powers: [String], baseCount: Int) -> String? {
        guard !powers.isEmpty, powers.count <= 8, !flat.contains("^") else { return nil }
        var text = flat
        if baseCount == 1, powers.count == 1, flat.allSatisfy({ $0.isNumber }),
           flat.count == powers[0].count + 1, flat.hasSuffix(powers[0]) {
            return String(flat.prefix(1)) + "^" + powers[0]
        }
        guard isDefinition(text) || text.hasPrefix("d/dx") || text.hasPrefix("∫") else { return nil }
        var result = ""
        var count = 0
        while let ch = text.first {
            text.removeFirst()
            result.append(ch)
            guard ch == "x", let next = text.first, next.isNumber else { continue }
            let digits = text.prefix(while: { $0.isNumber })
            guard count < powers.count, String(digits) == powers[count] else { return nil }
            result += "^" + powers[count]
            count += 1
            text.removeFirst(digits.count)
        }
        return count == powers.count ? result : nil
    }

    static func fraction(upper: [String], lower: [String], combined: [String]) -> String? {
        let top = upper.prefix(3).map(clean)
        let bottom = lower.prefix(3).map(clean)
        let dy = top.contains { ["dy", "dγ", "∂y"].contains($0) }
        let dx = bottom.contains { ["dx", "d×", "∂x", "∂×"].contains($0) }
        let both = combined.prefix(3).map(preferred).contains { $0 == "dy/dx" || $0 == "dy/dx=" }
        if (dy && dx) || (both && (dy || dx)) { return "dy/dx" }
        if top.first == "d", dx { return "d/dx" }
        guard let a = top.first, let b = bottom.first, numericPart(a), numericPart(b) else { return nil }
        return "(" + a + ")/(" + b + ")"
    }

    private static func numericPart(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 60 && text.allSatisfy { "0123456789+-*/÷×().".contains($0) }
            && (try? LinearMath.calculate(text)) != nil
    }

    static func conflict(_ reading: String, strokes: Int, hasEquals: Bool, heads: [String]) -> String? {
        let text = reading.hasSuffix("=") ? String(reading.dropLast()) : reading
        if hasEquals && !text.contains("=") { return "Check the missing equals sign" }
        if text.allSatisfy({ $0.isNumber }) && (strokes > text.count * 2 || text.count > strokes) {
            return "Only part of the line was read"
        }
        if text.allSatisfy({ $0.isNumber }) && heads.contains(where: { candidate in
            let value = preferred(candidate)
            return functions.contains(where: { value.hasPrefix($0) }) || value.contains("^")
        }) { return "Check the function or raised digits" }
        return nil
    }
}

// Dense coefficients, lowest degree first. All inputs are local and bounded.
private struct Polynomial: MathValue {
    var terms: [Double]
    init(_ values: [Double]) {
        terms = values
        while terms.count > 1 && terms.last == 0 { terms.removeLast() }
    }
    static func number(_ n: Double) -> Polynomial { Polynomial([n]) }
    static var x: Polynomial { Polynomial([0,1]) }
    func checked() throws -> Polynomial {
        guard terms.count <= 25, terms.allSatisfy({ $0.isFinite && abs($0) <= 1e12 }) else { throw MathIssue.tooLarge }
        return self
    }
    func adding(_ rhs: Polynomial) throws -> Polynomial {
        var result = Array(repeating: 0.0, count: max(terms.count, rhs.terms.count))
        for i in terms.indices { result[i] = terms[i] }
        for i in rhs.terms.indices { result[i] += rhs.terms[i] }
        return try Polynomial(result).checked()
    }
    func subtracting(_ rhs: Polynomial) throws -> Polynomial {
        try adding(Polynomial(rhs.terms.map { -$0 }))
    }
    func multiply(_ rhs: Polynomial) throws -> Polynomial {
        var result = Array(repeating: 0.0, count: terms.count + rhs.terms.count - 1)
        for i in terms.indices {
            for j in rhs.terms.indices { result[i+j] += terms[i] * rhs.terms[j] }
        }
        return try Polynomial(result).checked()
    }
    func divide(_ rhs: Polynomial) throws -> Polynomial {
        guard rhs.terms.count == 1 else { throw MathIssue.invalid("Only constant denominators are supported.") }
        guard rhs.terms[0] != 0 else { throw MathIssue.divisionByZero }
        return try Polynomial(terms.map { $0 / rhs.terms[0] }).checked()
    }
    func power(_ rhs: Polynomial) throws -> Polynomial {
        let n = rhs.terms[0]
        guard rhs.terms.count == 1, n.rounded() == n, (0.0...12.0).contains(n) else {
            throw MathIssue.invalid("Use integer powers from 0 to 12.")
        }
        if n == 0 && terms == [0] { throw MathIssue.invalid("Zero to the power zero is undefined.") }
        var result = Polynomial.number(1)
        for _ in 0..<Int(n) { result = try result.multiply(self) }
        return result
    }
    private static func fraction(_ value: Double) -> (Int,Int)? {
        guard value < 1e9, value != value.rounded() else { return nil }
        for denominator in 2...100 {
            let scaled = value * Double(denominator)
            let n = scaled.rounded()
            if n >= 1 && abs(scaled-n) <= 4 * scaled.ulp { return (Int(n), denominator) }
        }
        return nil
    }

    func transformed(integrate: Bool) throws -> Polynomial {
        var values = [Double]()
        if integrate { values.append(0) }
        for (i,v) in terms.enumerated() {
            if integrate { values.append(v / Double(i+1)) }
            else if i > 0 { values.append(v * Double(i)) }
        }
        return try Polynomial(values.isEmpty ? [0] : values).checked()
    }
    var text: String {
        var result = ""
        for i in terms.indices.reversed() where terms[i] != 0 {
            let magnitude = abs(terms[i])
            if !result.isEmpty { result += terms[i] < 0 ? " - " : " + " }
            else if terms[i] < 0 { result += "-" }
            // Keep simple rational coefficients readable, e.g. x³/3.
            let ratio = Self.fraction(magnitude)
            if let ratio {
                if i == 0 || ratio.0 != 1 { result += String(ratio.0) }
            } else if i == 0 || magnitude != 1 { result += LinearMath.format(magnitude) }
            if i > 0 { result += "x" }
            if i > 1 { result += Calculus.raised(i) }
            if let ratio { result += "/" + String(ratio.1) }
        }
        return result.isEmpty ? "0" : result
    }
}

enum Calculus {
    static let digits = Array("⁰¹²³⁴⁵⁶⁷⁸⁹")
    static func raised(_ value: Int) -> String {
        String(String(value).compactMap { digit in digit.wholeNumberValue.map { digits[$0] } })
    }
    static func normalize(_ input: String) -> String {
        var text = ""
        var exponent = false
        for char in input {
            if let number = digits.firstIndex(of: char) {
                if !exponent { text.append("^") }
                text += String(number)
                exponent = true
            } else {
                text.append(char)
                exponent = false
            }
        }
        return text
    }

    static func functionBody(_ source: String) -> String? {
        if source.hasPrefix("y=") { return String(source.dropFirst(2)) }
        if source.hasPrefix("f(x)=") { return String(source.dropFirst(5)) }
        return nil
    }

    // Normalize only complete operators. In particular an isolated S or 5
    // must not turn into an integral based on text alone.
    static func notation(_ input: String) -> String {
        var s = InkCandidates.clean(input)
        for prime in ["′","’","ʹ"] { s = s.replacingOccurrences(of: prime, with: "'") }
        s = s.replacingOccurrences(of: "ⅆ", with: "d")
        s = s.replacingOccurrences(of: "d×", with: "dx")
        // Only normalize a multiplication marker immediately before the differential.
        if s.hasPrefix("∫") {
            for suffix in ["×dx", "*dx"] {
                for end in ["", "="] where s.hasSuffix(suffix + end) {
                    let stem = String(s.dropLast(suffix.count + end.count))
                    if let last = stem.last, last.isNumber || "xy)".contains(last) {
                        s = stem + "dx" + end
                    }
                }
            }
        }
        for alias in ["differentiate","derivative","diff","integrate","integral","int"] {
            if s.hasPrefix(alias + "(") {
                let symbol = alias.hasPrefix("i") ? "∫" : "d/dx"
                return symbol + String(s.dropFirst(alias.count))
            }
        }
        if s.hasPrefix("dydx") { return "dy/dx" + s.dropFirst(4) }
        if s.hasPrefix("ddx") { return "d/dx" + s.dropFirst(3) }
        return s
    }

    static func needsDefinition(_ input: String) -> Bool {
        var s = notation(input)
        if s.hasSuffix("=") { s.removeLast() }
        if functionRequest(s) != nil { return true }
        return ["dy/dx","d/dx","d/dxy","d/dxf(x)","y'","f'(x)","∫y","∫ydx","∫f(x)","∫f(x)dx"].contains(s)
    }

    private enum FunctionRequest {
        case at(Double, derivative: Bool)
        case power(Int)
        case second
    }

    private static func functionRequest(_ s: String) -> FunctionRequest? {
        if ["y''","f''(x)","d^2y/dx^2"].contains(s) { return .second }
        for base in ["f(x)^","(f(x))^","y^"] where s.hasPrefix(base) {
            let digits = s.dropFirst(base.count)
            if let n = Int(digits), String(n) == String(digits), (1...12).contains(n) { return .power(n) }
        }
        for prefix in ["f(","f'("] where s.hasPrefix(prefix) && s.hasSuffix(")") {
            let t = String(s.dropFirst(prefix.count).dropLast())
            if t.count <= 32, t.allSatisfy({ "0123456789.-+".contains($0) }),
               let x = Double(t), x.isFinite, abs(x) <= 1e6 {
                return .at(x, derivative: prefix.contains("'"))
            }
        }
        return nil
    }

    private static func evaluate(_ p: Polynomial, at x: Double) throws -> Double {
        var y = 0.0
        for coefficient in p.terms.reversed() {
            y = y * x + coefficient
            guard y.isFinite, abs(y) <= 1e12 else { throw MathIssue.tooLarge }
        }
        return y
    }

    // Bounds are accepted only when explicitly delimited. Never guess them
    // from the first and last digits of an indefinite integral.
    private static func bounded(_ request: String) throws -> MathReport {
        guard let end = request.firstIndex(of: "]"), request.hasSuffix("dx") else {
            throw MathIssue.invalid("Use ∫[lower,upper](polynomial)dx.")
        }
        let bounds = request[..<end].dropFirst(2).split(separator: ",", omittingEmptySubsequences: false)
        guard bounds.count == 2, let lower = Double(String(bounds[0])), let upper = Double(String(bounds[1])),
              lower.isFinite, upper.isFinite, max(abs(lower),abs(upper)) <= 1e6 else {
            throw MathIssue.invalid("Use two finite numerical bounds.")
        }
        let body = String(request[request.index(after: end)...].dropLast(2))
        guard !body.isEmpty, body.count <= 250 else { throw MathIssue.invalid("Check the integrand.") }
        var parser = try AlgebraParser<Polynomial>(body)
        let integral = try parser.parse().transformed(integrate: true)
        let high = try evaluate(integral, at: upper)
        let value = high - (try evaluate(integral, at: lower))
        guard value.isFinite, abs(value) <= 1e12 else { throw MathIssue.tooLarge }
        return MathReport(problem: request, answer: "= " + LinearMath.format(value),
                          detail: "Evaluate " + integral.text + " at the upper bound and subtract its value at the lower bound.")
    }

    static func review(_ lines: [String]) -> MathReport? {
        guard lines.count <= 3, let last = lines.last else { return nil }
        let items = lines.map(notation)
        var request = items.last ?? ""
        var definition: String?
        if items.count > 1 { definition = functionBody(items[0]) }
        if items.count >= 2 && items[items.count - 2] == "dy" && request.hasPrefix("dx") {
            if items.count == 3 && definition == nil { return nil }
            request = "dy/" + request
        } else if items.count > 1 && (definition == nil || items.count > 2) { return nil }
        if request.hasSuffix("=") { request.removeLast() }
        let integral = request.hasPrefix("∫")
        let contextual = needsDefinition(request)
        guard integral || contextual || request.hasPrefix("d/dx") || request.hasPrefix("dy/dx") else { return nil }
        var formula = request
        do {
            if request.hasPrefix("∫[") && items.count == 1 { return try bounded(request) }
            if contextual {
                guard let definition, !definition.isEmpty else {
                    throw MathIssue.invalid("Write y = … or f(x) = … just above this line, or select a polynomial in Check.")
                }
                formula = definition
            } else if integral {
                formula.removeFirst()
                if formula.hasSuffix("dx") { formula.removeLast(2) }
            } else {
                formula = String(request.dropFirst(request.hasPrefix("dy/dx") ? 5 : 4))
            }
            guard !formula.isEmpty, !formula.contains("=") else {
                throw MathIssue.invalid(integral ? "Enter a polynomial, such as ∫(3x² + 2) dx." : "Enter d/dx(3x² + 2) or use dy/dx below a function.")
            }
            guard formula.count <= 250 else { throw MathIssue.tooLarge }
            guard formula.allSatisfy({ "0123456789x+-*/×÷^().".contains($0) }) else {
                throw MathIssue.invalid("Use a polynomial in x. For bounds use ∫[0,2](x)dx. Other variables and trigonometric integrands are unsupported.")
            }
            let problem = integral ? "∫ " + formula + " dx" : "d/dx(" + formula + ")"
            var parser = try AlgebraParser<Polynomial>(formula)
            let poly = try parser.parse()
            if let action = functionRequest(request) {
                let result: String
                switch action {
                case .at(let x, let derivative):
                    let target = derivative ? try poly.transformed(integrate: false) : poly
                    result = LinearMath.format(try evaluate(target, at: x))
                case .power(let n):
                    result = try poly.power(.number(Double(n))).text
                case .second:
                    result = try poly.transformed(integrate: false).transformed(integrate: false).text
                }
                return MathReport(problem: request, answer: "= " + result, detail: "Using " + items[0])
            }
            let output = try poly.transformed(integrate: integral)
            let result = integral ? (output.text == "0" ? "C" : output.text + " + C") : output.text
            let rule = integral ? "Add one to each power and divide by the new power. Include the integration constant C." : "Multiply each coefficient by its power, then reduce that power by one. Constants differentiate to zero."
            return MathReport(problem: problem, answer: "= " + result, detail: rule)
        } catch {
            return MathReport(problem: last, answer: nil, detail: error.localizedDescription, issueLine: lines.count, expression: last)
        }
    }

}

// All measurements below are in drawing coordinates, independent of zoom.
enum SpatialInk {
    struct Stack {
        let bar: Int
        let upper: [Int]
        let lower: [Int]
        var indices: [Int] { upper + lower + [bar] }
    }

    static func equals(_ first: CGRect, _ second: CGRect) -> Bool {
        let w = max(first.width, second.width)
        let gap = abs(first.midY - second.midY)
        return w >= 3 && min(first.width, second.width) >= w * 0.43 &&
            first.width >= first.height * 1.72 && second.width >= second.height * 1.72 &&
            abs(first.midX - second.midX) <= w * 0.43 && gap >= max(0.9, w * 0.10) && gap <= w * 1.12
    }

    static func equalsPairs(_ boxes: [CGRect]) -> [(Int, Int)] {
        var pairs: [(Int, Int)] = []
        var i = boxes.count - 1
        while i > 0 {
            if equals(boxes[i-1], boxes[i]) { pairs.append((i-1,i)); i -= 2 }
            else { i -= 1 }
        }
        return pairs
    }

    // Select the rightmost completed equality, even when a user goes
    // back to correct a digit after writing it. Never treat a fraction bar
    // as an equals sign, and never discard pen strokes to its right.
    static func trailingEqualsIndices(_ boxes: [CGRect]) -> Set<Int> {
        guard boxes.count > 2 else { return [] }
        var candidates = equalsPairs(boxes)
        if boxes.count <= 220 {
            for i in boxes.indices {
                for j in boxes.indices where j > i + 1 {
                    let a = boxes[i], b = boxes[j], w = max(a.width,b.width)
                    guard equals(a,b), abs(a.midY-b.midY) < w*0.82,
                          abs(a.midX-b.midX)<w*0.22 else { continue }
                    candidates.append((i,j))
                }
            }
        }
        for (i,j) in candidates.sorted(by:{ max(boxes[$0.0].maxX,boxes[$0.1].maxX) > max(boxes[$1.0].maxX,boxes[$1.1].maxX) }) {
            let a = boxes[i], b = boxes[j], edge = max(a.maxX,b.maxX)
            let slack = max(2,max(a.width,b.width)*0.15)
            let lhs = boxes.indices.filter { $0 != i && $0 != j }
            guard lhs.allSatisfy({ boxes[$0].maxX <= edge+slack }),
                  lhs.contains(where:{ boxes[$0].midX < min(a.minX,b.minX) }) else { continue }
            return [i,j]
        }
        return []
    }

    static func columns(_ indices: [Int], boxes: [CGRect]) -> [[Int]] {
        guard !indices.isEmpty else { return [] }
        let sizes = indices.map { max(boxes[$0].height, boxes[$0].width * 0.48) }.sorted()
        let unit = sizes[sizes.count * 3 / 4]
        let gap = min(135, max(10, 1.95 * unit))
        var parts: [[Int]] = []
        var edge = -CGFloat.infinity
        for i in indices.sorted(by: { boxes[$0].minX < boxes[$1].minX }) {
            if boxes[i].minX - edge > gap { parts.append([]) }
            parts[parts.count - 1].append(i)
            edge = max(edge, boxes[i].maxX)
        }
        return parts.map { $0.sorted() }
    }

    static func sameColumn(_ a: CGRect, _ b: CGRect) -> Bool {
        // A long polynomial can extend into a second column. Compare starts.
        let unit = max(6, min(a.height, b.height))
        let overlap = min(a.maxX, b.maxX) - max(a.minX, b.minX)
        return abs(a.minX - b.minX) <= 1.65 * unit && overlap > 0
    }

    static func nearbyDefinition(_ source: CGRect, _ request: CGRect) -> Bool {
        let scale = max(source.height, request.height)
        return sameColumn(source, request) && request.midY > source.midY &&
            request.minY - source.maxY <= 2.7 * scale
    }

    static func stacks(_ boxes: [CGRect]) -> [Stack] {
        var found: [Stack] = []
        let bars = Set(equalsPairs(boxes).flatMap { [$0.0, $0.1] })
        for (i, bar) in boxes.enumerated() where !bars.contains(i) {
            if Task.isCancelled { return [] }
            guard bar.width >= 5, bar.width > bar.height * 2.45, bar.width < 230 else { continue }
            let reach = max(9, min(115, bar.width * 1.15))
            let slack = max(1.5, bar.width * 0.09)
            var top: [Int] = []
            var bottom: [Int] = []
            var crossed = false
            for (j, box) in boxes.enumerated() where i != j {
                guard box.midX >= bar.minX - slack, box.midX <= bar.maxX + slack,
                      max(box.width,box.height) >= max(1.6,bar.height*0.5), box.height <= reach*1.6,
                      abs(box.midY - bar.midY) < reach else { continue }
                if box.maxY <= bar.midY + slack && box.midY < bar.midY - slack {
                    top.append(j)
                } else if box.minY >= bar.midY - slack && box.midY > bar.midY + slack {
                    bottom.append(j)
                } else if box.height > bar.height * 1.8 { crossed = true }
            }
            guard !crossed, (1...12).contains(top.count), (1...12).contains(bottom.count),
                  top.contains(where: { boxes[$0].height > bar.height }),
                  bottom.contains(where: { boxes[$0].height > bar.height }) else { continue }
            found.append(Stack(bar: i, upper: top, lower: bottom))
        }
        return found
    }

    // Preserve the base index of every raised stroke, including a second
    // exponent digit beyond the right edge of the base's search window.
    static func powerBases(_ boxes: [CGRect], excluding skip: Set<Int>) -> [Int: Int] {
        var result: [Int: Int] = [:]
        let order = boxes.indices.filter { !skip.contains($0) }.sorted { boxes[$0].midX < boxes[$1].midX }
        for (n,i) in order.enumerated() {
            if Task.isCancelled { return [:] }
            let small = boxes[i]
            guard small.height >= 1.8, small.width < 2.4 * small.height else { continue }
            var best = CGFloat.infinity
            for j in order.prefix(n).reversed() {
                let base = boxes[j]
                if small.midX - base.midX > 190 { break }
                if let root = result[j] {
                    let h = boxes[root].height
                    let gap = small.minX - base.maxX
                    if gap >= -0.23 * h && gap < 0.38 * h && small.height <= h * 0.86 &&
                        small.height > h * 0.24 && abs(small.midY - base.midY) < 0.29 * h &&
                        small.maxY < boxes[root].midY + 0.12 * h {
                        result[i] = root
                        break
                    }
                    continue
                }
                let h = base.height
                let gap = small.minX - base.maxX
                guard h >= 4, small.height < h * 0.95, small.height > h * 0.24,
                      gap >= -h * 0.36, gap < h * 0.81,
                      small.midY < base.minY + h * 0.26, small.midY > base.minY - h * 0.96,
                      small.width < h * 1.55, base.width < h * 2, small.maxY < base.midY + 0.15 * h
                else { continue }
                let cost = abs(gap) / h + abs(small.midY - base.minY) / h * 0.2
                if cost < best { best = cost; result[i] = j }
            }
        }
        return result
    }

    static func elevated(_ boxes: [CGRect], excluding skip: Set<Int>) -> Set<Int> {
        Set(powerBases(boxes, excluding: skip).keys)
    }

    // A small lowered mark is not a baseline digit. Expose it explicitly
    // rather than silently evaluating unsupported indexed variables.
    static func lowered(_ boxes: [CGRect], excluding skip: Set<Int>) -> Set<Int> {
        var result = Set<Int>()
        let order = boxes.indices.filter { !skip.contains($0) }.sorted { boxes[$0].midX < boxes[$1].midX }
        for (n,i) in order.enumerated() where n > 0 {
            let a = boxes[order[n-1]], b = boxes[i], h = a.height
            guard h >= 5, b.height >= h*0.24, b.height <= h*0.63,
                  b.minX >= a.maxX-h*0.12, b.minX <= a.maxX+h*0.50,
                  b.midY > a.maxY-h*0.09, b.maxY > a.maxY+h*0.13 else { continue }
            result.insert(i)
        }
        return result
    }

    static func baselineBoxes(_ original: [CGRect]) -> [CGRect] {
        var boxes = original
        let fractions = stacks(original)
        var reserved = Set(fractions.flatMap { $0.indices })
        for fraction in fractions {
            let bar = original[fraction.bar]
            for i in fraction.indices { boxes[i] = CGRect(x: bar.minX, y: bar.midY - bar.width / 4, width: bar.width, height: bar.width / 2) }
        }
        for (a,b) in equalsPairs(original) where !reserved.contains(a) && !reserved.contains(b) {
            let pair = original[a].union(original[b])
            boxes[a] = pair
            boxes[b] = pair
            reserved.formUnion([a,b])
        }
        // The dot of a handwritten i may be well above the line centre.
        // Anchor it to a narrow upright only for row clustering.
        for i in original.indices where !reserved.contains(i) {
            let dot = original[i]
            guard max(dot.width,dot.height) <= 6 else { continue }
            for j in original.indices where !reserved.contains(j) {
                let stem = original[j]
                let gap = stem.minY - dot.maxY
                guard gap >= 0, gap < stem.height * 0.8, stem.width < 0.4 * stem.height,
                      max(dot.width,dot.height) < stem.height * 0.36,
                      abs(dot.midX-stem.midX) < stem.height * 0.35 else { continue }
                boxes[i] = stem
                reserved.insert(i)
                break
            }
        }
        for (i,base) in powerBases(original, excluding: reserved) { boxes[i] = original[base] }
        return boxes
    }

    // Theil–Sen slope on nearby baseline centers. A dot, fraction bar or
    // isolated superscript cannot tilt a row on its own. Bound both the sample
    // count and extrapolation, and retain the fixed anchor for sparse lines.
    private static func center(at x: CGFloat, samples: [CGRect], anchor: CGRect) -> CGFloat {
        let h = max(4,anchor.height)
        guard samples.count >= 3 else { return anchor.midY }
        let local = samples.filter { abs($0.midX-x) < 6*h }
            .sorted { abs($0.midX-x) < abs($1.midX-x) }.prefix(7)
        guard local.count >= 3 else { return anchor.midY }
        var slopes = [CGFloat]()
        for a in local {
            for b in local where b.midX-a.midX > h*0.5 {
                slopes.append((b.midY-a.midY)/(b.midX-a.midX))
            }
        }
        guard slopes.count >= 3 else { return anchor.midY }
        slopes.sort()
        let slope = slopes[slopes.count/2]
        guard abs(slope) <= 0.28 else { return anchor.midY }
        let ys = local.map { $0.midY+slope*(x-$0.midX) }.sorted()
        let estimate = ys[ys.count/2]
        let residual = ys.map { abs($0-estimate) }.sorted()
        return residual[residual.count/2] <= 0.13*h ? estimate : anchor.midY
    }

    static func rows(_ original: [CGRect]) -> [[Int]] {
        var boxes = baselineBoxes(original)
        let pairs = equalsPairs(original)
        if pairs.count > 1 {
            let stops = pairs.map { original[$0.0].union(original[$0.1]) }
            for i in boxes.indices {
                let mark = boxes[i]
                guard mark.height > 3.5 * mark.width, mark.height > 14 else { continue }
                let hits = stops.filter { bar in
                    let dx = bar.minX - mark.midX
                    return dx > 0 && dx < bar.width * 9 && mark.height > bar.width * 2.8 &&
                        bar.midY >= mark.minY - bar.width && bar.midY <= mark.maxY + bar.width
                }
                guard let top = hits.min(by: { $0.midY < $1.midY }),
                      let last = hits.max(by: { $0.midY < $1.midY }),
                      last.midY - top.midY > mark.height * 0.58 else { continue }
                boxes[i] = CGRect(x: mark.minX, y: top.midY - top.width * 0.6,
                                  width: mark.width, height: top.width)
            }
        }
        var rows: [[Int]] = []
        // Use local neighbours. A remote column can never shift the anchor.
        let sorted = boxes.indices.sorted { boxes[$0].height > boxes[$1].height }
        var owner = Array(repeating: -1, count: boxes.count)
        var anchors: [CGRect] = []
        var samples = [[CGRect]]()
        for i in sorted {
            if Task.isCancelled { return [] }
            let box = boxes[i]
            var winner: Int?
            var best = CGFloat.infinity
            for k in anchors.indices {
                let anchor = anchors[k]
                let h = max(4, anchor.height)
                let dx = max(0, max(box.minX - anchor.maxX, anchor.minX - box.maxX))
                guard dx <= max(10, min(h, max(box.height, box.width) * 2) * 2.05) else { continue }
                let predicted = center(at:box.midX,samples:samples[k],anchor:anchor)
                let dy = abs(box.midY-predicted)/h
                guard dy < 0.66 else { continue }
                let cost = dy + dx / h * 0.12
                if cost < best { winner = k; best = cost }
            }
            if let k = winner {
                // Keep the original anchor as a fallback for sparse regions.
                let anchor = anchors[k]
                let union = anchor.union(box)
                anchors[k] = CGRect(x: union.minX, y: anchor.minY, width: union.width, height: anchor.height)
                owner[i] = k
                if box.height >= 0.68*anchor.height, box.width < 1.55*box.height,
                   !samples[k].contains(box) { samples[k].append(box) }
            } else {
                owner[i] = anchors.count
                anchors.append(box)
                samples.append(box.width < 1.55*box.height ? [box] : [])
            }
        }
        // A later operator can join two pieces that began far apart.
        var groups: [[Int]] = []
        let horizontal = anchors.indices.sorted { anchors[$0].minX < anchors[$1].minX }
        for k in horizontal {
            let a = anchors[k]
            if let j = groups.indices.first(where: { index in
                groups[index].contains { other in
                    let b = anchors[other]
                    let dx = max(0, a.minX - b.maxX)
                    return abs(b.midY - a.midY) < max(a.height, b.height) * 0.59 &&
                        dx < min(max(a.height, b.height), 2 * min(a.height, b.height)) * 1.75
                }
            }) { groups[j].append(k) }
            else { groups.append([k]) }
        }
        var buckets = Array(repeating: [Int](), count: anchors.count)
        for i in boxes.indices { buckets[owner[i]].append(i) }
        for group in groups {
            let all = group.flatMap { buckets[$0] }
            for cluster in columns(all, boxes: boxes) {
                if cluster.count == 1, let i = cluster.first, max(original[i].width,original[i].height) <= 3 { continue }
                rows.append(cluster)
            }
        }
        return rows.sorted { a,b in
            let first = boxes[a[0]], second = boxes[b[0]]
            return first.midY == second.midY ? first.minX < second.minX : first.midY < second.midY
        }
    }
}

enum DegreeTrig {
    static func review(_ source: String) -> MathReport? {
        var input = source.lowercased().filter { !$0.isWhitespace }
        if input.hasSuffix("=") { input.removeLast() }
        guard let op = ["sin","cos","tan"].first(where: { input.hasPrefix($0) }) else { return nil }
        var angle = String(input.dropFirst(3))
        let enclosed = angle.hasPrefix("(") && angle.hasSuffix(")")
        if enclosed {
            angle.removeFirst()
            angle.removeLast()
        }
        if angle.hasSuffix("°") { angle.removeLast() }
        do {
            guard !angle.contains("x"), !angle.isEmpty, angle.count <= 80,
                  enclosed || Double(angle)?.isFinite == true else {
                throw MathIssue.invalid("Enter a numerical angle in degrees.")
            }
            let degrees = try LinearMath.calculate(angle)
            guard degrees.isFinite else { throw MathIssue.tooLarge }
            let radians = degrees.truncatingRemainder(dividingBy: 360) * Double.pi / 180
            if op == "tan" && abs(cos(radians)) < 1e-14 {
                throw MathIssue.invalid("Tangent is undefined at this angle.")
            }
            let value: Double
            switch op {
            case "sin": value = sin(radians)
            case "cos": value = cos(radians)
            default: value = tan(radians)
            }
            let output = LinearMath.format(abs(value) < 1e-14 ? 0 : value)
            return MathReport(problem: op + "(" + LinearMath.format(degrees) + "°)", answer: "= " + output, detail: "Angle in degrees")
        } catch {
            return MathReport(problem: source, answer: nil, detail: error.localizedDescription, issueLine: 1, expression: source)
        }
    }
}

// An assignment applies only to a distinct request directly below it.
// Restrict values to signed decimal literals. Parentheses preserve the
// sign under exponentiation and allow an implicit coefficient like 3x.
enum InkBinding {
    static func request(_ text: String) -> Bool {
        let t = InkCandidates.clean(text)
        guard t != "x=", t.hasSuffix("="), t.contains("x"), !t.dropLast().contains("=") else { return false }
        return t.allSatisfy { "x0123456789+-*/÷×()^=.".contains($0) }
    }

    static func value(_ text: String) -> String? {
        let t = InkCandidates.clean(text)
        guard t.hasPrefix("x="), t.count <= 40 else { return nil }
        let v = String(t.dropFirst(2))
        guard v.allSatisfy({ "0123456789.-+".contains($0) }), let n = Double(v),
              n.isFinite, abs(n) <= 1e12 else { return nil }
        return v
    }

    static func evaluate(_ source: String, _ line: String) -> MathReport? {
        guard let v = value(source), request(line), line.count <= 250 else { return nil }
        let formula = String(InkCandidates.clean(line).dropLast())
        let numbers = formula.replacingOccurrences(of: "x", with: "(\(v))")
        guard let result = try? LinearMath.calculate(numbers) else { return nil }
        return MathReport(problem: "\(formula)  (x = \(v))", answer: "= " + LinearMath.format(result),
                          detail: "Using x = \(v) from the line above.")
    }
}

// Also used by Check and Lab so an operator can be chosen independently
// of the handwritten line. The editable input is never overwritten.
enum CalculusAction: String, CaseIterable, Identifiable {
    case automatic = "Auto"
    case differentiate = "Differentiate"
    case integrate = "Integrate"
    var id: String { rawValue }

    func expression(_ source: String) -> String {
        guard self != .automatic else { return source }
        var formula = InkCandidates.clean(source)
        if formula.hasSuffix("=") { formula.removeLast() }
        if let body = Calculus.functionBody(formula) { formula = body }
        if self == .integrate { return "∫(" + formula + ")dx" }
        return "d/dx(" + formula + ")"
    }

    static func available(_ source: String) -> Bool {
        if source.contains(where: { $0.isNewline }) { return false }
        var t = InkCandidates.clean(source)
        if t.hasSuffix("=") { t.removeLast() }
        if let body = Calculus.functionBody(t) { t = body }
        return !t.isEmpty && t.allSatisfy { "0123456789x+-*/×÷^().".contains($0) }
    }
}

enum PageAlgebra {
    static func variable(_ request: String) -> String? {
        let t = InkCandidates.clean(request)
        return t == "x=" ? "x" : (t == "y=" ? "y" : nil)
    }

    static func solved(_ source: String, for name: String) -> MathReport? {
        let t = InkCandidates.clean(source)
        guard name == "x" || name == "y", t.count <= 250, t.contains(name),
              !t.hasSuffix("="), !t.hasPrefix(name + "="),
              t.allSatisfy({ ("0123456789+-*/×÷^().=" + name).contains($0) }) else { return nil }
        let canonical = t.replacingOccurrences(of: name, with: "x")
        guard let solution = try? LinearMath.solve(canonical) else { return nil }
        let answer: String
        switch solution {
        case .unique(let n): answer = name + " = " + LinearMath.format(n)
        case .none: answer = "No solution"
        case .all: answer = "All real values of " + name
        }
        return MathReport(problem: source, answer: answer, detail: "Solved for " + name + ".")
    }

    static func substitution(_ source: String, _ expression: String) -> MathReport? {
        let assignment = InkCandidates.clean(source)
        let formula = InkCandidates.clean(expression)
        guard assignment.hasPrefix("y="), !assignment.contains("x"), !formula.contains("x"),
              formula.contains("y"), formula != "y=", formula.hasSuffix("="),
              formula.allSatisfy({ "0123456789y+-*/÷×()^=.".contains($0) }) else { return nil }
        let mapped = assignment.replacingOccurrences(of: "y", with: "x")
        let target = formula.replacingOccurrences(of: "y", with: "x")
        guard let applied = InkBinding.evaluate(mapped, target) else { return nil }
        return MathReport(problem: String(formula.dropLast()) + "  (" + assignment + ")",
                          answer: applied.answer, detail: "Using " + assignment + " from above.")
    }

    static func review(_ lines: [String]) -> MathReport? {
        if lines.count == 2, let result = substitution(lines[0], lines[1]) { return result }
        if lines.count == 2, let name = variable(lines[1]) { return solved(lines[0], for: name) }
        guard lines.count == 1 else { return nil }
        var t = InkCandidates.clean(lines[0])
        guard t.contains("y"), !t.contains("x"), !t.hasPrefix("y=") else { return nil }
        if t.hasSuffix("=") { t.removeLast() }
        if t.contains("=") { return solved(t, for: "y") }
        return nil
    }
}


// P9: explicit, ordered worksheet evaluation. Never used for automatic ink approval.
enum Worksheet9 {
    static func review(_ input: String) -> MathReport {
        let lines = input.split(whereSeparator: \.isNewline).map { InkCandidates.clean(String($0)) }.filter { !$0.isEmpty }
        var values: [Character: Double] = [:]
        var output: [String] = []
        func fail(_ i: Int, _ message: String) -> MathReport {
            MathReport(problem: input, answer: nil, detail: message, issueLine: i + 1, expression: lines[i])
        }
        guard !lines.isEmpty, lines.count <= 50 else { return MathReport(problem: input, answer: nil, detail: "Enter 1–50 worksheet lines.") }
        for (i, line) in lines.enumerated() {
            guard line.count <= 250 else { return fail(i, "Line too long.") }
            let parts = line.split(separator: "=", omittingEmptySubsequences: false)
            guard parts.count == 2 else { return fail(i, "Use a variable assignment or an expression ending in =.") }
            let lhs = String(parts[0]), rhs = String(parts[1])
            let name: Character? = rhs.isEmpty ? nil : (lhs.count == 1 && lhs.first!.isASCII && lhs.first!.isLetter ? lhs.first : nil)
            guard rhs.isEmpty || name != nil else { return fail(i, "Use assignments such as x=5. Use Check for equation solving.") }
            let formula = rhs.isEmpty ? lhs : rhs
            var expanded = ""
            var previous: Character? = nil
            for ch in formula {
                if ch.isLetter {
                    guard let value = values[ch] else { return fail(i, "Define \(ch) on an earlier line.") }
                    if let previous, previous.isNumber || previous == "." || previous == ")" || previous.isLetter { expanded += "*" }
                    let literal = String(value)
                    guard !literal.lowercased().contains("e") else { return fail(i, "Value outside worksheet substitution range.") }
                    expanded += "(" + literal + ")"
                } else {
                    if let previous, previous.isLetter && (ch.isNumber || ch == "." || ch == "(") { expanded += "*" }
                    expanded.append(ch)
                }
                previous = ch
            }
            guard !expanded.isEmpty, expanded.count <= 2000 else { return fail(i, "Missing or oversized expression.") }
            do {
                let value = try LinearMath.calculate(expanded)
                if let name { values[name] = value }
                output.append((name.map(String.init) ?? lhs) + " = " + LinearMath.format(value))
            } catch { return fail(i, error.localizedDescription) }
        }
        return MathReport(problem: input, answer: output.last, detail: output.joined(separator: "\n"))
    }
}

// Only offer character substitutions supported by aligned, equal-length candidates.
enum Correction9 {
    struct Option: Identifiable { let id: Int; let symbols: [Character] }
    static func options(_ text: String, alternatives: [String]) -> [Option] {
        let base = Array(text)
        guard !base.isEmpty, base.count <= 80, !text.contains("\n") else { return [] }
        let aligned = alternatives.map(Array.init).filter { $0.count == base.count }
        return base.indices.compactMap { i in
            var choices = [base[i]]
            for candidate in aligned where !choices.contains(candidate[i]) { choices.append(candidate[i]) }
            return choices.count > 1 ? Option(id: i, symbols: choices) : nil
        }
    }
    static func replace(_ text: String, at index: Int, with value: Character) -> String {
        var chars = Array(text)
        guard chars.indices.contains(index) else { return text }
        chars[index] = value
        return String(chars)
    }
}

// P15 tools are opt-in in Math Lab; the automatic P14 pipeline is unchanged.
enum ProMath15 {
    static func polynomial(_ input: String) throws -> [Double] {
        guard input.count <= 250 else { throw MathIssue.tooLarge }
        var parser = try AlgebraParser<Polynomial>(input)
        return try parser.parse().terms
    }
    static func value(_ coefficients: [Double], at x: Double) -> Double {
        coefficients.reversed().reduce(0) { $0 * x + $1 }
    }
    static func derivative(_ c: [Double]) -> [Double] {
        c.count < 2 ? [0] : c.enumerated().dropFirst().map { Double($0.offset) * $0.element }
    }
    static func integral(_ c: [Double], from a: Double, to b: Double) -> Double {
        let p = [0.0] + c.enumerated().map { $0.element / Double($0.offset + 1) }
        return value(p, at: b) - value(p, at: a)
    }
    static func checkIdentities(_ input: String) -> MathReport {
        let lines = input.split(whereSeparator: \.isNewline).map(String.init)
        guard !lines.isEmpty else { return MathReport(problem: input, answer: nil, detail: "Enter polynomial identities, one per line.") }
        for (i,line) in lines.enumerated() {
            do {
                let sides = line.components(separatedBy: "=")
                guard sides.count == 2 else { throw MathIssue.invalid("Use one equals sign per identity.") }
                let a = try polynomial(sides[0]), b = try polynomial(sides[1])
                guard a == b else { return MathReport(problem: input, answer: nil, detail: "Polynomial coefficients differ. This is not an identity (it may be an equation with particular solutions).", issueLine: i+1, expression: line) }
            } catch { return MathReport(problem: input, answer: nil, detail: error.localizedDescription, issueLine: i+1, expression: line) }
        }
        return MathReport(problem: input, answer: nil, detail: "All polynomial identities match coefficient by coefficient using floating-point arithmetic.")
    }
    static func convert(_ amount: Double, from: String, to: String) throws -> Double {
        try Units15.convert(amount,from,to)
    }
    static func physics(_ formula: String, _ a: Double, _ b: Double) throws -> Double {
        let result: Double
        switch formula {
        case "F=ma": result = a*b
        case "E=mv²/2": result = 0.5*a*b*b
        case "v=d/t": guard b > 0 else { throw MathIssue.divisionByZero }; result = a/b
        default: throw MathIssue.invalid("Unknown formula.")
        }
        guard result.isFinite else { throw MathIssue.tooLarge }; return result
    }
}

// Local nearest-template adaptation, used only to suggest a reviewed row.
// Fixed-length per-stroke samples retain pen direction and relative layout.
struct PersonalInk15: Codable {
    struct Example: Codable {
        let label: String
        let vector: [Double]
        var raw: [[[Double]]]?
        var embedding: [Float]?
        var calibration: Bool?
    }
    static func embedding(_ strokes: [[[Double]]]) -> [Float]? {
        guard strokes.count <= 6, let features = Glyph7.features(strokes.map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }),
              let h = Glyph7.shared?.embedding(features) else { return nil }
        let norm = sqrt(h.reduce(Float.zero){ $0+$1*$1 })
        return norm > 0 ? h.map { $0/norm } : nil
    }
    var examples: [Example] = []
    static func vector(_ strokes: [[[Double]]]) -> [Double]? {
        guard !strokes.isEmpty, strokes.count <= 64, strokes.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.count == 2 && $0.allSatisfy(\.isFinite) } }) else { return nil }
        let all = strokes.flatMap { $0 }; let xs = all.map { $0[0] }, ys = all.map { $0[1] }
        let x = xs.min()!, y = ys.min()!, scale = max(xs.max()! - x, ys.max()! - y, 0.001)
        return strokes.flatMap { stroke in (0..<16).flatMap { i -> [Double] in
            let p = stroke[Int((Double(stroke.count-1)*Double(i)/15).rounded())]
            return [(p[0]-x)/scale,(p[1]-y)/scale]
        } }
    }
    @discardableResult mutating func learn(_ label: String, strokes: [[[Double]]], calibration: Bool = false) -> Bool {
        guard !label.isEmpty, label.count <= 250, !label.contains("?"), !label.contains("\n"), strokes.reduce(0, { $0+$1.count }) <= 4096,
              let v = Self.vector(strokes) else { return false }
        examples.removeAll { $0.vector == v }; examples.append(Example(label: label, vector: v, raw: strokes, embedding: Self.embedding(strokes), calibration: calibration))
        if examples.count > 200 { examples.removeFirst(examples.count-200) }
        return true
    }
    func suggest(_ strokes: [[[Double]]]) -> String? {
        guard let v = Self.vector(strokes) else { return nil }
        let ranked = examples.filter { $0.vector.count == v.count }.map { e in
            (e.label, sqrt(zip(e.vector,v).reduce(0.0) { $0 + pow($1.0-$1.1,2) } / Double(v.count)))
        }.sorted { $0.1 < $1.1 }
        if let h = Self.embedding(strokes) {
            let matches = examples.compactMap { e -> (String,Float)? in
                guard let v = e.embedding, v.count == h.count, e.label.count == 1 else { return nil }
                return (e.label,zip(h,v).reduce(Float.zero){ $0+$1.0*$1.1 })
            }.sorted { $0.1 > $1.1 }
            if let first = matches.first, first.1 > 0.91,
               first.1 - (matches.first { $0.0 != first.0 }?.1 ?? 0) > 0.045,
               (ranked.first?.1 ?? 1) >= 0.035 { return first.0 }
        }
        guard let best = ranked.first, best.1 < 0.035 else { return nil }
        if let other = ranked.first(where: { $0.0 != best.0 }), other.1 - best.1 < 0.02 { return nil }
        return best.0
    }
}

// Explicit elementary functions, with analytic derivatives and antiderivatives.
// Angles are radians. Unsupported expressions are not silently approximated.
enum Elementary15 {
    static let functions = ["sin(x)", "cos(x)", "exp(x)", "1/x", "ln(x)"]
    static func evaluate(_ name: String, at x: Double) throws -> (value: Double, derivative: Double, primitive: Double) {
        let result: (Double, Double, Double)
        switch name {
        case "sin(x)": result = (sin(x), cos(x), -cos(x))
        case "cos(x)": result = (cos(x), -sin(x), sin(x))
        case "exp(x)": result = (exp(x), exp(x), exp(x))
        case "1/x": guard x != 0 else { throw MathIssue.divisionByZero }; result = (1/x, -1/(x*x), log(abs(x)))
        case "ln(x)": guard x > 0 else { throw MathIssue.invalid("Logarithm requires x > 0.") }; result = (log(x), 1/x, x*log(x)-x)
        default: throw MathIssue.invalid("Unsupported function.")
        }
        guard result.0.isFinite, result.1.isFinite, result.2.isFinite else { throw MathIssue.tooLarge }
        return result
    }
    static func integral(_ name: String, from a: Double, to b: Double) throws -> Double {
        if name == "1/x", min(a,b) <= 0 && max(a,b) >= 0 { throw MathIssue.invalid("Interval crosses a singularity.") }
        let result = try evaluate(name, at: b).primitive - evaluate(name, at: a).primitive
        guard result.isFinite else { throw MathIssue.tooLarge }; return result
    }
}
