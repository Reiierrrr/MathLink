import SwiftUI

private enum LabMode: String, CaseIterable, Identifiable {
    case check = "Steps", solve = "Solve", calculate = "Calc", graph = "Graph", pro = "Pro"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .check: return "checklist"
        case .solve: return "x.squareroot"
        case .calculate: return "plus.forwardslash.minus"
        case .graph: return "chart.xyaxis.line"
        case .pro: return "function"
        }
    }
}

struct CalculusControls: View {
    @Binding var selection: CalculusAction

    var body: some View {
        HStack(spacing: 6) {
            ForEach(CalculusAction.allCases) { choice in
                choiceButton(choice)
            }
        }
    }

    private func choiceButton(_ choice: CalculusAction) -> some View {
        let active = selection == choice
        let symbol = choice == .differentiate ? "d/dx" : "∫ dx"
        return Button {
            selection = choice
        } label: {
            VStack(spacing: 3) {
                if choice == .automatic {
                    Image(systemName: "wand.and.stars").font(.subheadline)
                } else {
                    Text(symbol).font(.system(.subheadline, design: .serif).italic())
                }
                Text(choice.rawValue).lineLimit(1).minimumScaleFactor(0.72)
                    .font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(active ? Color.white : Color.primary)
            .background(active ? Ink.accent : Color(uiColor: .systemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.rawValue)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct MathReportPanel: View {
    let report: MathReport
    var saveAsNote: Bool = false
    let onInsert: (MathNote) -> Void
    private var tint: Color { report.issueLine == nil ? Ink.accent : .orange }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let line = report.issueLine {
                Label("Check line \(line)", systemImage: "exclamationmark.circle.fill")
                    .font(.headline).foregroundStyle(tint)
                if let expression = report.expression {
                    Text(expression).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                }
            }
            if !report.detail.isEmpty {
                Text(report.detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            if let value = report.answer {
                if let line = report.issueLine, let expression = report.expression {
                    Button {
                        let title = "Line \(line) · " + expression
                        onInsert(MathNote(problem: title, value: value, explanation: report.detail))
                    } label: { Label("Insert correction", systemImage: "text.badge.plus") }
                    .buttonStyle(.bordered)
                    Divider()
                }
                Text(value).font(.title2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Ink.accent).textSelection(.enabled)
                Button {
                    onInsert(MathNote(problem: report.problem, value: value))
                } label: { Label(saveAsNote ? "Add to maths notes" : "Insert answer", systemImage: "plus.circle.fill") }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(15)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 18))
    }
}

struct MathLabView: View {
    let seed: String
    let onClose: () -> Void
    let onInsert: (MathNote) -> Void
    var transcript16: String? = nil
    @State private var mode: LabMode = .calculate
    @State private var original = ""
    @State private var steps = ""
    @State private var calculation = ""
    @State private var calculus: CalculusAction = .automatic
    @State private var report: MathReport?
    @State private var started = false
    @FocusState private var editing: Bool

    var body: some View {
        VStack(spacing: 14) {
            header
            tools
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if mode == .graph {
                        GraphStudio16(plot:Plot16(seed:seed.contains("\n") && !seed.contains("y=") && !seed.contains("f(x)=") ? String(seed.split(separator:"\n").first ?? "") : seed),transcript:transcript16) { plot in
                            if let note = plot.note() { onInsert(note) }
                        }
                        Divider()
                        DisclosureGroup("Statistics & data plots") { DataLab16(seed:seed,onInsert:onInsert) }
                        DisclosureGroup("3D surfaces") { Surface16() }
                        DisclosureGroup("Polynomial tools") { PolynomialGraph15(seed:seed) }
                        DisclosureGroup("Quadratic explorer") { QuadraticLab(onInsert:onInsert) }
                    } else if mode == .pro {
                        Advanced17(seed:seed,onInsert:onInsert)
                        Divider()
                        Study15(seed:seed,onInsert:onInsert)
                        DisclosureGroup("More calculus, checks and conversions") { ProTools15() }
                    } else {
                        linearTools
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.bottom, 20)
            }.scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, 16).padding(.top, 18)
        .background(Color(uiColor: .systemGroupedBackground))
        .onAppear {
            guard !started else { return }
            started = true
            loadSeed()
        }
        .onChange(of: seed) { _, _ in loadSeed() }
        .onChange(of: mode) { _, _ in report = nil; editing = false }
        .onChange(of: original) { _, _ in report = nil }
        .onChange(of: steps) { _, _ in report = nil }
        .onChange(of: calculation) { _, _ in report = nil }
        .onChange(of: calculus) { _, _ in report = nil }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "function").foregroundStyle(Ink.accent).font(.title2)
            Text("Math lab").font(.title2.bold())
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark").font(.body.weight(.medium)).frame(width: 44, height: 44)
            }.buttonStyle(.plain).inkGlass(radius: 22, interactive: true)
             .accessibilityLabel("Close lab")
        }
    }

    private var tools: some View {
        GlassGroup {
            HStack(spacing: 6) {
                ForEach(LabMode.allCases) { tool in toolButton(tool) }
            }
        }
    }

    private func toolButton(_ tool: LabMode) -> some View {
        let active = mode == tool
        return Button { mode = tool } label: {
            VStack(spacing: 5) {
                Image(systemName: tool.icon).font(.body.weight(.medium))
                Text(tool.rawValue).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(active ? Color.white : Color.primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .inkGlass(radius: 20, interactive: true, selected: active)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func loadSeed() {
        let lines = seed.components(separatedBy: "\n").filter { !$0.isEmpty }
        guard let first = lines.first else { return }
        report = nil
        calculus = .automatic
        if first.hasPrefix("y=") || first.hasPrefix("f(x)=") || first.hasPrefix("r=") {
            calculation = first; mode = .graph
        } else if lines.count > 1 {
            original = first
            steps = lines.dropFirst().joined(separator: "\n")
            mode = .check
        } else if first.contains("x") && first.contains("=") && !first.hasPrefix("d")
                    && !first.contains("∫") && !CalculusAction.available(first) && !Calculus.needsDefinition(first) {
            original = first
            steps = ""
            mode = .solve
        } else {
            calculation = first
            mode = .calculate
        }
    }

    @ViewBuilder private var linearTools: some View {
        VStack(alignment: .leading, spacing: 12) {
            inputFields
            runButton
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
        if let report { MathReportPanel(report: report, saveAsNote: true, onInsert: onInsert) }
        examples
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Try an example").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            if mode == .calculate {
                example("Power", "2⁸")
                example("Trig · degrees", "sin(30)")
                example("Derivative", "d/dx(3x³ + 2x)")
                example("Integral", "∫(6x² + 4)dx")
                example("With bounds", "∫[0,2](3x²+x+5)dx")
            } else {
                example(mode == .solve ? "Linear" : "Find the error", "2x + 6 = 18")
            }
        }
    }

    private func example(_ name: String, _ value: String) -> some View {
        Button {
            if mode == .calculate { calculus = .automatic; calculation = value }
            else {
                original = value
                if mode == .check { steps = "2x = 18 - 6\n2x = 14\nx = 6" }
            }
            report = nil
        } label: {
            HStack {
                Text(name).font(.subheadline)
                Spacer()
                Text(value).font(.system(.subheadline, design: .rounded).weight(.medium)).foregroundStyle(Ink.accent)
            }
            .padding(.horizontal, 12).frame(minHeight: 44)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain)
    }

    private var runButton: some View {
        Button(action: run) {
            Label(actionName, systemImage: mode.icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 46).foregroundStyle(.white)
        }.buttonStyle(.plain).inkGlass(radius: 23, interactive: true, selected: true)
         .disabled((mode == .calculate ? calculation : original).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var actionName: String {
        switch mode {
        case .check: return "Check working"
        case .solve: return "Solve equation"
        case .calculate: return calculus == .automatic ? "Calculate" : calculus.rawValue
        case .graph: return "Graph"
        case .pro: return "Pro"
        }
    }

    @ViewBuilder private var inputFields: some View {
        if mode == .calculate {
            CalculusControls(selection: $calculus)
            if calculus == .automatic {
                field("Expression", "12 / 3 + 2²", $calculation)
            } else {
                field("Polynomial in x", "3x² + 2x + 5", $calculation)
                Text("Enter just the function. The selected operation supplies the calculus symbols.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else {
            field(mode == .check ? "First line" : "Equation in x", "2x + 6 = 18", $original)
            if mode == .check {
                field("Working", "One step per line", $steps, lines: 4)
            }
        }
    }

    private func field(_ title: String, _ placeholder: String, _ value: Binding<String>, lines: Int = 1) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold))
            TextField(placeholder, text: value, axis: .vertical)
                .lineLimit(lines...10).focused($editing)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .font(.system(.body, design: .rounded).monospacedDigit())
                .padding(12)
                .background(Color(uiColor: .systemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func run() {
        editing = false
        switch mode {
        case .graph, .pro: return
        case .calculate: report = InkMathReview.review(calculus.expression(calculation))
        case .solve: report = InkMathReview.review(original)
        case .check: report = InkMathReview.review(original + "\n" + steps)
        }
    }
}

private struct QuadraticLab: View {
    let onInsert: (MathNote) -> Void
    @State private var a = "1"
    @State private var b = "-4"
    @State private var c = "3"
    @State private var marker = 0.0
    @State private var showTangent = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("y = ax² + bx + c").font(.system(.title3, design: .serif))
            HStack(spacing: 10) {
                coefficient("a", $a)
                coefficient("b", $b)
                coefficient("c", $c)
            }
            if let curve = Quadratic(a, b, c) {
                curveDetails(curve)
            } else {
                Text("Use coefficients from −1000 to 1000 with up to three decimal places. The value of a must be nonzero.")
                    .foregroundStyle(.secondary)
            }
            Divider()
            Menu("Try an example") {
                Button("Two roots") { example("1", "-4", "3") }
                Button("Repeated root") { example("-1", "4", "-4") }
                Button("No real roots") { example("1", "0", "2") }
            }
        }
        .font(.footnote.monospacedDigit())
    }

    @ViewBuilder private func curveDetails(_ curve: Quadratic) -> some View {
        let x = curve.vertexX + marker * curve.span
        QuadraticPlot(curve: curve, x: x, showTangent: showTangent)
            .frame(height: 204)
            .background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel("Parabola with vertex at \(number(curve.vertexX)), \(number(curve.vertexY))")
        VStack(alignment: .leading, spacing: 6) {
            Text("Discriminant   b² − 4ac = \(number(curve.discriminant))")
            Text("Vertex   (\(number(curve.vertexX)), \(number(curve.vertexY)))")
            Text(rootText(curve)).foregroundStyle(Ink.accent).bold()
        }.font(.subheadline.monospacedDigit()).textSelection(.enabled)
        Divider()
        Button {
            let problem = "y = (\(number(curve.a)))x² + (\(number(curve.b)))x + (\(number(curve.c)))"
            let vertex = "Vertex (\(number(curve.vertexX)), \(number(curve.vertexY)))"
            onInsert(MathNote(problem: problem, value: rootText(curve) + "\n" + vertex))
        } label: { Label("Insert roots and vertex", systemImage: "plus.circle") }
        .buttonStyle(.borderedProminent)
        tangentControls(curve, x)
    }

    @ViewBuilder private func tangentControls(_ curve: Quadratic, _ x: Double) -> some View {
        Toggle("Tangent", isOn: $showTangent).font(.subheadline.bold())
        if showTangent {
            Text("x = \(number(x))    y = \(number(curve.value(at: x)))")
            Slider(value: $marker, in: -1...1, step: 0.01)
                .accessibilityLabel("Tangent position")
                .accessibilityValue("x equals \(number(x))")
            Text("dy/dx = 2ax + b = \(number(curve.slope(at: x)))")
                .foregroundStyle(.orange)
            Button("Jump to vertex") { marker = 0 }
        }
    }

    private func number(_ value: Double) -> String {
        String(format: "%.7g", locale: Locale(identifier: "en_US_POSIX"), abs(value) < 1e-12 ? 0.0 : value)
    }

    private func rootText(_ curve: Quadratic) -> String {
        let roots = curve.roots
        if roots.isEmpty { return "No real roots" }
        if roots.count == 1 { return "Repeated root   x = \(number(roots[0]))" }
        return "Roots   x ≈ \(number(roots[0])), \(number(roots[1]))"
    }

    private func example(_ first: String, _ second: String, _ third: String) {
        a = first
        b = second
        c = third
        marker = 0
    }

    private func coefficient(_ name: String, _ value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).foregroundStyle(.secondary)
            TextField(name, text: value)
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Coefficient " + name)
        }
    }
}

private struct QuadraticPlot: View {
    let curve: Quadratic
    let x: Double
    let showTangent: Bool

    var body: some View {
        Canvas { context, size in
            drawPlot(&context, size)
        }
    }

    private func drawPlot(_ context: inout GraphicsContext, _ size: CGSize) {
        let half = curve.span
        let left = curve.vertexX - half
        let right = curve.vertexX + half
        let edge = curve.vertexY + curve.a * half * half
        let pad = abs(edge - curve.vertexY) * 0.12
        let low = min(0, min(edge, curve.vertexY)) - pad
        let high = max(0, max(edge, curve.vertexY)) + pad
        func point(_ u: Double, _ v: Double) -> CGPoint {
            CGPoint(x: CGFloat((u - left) / (right - left)) * size.width,
                    y: CGFloat((high - v) / (high - low)) * size.height)
        }
        func segment(_ from: CGPoint, _ to: CGPoint, _ color: Color, _ width: CGFloat) {
            var line = Path()
            line.move(to: from)
            line.addLine(to: to)
            context.stroke(line, with: .color(color), lineWidth: width)
        }
        func dot(_ center: CGPoint, _ color: Color) {
            let rect = CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)
            context.fill(Path(ellipseIn: rect), with: .color(color))
        }
        for i in 1..<8 {
            let dx = size.width * CGFloat(i) / 8
            let dy = size.height * CGFloat(i) / 8
            segment(CGPoint(x: dx, y: 0), CGPoint(x: dx, y: size.height), .secondary.opacity(0.15), 0.7)
            segment(CGPoint(x: 0, y: dy), CGPoint(x: size.width, y: dy), .secondary.opacity(0.15), 0.7)
        }
        if left <= 0 && right >= 0 {
            segment(point(0, low), point(0, high), .secondary, 1)
        }
        segment(point(left, 0), point(right, 0), .secondary, 1)
        var path = Path()
        path.move(to: point(left, edge))
        path.addQuadCurve(to: point(right, edge), control: point(curve.vertexX, 2 * curve.vertexY - edge))
        context.stroke(path, with: .color(Ink.accent), lineWidth: 2.5)
        if showTangent {
            let y = curve.value(at: x)
            let slope = curve.slope(at: x)
            let startY: Double = y + slope * (left - x)
            let endY: Double = y + slope * (right - x)
            segment(point(left, startY), point(right, endY), .orange, 1.8)
            dot(point(x, y), .orange)
        }
        for root in curve.roots { dot(point(root, 0), Ink.accent) }
        let style = Font.system(size: 10, design: .monospaced)
        let labels: [(Double, CGFloat, UnitPoint)] = [(left, CGFloat(6), UnitPoint.bottomLeading),
                      (right, size.width - 6, UnitPoint.bottomTrailing)]
        for (u, dx, anchor) in labels {
            let label: Text = Text(String(format: "%.5g", u)).font(style)
            context.draw(label, at: CGPoint(x: dx, y: size.height - 4), anchor: anchor)
        }
    }
}

private struct PolynomialGraph15: View {
    let seed: String
    @State private var expression = "x^3-2x"
    @State private var range = 5.0
    @State private var marker = 0.0
    @State private var showDerivative = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Function graph").font(.headline)
            TextField("Polynomial in x", text: $expression).textFieldStyle(.roundedBorder)
            if let c = try? ProMath15.polynomial(expression) {
                Canvas { context, size in
                    let w = size.width, h = size.height
                    var axes = Path(); axes.move(to: CGPoint(x: 0,y: h/2)); axes.addLine(to: CGPoint(x:w,y:h/2)); axes.move(to: CGPoint(x:w/2,y:0)); axes.addLine(to: CGPoint(x:w/2,y:h))
                    context.stroke(axes, with: .color(.secondary))
                    let curves = showDerivative ? [c, ProMath15.derivative(c)] : [c]
                    for (i, coefficients) in curves.enumerated() {
                        var path = Path(); var started = false
                        for j in 0...400 {
                            let x = (Double(j)/200-1)*range
                            let y = ProMath15.value(coefficients, at:x)
                            guard y.isFinite, abs(y) <= range*4 else { started = false; continue }
                            let p = CGPoint(x: w*CGFloat(j)/400, y:h/2-CGFloat(y/range)*h/2)
                            if started { path.addLine(to:p) } else { path.move(to:p); started = true }
                        }
                        context.stroke(path, with: .color(i == 0 ? .blue : .orange), lineWidth: 2)
                    }
                }.frame(height: 240).clipped().background(Color(uiColor: .secondarySystemBackground))
                Text("Range ±\(range, specifier: "%.0f")"); Slider(value: $range, in: 1...20, step: 1)
                Toggle("Show derivative", isOn: $showDerivative)
                Slider(value: $marker, in: -1...1)
                Text("x = \(marker*range, specifier: "%.2f"), y = \(ProMath15.value(c, at: marker*range), specifier: "%.3f")")
                Text("Slope: \(ProMath15.value(ProMath15.derivative(c), at: marker*range), specifier: "%.3f")")
            } else { Text("Enter a supported polynomial in x.").foregroundStyle(.secondary) }
        }.onAppear { let s = seed.trimmingCharacters(in: .whitespacesAndNewlines); let f = Calculus.functionBody(s) ?? s; if (try? ProMath15.polynomial(f)) != nil { expression = f } }
    }
}

private struct ProTools15: View {
    @State private var expression = "x^3+2x"
    @State private var a = "0"
    @State private var b = "2"
    @State private var steps = "2x+6=14\n2x=8\nx=4"
    @State private var identities = "(x+1)^2=x^2+2x+1"
    @State private var amount = "72"
    @State private var from = "km/h"
    @State private var to = "m/s"
    @State private var formula = "F=ma"
    @State private var first = "2"
    @State private var second = "3"
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Calculus explorer").font(.headline)
            TextField("Polynomial or elementary function", text: $expression).textFieldStyle(.roundedBorder)
            TextField("Lower bound", text: $a).textFieldStyle(.roundedBorder)
            TextField("Upper bound", text: $b).textFieldStyle(.roundedBorder)
            if let c = try? ProMath15.polynomial(expression), let lo = Double(a), let hi = Double(b), lo.isFinite, hi.isFinite {
                Text("Second derivative at upper bound: \(LinearMath.format(ProMath15.value(ProMath15.derivative(ProMath15.derivative(c)), at: hi)))")
                Text("Definite integral: \(LinearMath.format(ProMath15.integral(c, from: lo, to: hi)))")
            }
            if let lo = Double(a), let hi = Double(b), Elementary15.functions.contains(expression) {
                if let result = try? Elementary15.evaluate(expression, at: hi), let area = try? Elementary15.integral(expression, from: lo, to: hi) {
                    Text("Derivative at upper bound: \(LinearMath.format(result.derivative))")
                    Text("Definite integral: \(LinearMath.format(area))")
                } else { Text("Outside the function domain or interval crosses a singularity.") }
            }
            Text("Also supports sin(x), cos(x), exp(x), 1/x, ln(x) in radians.").font(.caption)
            Divider(); Text("Linear equation step checker").font(.headline)
            TextField("One equation per line", text: $steps, axis: .vertical).textFieldStyle(.roundedBorder)
            Text(InkMathReview.review(steps).summary)
            Divider(); Text("Polynomial identity checker").font(.headline)
            TextField("One identity per line", text: $identities, axis: .vertical).textFieldStyle(.roundedBorder)
            Text(ProMath15.checkIdentities(identities).summary)
            Divider(); Text("Unit conversion").font(.headline)
            TextField("Amount", text: $amount).textFieldStyle(.roundedBorder)
            TextField("From (e.g. km/h)", text: $from).textFieldStyle(.roundedBorder)
            TextField("To (e.g. m/s)", text: $to).textFieldStyle(.roundedBorder)
            if let n = Double(amount), let result = try? ProMath15.convert(n, from: from, to: to) { Text("\(LinearMath.format(result)) \(to)").font(.title3) } else { Text("Use compatible units: m, cm, km, mm, kg, g, s, min, h, m/s, km/h, N, kN, J, kJ.") }
            Divider(); Text("Physics (SI units)").font(.headline)
            Picker("Formula", selection: $formula) { ForEach(["F=ma","E=mv²/2","v=d/t"], id: \.self) { Text($0) } }
            TextField(formula == "v=d/t" ? "Distance (m)" : "Mass (kg)", text: $first).textFieldStyle(.roundedBorder)
            TextField(formula == "F=ma" ? "Acceleration (m/s²)" : formula == "v=d/t" ? "Time (s)" : "Speed (m/s)", text: $second).textFieldStyle(.roundedBorder)
            if let x = Double(first), let y = Double(second), let result = try? ProMath15.physics(formula,x,y) { Text("\(LinearMath.format(result)) \(formula == "F=ma" ? "N" : formula == "v=d/t" ? "m/s" : "J")") }
        }.padding(12)
    }
}
