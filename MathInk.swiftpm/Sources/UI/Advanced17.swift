import SwiftUI

struct Advanced17:View {
    let onInsert:(MathNote)->Void
    @State private var input:String
    @State private var operation:Engine17
    @State private var lower="0"
    @State private var upper="2"
    @State private var variable="y"
    @State private var answer:String?
    @State private var issue:String?
    @State private var pending = false
    @State private var revision = UUID()
    init(seed:String,onInsert:@escaping(MathNote)->Void) {
        self.onInsert = onInsert
        var raw = seed.trimmingCharacters(in:.whitespacesAndNewlines)
        if raw.hasSuffix("=") { raw.removeLast() }
        let op:Engine17
        if raw.contains("\n") || raw.contains(";") { op = .system }
        else if raw.contains(where:{"<>≤≥".contains($0)}) { op = .inequality }
        else if raw.contains("=") || raw.isEmpty { op = .solve }
        else if raw.hasPrefix("∫") {
            op = .primitive;raw.removeFirst()
            if raw.hasSuffix("dx") { raw.removeLast(2) }
        } else if raw.hasPrefix("d/dx") { op = .derivative;raw.removeFirst(4) }
        else if raw.hasPrefix("√") { op = .surd;raw.removeFirst() }
        else { op = .expand }
        _input = State(initialValue:raw.isEmpty ? op.example : raw)
        _operation = State(initialValue:op)
    }
    private var rangeNeeded:Bool { operation == .definite || operation == .sum }
    private var question:String {
        var label = operation.rawValue
        if rangeNeeded { label += " [\(lower), \(upper)]" }
        if operation == .taylor || operation == .limit { label += " at "+lower }
        if operation == .partial { label += " · "+variable }
        return label+"\n"+input
    }
    private func run() {
        let token = UUID(), op = operation, source = input,a = lower,b = upper,key = variable
        revision = token;pending = true;answer = nil;issue = nil
        Task {
            let result = await Task.detached(priority:.userInitiated) { () -> (String?,String?) in
                do { return (try op.run(source,a,b,key),nil) }
                catch { return (nil,error.localizedDescription) }
            }.value
            guard token == revision else { return }
            pending = false; answer = result.0; issue = result.1
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Picker("Operation",selection:$operation) {
                ForEach(Engine17.allCases,id:\.self) { op in Text(op.rawValue).tag(op) }
            }.pickerStyle(.menu).frame(minHeight:44)
            Text(operation.hint).font(.footnote).foregroundStyle(.secondary)
            TextField("Enter mathematics",text:$input,axis:.vertical).lineLimit(2...8)
                .font(.body.monospaced()).accessibilityLabel("Mathematical input")
            if rangeNeeded || operation == .limit || operation == .taylor {
                HStack {
                    Text(rangeNeeded ? "From" : "At x =")
                    TextField("0",text:$lower).accessibilityLabel(rangeNeeded ? "Lower bound" : "Expansion or limit point")
                    if rangeNeeded { Text("to");TextField("2",text:$upper).accessibilityLabel("Upper bound") }
                }
            }
            if operation == .partial {
                HStack { Text("With respect to");TextField("y",text:$variable) }
            }
            HStack {
                Button("Calculate",action:run).buttonStyle(.borderedProminent).disabled(pending || input.isEmpty)
                Spacer()
                Button("Use example") { input = operation.example;lower = "0";upper = "2";variable = "y" }
            }.frame(minHeight:44)
            if pending { ProgressView() }
            if let issue { Text(issue).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true) }
            if let answer {
                Divider()
                Text(answer).font(.body.monospaced()).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                Button("Insert result") { onInsert(MathNote(problem:question,value:answer)) }.frame(minHeight:44)
            }
        }
        .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
        .onChange(of:question) { _,_ in revision = UUID();pending = false;issue = nil;answer = nil }
    }
}
