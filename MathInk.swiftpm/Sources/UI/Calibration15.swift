import SwiftUI
import PencilKit

private struct PracticePad: UIViewRepresentable {
    let canvas: PKCanvasView
    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .pencilOnly
        canvas.tool = PKInkingTool(.pen,color:.black,width:4)
        canvas.overrideUserInterfaceStyle = .light
        canvas.backgroundColor = .white
        canvas.isScrollEnabled = false
        return canvas
    }
    func updateUIView(_ view: PKCanvasView,context: Context) {}
}

struct Calibration15: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pad = PKCanvasView()
    @State private var examples = [PersonalInk15.Example]()
    @State private var error = ""
    @State private var reset = false
    @State private var saving = false
    @AppStorage("mathlink.practiceIndex15") private var cursor = 0
    private let prompts: [String] = {
        var list: [String] = "0123456789+-×÷=()xyz0123456789".map { String($0) }
        let extra: [String] = ["1/2","3/4","x^2","2^3","√","√x","√9","∫","∫x dx","dy/dx","d/dx","sin(x)","cos(x)","tan(x)","ln(x)","log(x)","exp(x)","2+3=","x+1","y=2x","2x+3=7","x=4","(x+1)^2","1/x","π","a","b","c","θ","f(x)"]
        list.append(contentsOf: extra)
        return list
    }()
    private func refresh() async {
        do { examples = try await InkVault.shared.read().examples }
        catch { self.error = error.localizedDescription }
    }
    private func remove(_ item: PersonalInk15.Example?) {
        Task {
            do { try await InkVault.shared.remove(item); if item == nil { cursor = 0 }; await refresh() }
            catch { self.error = error.localizedDescription }
        }
    }
    private func confirm() {
        guard !saving, prompts.indices.contains(cursor) else { return }
        var paths: [[[Double]]] = []
        for stroke in pad.drawing.strokes {
            var points: [[Double]] = []
            for point in stroke.path {
                let p = point.location.applying(stroke.transform)
                points.append([Double(p.x), Double(p.y)])
            }
            paths.append(points)
        }
        let label = prompts[cursor]
        saving = true
        Task {
            defer { saving = false }
            do {
                _ = try await InkVault.shared.learn(label,paths,calibration:true)
                cursor += 1; pad.drawing = PKDrawing(); error = ""; await refresh()
            } catch { self.error = error.localizedDescription }
        }
    }
    private func exampleRow(_ e: PersonalInk15.Example) -> some View {
        HStack {
            Canvas { ctx,size in
                var path = Path()
                for k in stride(from:0,to:e.vector.count-1,by:2) {
                    let pt = CGPoint(x:CGFloat(e.vector[k])*size.height,y:CGFloat(e.vector[k+1])*size.height)
                    if k % 32 == 0 { path.move(to:pt) } else { path.addLine(to:pt) }
                }
                ctx.stroke(path,with:.color(.primary),lineWidth:1.5)
            }.frame(width:64,height:52)
            Text(e.label)
            Spacer()
            Button(role:.destructive) { remove(e) } label: {
                Image(systemName:"trash").frame(width:44,height:44)
            }.buttonStyle(.borderless).accessibilityLabel("Forget \(e.label)")
        }
    }
    private var practiceSection: some View {
        Section {
            if prompts.indices.contains(cursor) {
                ProgressView(value:Double(cursor),total:Double(prompts.count))
                Text("Write with Apple Pencil · \(cursor+1) of \(prompts.count)").font(.subheadline)
                Text(prompts[cursor]).font(.largeTitle.monospaced()).frame(maxWidth:.infinity)
                PracticePad(canvas:pad).frame(height:165).clipShape(RoundedRectangle(cornerRadius:10))
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(.secondary.opacity(0.4)))
                HStack {
                    Button("Clear") { pad.drawing = PKDrawing() }
                    Spacer()
                    Button("Skip") { pad.drawing = PKDrawing(); cursor += 1 }
                    Button("Confirm", action:confirm).buttonStyle(.borderedProminent)
                }.buttonStyle(.borderless).disabled(saving).frame(minHeight:44)
            } else { Button("Practice again") { cursor = 0 } }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
        } footer: { Text("Write fractions stacked and powers raised. Confirm only matching ink. Up to 200 examples stay on this device and influence suggestions in Check.") }
    }
    private var savedSection: some View {
        Section("Saved examples · \(examples.count)") {
            ForEach(examples.indices.reversed(),id:\.self) { i in
                let e = examples[i]
                exampleRow(e)
            }
            Button("Reset all examples",role:.destructive) { reset = true }
        }
    }
    var body: some View {
        NavigationStack {
            List {
                practiceSection
                savedSection
            }.navigationTitle("My handwriting")
            .toolbar { Button("Done") { dismiss() } }
            .task { await refresh() }
            .confirmationDialog("Forget all handwriting examples?",isPresented:$reset) {
                Button("Forget all",role:.destructive) { remove(nil) }
            }
        }
    }
}
