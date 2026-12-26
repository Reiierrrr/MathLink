import Foundation

/// Validation prototype. Inputs use P19 canonical strings and stroke coordinates
/// centered and scaled so the longest side of the expression spans two units.
enum Rank20 {
    struct Candidate {
        let text: String?
        let logProbability: Double
    }

    static func hasEquals(_ strokes: [[CGPoint]]) -> Bool {
        var bars: [(x: CGFloat, y: CGFloat, width: CGFloat)] = []
        for stroke in strokes {
            guard let first = stroke.first else { continue }
            var box = CGRect(origin: first, size: .zero)
            for p in stroke {
                box = box.union(CGRect(origin: p, size: .zero))
            }
            if box.width > 0.045 && box.height < 0.19 * box.width {
                bars.append((box.minX, box.midY, box.width))
            }
        }
        return bars.contains { a in
            bars.contains { b in
                let gap = abs(a.y - b.y) / a.width
                let ratio = b.width / a.width
                return abs(a.x - b.x) < 0.22 * a.width &&
                    gap > 0.13 && gap < 0.68 && ratio > 0.73 && ratio < 1.35
            }
        }
    }

    static func penalty(_ text: String, equals: Bool) -> Double {
        var stack: [Character] = []
        var cost = 0.0
        for c in text {
            if c == "(" || c == "[" { stack.append(c) }
            if c == ")" || c == "]" {
                if stack.popLast() != (c == ")" ? "(" : "[") { cost += 0.8 }
            }
        }
        cost += 0.8 * Double(stack.count)
        if text.range(of: #"[=+×÷·^_/-]$|[=+×÷·]{2}"#, options: .regularExpression) != nil {
            cost += 0.6
        }
        if equals && !text.contains(where: { "=≤≥≠".contains($0) }) { cost += 0.85 }
        return cost
    }

    static func choose(_ beams: [Candidate], strokes: [[CGPoint]], visual: [String] = []) -> String? {
        let equals = hasEquals(strokes)
        var best = -Double.infinity
        var winner: String?
        for beam in beams where beam.logProbability.isFinite {
            let text = beam.text ?? ""
            let support = text.isEmpty ? 0 : min(2, visual.filter { $0 == text }.count)
            let cost = text.isEmpty ? 3 : penalty(text, equals: equals)
            let score = beam.logProbability - cost + 0.9 * Double(support)
            if score > best {
                best = score
                winner = beam.text
            }
        }
        return winner
    }
}