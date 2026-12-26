import SwiftUI

struct Study15: View {
    let seed: String
    let onInsert: (MathNote) -> Void
    @State private var tool = 0
    @State private var source = "x=5\ny=2x+3\nz=x+y"
    @State private var math = "x*sin(x^2)"
    @State private var work = "2x+6=14\n2x=8\nx=3"
    @State private var level = 0
    @State private var stepMode = 0
    @State private var variables = "F=ma\nm=5 kg\na=3 m/s²"
    @State private var bounds = ["0","2"]
    @State private var result = ""
    @State private var started = false
    private var input: String { [source,math,work,variables][tool] }
    private var live: String {
        do {
            let values = try Live15.resolve(source)
            return values.keys.sorted().map { $0+" = "+LinearMath.format(values[$0]!) }.joined(separator:"\n")
        } catch { return error.localizedDescription }
    }
    private var physical: String {
        do { return try Units15.solve(variables) } catch { return error.localizedDescription }
    }
    private func calculate() {
        do {
            let node = try Expr15.parse(math)
            guard node.variables.isSubset(of:["x"]) else { throw MathIssue.invalid("Only x varies here.") }
            if node.variables.isEmpty {
                let n = node.eval()
                guard n.isFinite else { throw MathIssue.invalid("Outside the real domain.") }
                if math.allSatisfy({ "0123456789+-*/^() %".contains($0) }),let r = try? Rational15.exact(node) { result = "= "+r.text }
                else { result = "≈ "+LinearMath.format(n) }
                return
            }
            guard let a = Double(bounds[0]),let b = Double(bounds[1]),a.isFinite,b.isFinite else { throw MathIssue.invalid("Enter numeric bounds.") }
            let d = try node.derivative()
            result = "d/dx = "+d.text+"\nOn the original domain, where differentiable."
            if node.eval(b).isFinite && d.eval(b).isFinite { result += "\nf′(\(bounds[1])) ≈ "+LinearMath.format(d.eval(b)) }
            do { result += "\nIntegral ≈ "+LinearMath.format(try node.integral(a,b)) }
            catch { result += "\n"+error.localizedDescription }
        } catch { result = error.localizedDescription }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Picker("Study",selection:$tool) {
                Text("Live").tag(0); Text("Solve").tag(1); Text("Learn").tag(2); Text("Physics").tag(3)
            }.pickerStyle(.segmented)
            switch tool {
            case 0:
                Text("Linked variables").font(.headline)
                Text("Try f(x)=x^2 then y=f(3) on the next line.").font(.caption)
                TextField("One definition per line",text:$source,axis:.vertical)
                Text(live).monospacedDigit()
                if let values = try? Live15.resolve(source), !values.isEmpty {
                    Button("Insert values") { onInsert(MathNote(problem:source,value:live)) }
                }
            case 1:
                Text("Fractions & calculus").font(.headline)
                TextField("1/3+1/6 or sin(x)",text:$math)
                HStack {
                    TextField("From",text:$bounds[0]).accessibilityLabel("Lower bound")
                    TextField("To",text:$bounds[1]).accessibilityLabel("Upper bound")
                }
                Button("Evaluate",action:calculate).buttonStyle(.borderedProminent)
                Text(result).textSelection(.enabled)
                Text("Radians · Use continuous functions for numerical integration.").font(.caption)
            case 2:
                Picker("Check each step",selection:$stepMode) {
                    Text("Linear").tag(0); Text("Roots").tag(1); Text("d/dx").tag(2); Text("∫").tag(3)
                }.pickerStyle(.segmented)
                Text(stepMode < 2 ? "One equation per line, in x." : "One polynomial per line. Omit +C.").font(.caption)
                TextField("One equation per line",text:$work,axis:.vertical)
                Text(Worked15.review(work,level:level,mode:stepMode))
                if (stepMode != 0 || InkMathReview.review(work).issueLine != nil) && level < 2 {
                    Button(level == 0 ? "Hint" : "Explain this step") { level += 1 }
                }
            default:
                Menu("Choose a formula") {
                    ForEach(Units15.formulas.indices,id:\.self) { i in
                        Button(Units15.formulas[i].0) { variables = Units15.example(i) }
                    }
                }
                TextField("Formula and values",text:$variables,axis:.vertical)
                Text(physical).font(.headline)
                if variables.hasPrefix("F=BIL") { Text("Perpendicular field and current.").font(.caption) }
                if let value = try? Units15.solve(variables) {
                    Button("Insert result") { onInsert(MathNote(problem:variables,value:value)) }
                }
            }
        }.textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
        .onChange(of:stepMode) { _,_ in level = 0 }
        .onChange(of:input) { _,_ in level = 0; result = "" }
        .onChange(of:bounds) { _,_ in result = "" }
        .onAppear {
            guard !started else { return }; started = true
            if !seed.isEmpty && (try? Live15.resolve(seed)) != nil { source = seed }
            else if (try? Units15.solve(seed)) != nil { variables = seed; tool = 3 }
            else if seed.contains("\n") { work = seed; tool = 2 }
            else if !seed.isEmpty { math = seed.hasSuffix("=") ? String(seed.dropLast()) : seed; tool = 1 }
        }
    }
}
