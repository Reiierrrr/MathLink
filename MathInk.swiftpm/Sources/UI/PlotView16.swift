import SwiftUI

struct PlotSurface16: View {
    let plot: Plot16
    static let inks:[Color] = [.blue,.orange,.teal,.purple,.pink]
    var body: some View {
        Canvas { ctx,size in
            let p = plot
            guard size.width > 0, p.radius.isFinite, p.radius > 0 else { return }
            let unit: CGFloat = size.width / (2 * CGFloat(p.radius))
            let mid = CGPoint(x:size.width/2-CGFloat(p.centerX)*unit,y:size.height/2+CGFloat(p.centerY)*unit)
            func project(_ q:CGPoint) -> CGPoint { CGPoint(x:mid.x+q.x*unit,y:mid.y-q.y*unit) }
            func rule(_ a:CGPoint,_ b:CGPoint,_ color:Color,_ w:CGFloat = 1) {
                var path = Path(); path.move(to:a); path.addLine(to:b)
                ctx.stroke(path,with:.color(color),lineWidth:w)
            }
            let base: CGFloat = CGFloat(pow(10.0,floor(log10(p.radius/4))))
            let factors: [CGFloat] = [1,2,5,10]
            let spacing: CGFloat = factors.map{$0*base}.first(where:{$0*unit>=34}) ?? base*10
            let step = spacing*unit
            if p.grid || p.axes {
                for axis in 0...1 {
                    let horizontal = axis == 1
                    let extent = horizontal ? size.height : size.width
                    let origin = horizontal ? mid.y : mid.x
                    for v in stride(from:origin.truncatingRemainder(dividingBy:step),through:extent,by:step) where v >= 0 {
                        let zero = abs(v-origin)<0.1
                        let color = Color.secondary.opacity(zero && p.axes ? 0.8 : 0.19)
                        if p.grid || zero {
                            rule(horizontal ? CGPoint(x:0,y:v) : CGPoint(x:v,y:0),
                                 horizontal ? CGPoint(x:size.width,y:v) : CGPoint(x:v,y:size.height),color)
                        }
                        if p.axes && !zero && size.width > 200 {
                            let direction: CGFloat = horizontal ? -1 : 1
                            let value: CGFloat = (v-origin)/unit*direction
                            let label = Text(String(format:"%.3g",Double(value))).font(.caption2.monospacedDigit()).foregroundColor(.secondary)
                            ctx.draw(label,at:horizontal ? CGPoint(x:18,y:v-7) : CGPoint(x:v,y:size.height-10))
                        }
                    }
                }
            }
            guard let curves = try? p.curves(),let first = curves.first else { return }
            func draw(_ c:Curve16,_ color:Color,_ width:CGFloat,_ shade:Bool) {
                for run in c.segments(p) {
                    var path = Path()
                    for (i,point) in run.enumerated() {
                        let q = project(point)
                        if i == 0 { path.move(to:q) } else { path.addLine(to:q) }
                        if !shade { continue }
                        var end:CGFloat?
                        if c.kind == "above" { end = 0 }
                        if c.kind == "below" { end = size.height }
                        if c.slot == first.slot && c.isFunction && p.fill != 0 &&
                            (min(p.lower,p.upper)...max(p.lower,p.upper)).contains(Double(point.x)) {
                            if p.fill == 1 { end = mid.y }
                            else if curves.count > 1 && curves[1].isFunction {
                                let y = curves[1].value(Double(point.x))
                                if y.isFinite { end = mid.y-CGFloat(y)*unit }
                            }
                        }
                        if let y = end { rule(q,CGPoint(x:q.x,y:min(size.height,max(0,y))),color.opacity(0.14),size.width/480+0.3) }
                    }
                    let strict = p.sources[c.slot].contains("<") || p.sources[c.slot].contains(">")
                    let dash:[CGFloat] = strict && !p.sources[c.slot].contains("=") ? [5,4] : []
                    ctx.stroke(path,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round,dash:dash))
                }
            }
            for curve in curves { draw(curve,Self.inks[p.colors[curve.slot]],2.2,true) }
            let t = first.isFunction ? p.centerX+p.trace*p.radius : (p.trace+1)*Double.pi
            let point = first.point(t)
            if first.isFunction,let d = try? first.a.derivative() {
                if p.derivative { var other = first; other.a = d; draw(other,.purple,1.5,false) }
                if p.line != 0 && point.y.isFinite {
                    let slope = d.eval(t,first.env)
                    let q = project(point)
                    if slope.isFinite {
                        let theta: Double = atan(slope)+(p.line == 2 ? Double.pi/2 : 0)
                        let dx: CGFloat = CGFloat(cos(theta))*size.width*3
                        let dy: CGFloat = CGFloat(sin(theta))*size.width*3
                        rule(CGPoint(x:q.x-dx,y:q.y+dy),CGPoint(x:q.x+dx,y:q.y-dy),.secondary,1.5)
                    }
                }
            }
            if point.x.isFinite,point.y.isFinite {
                let q = project(point)
                let dot = Path(ellipseIn:CGRect(x:q.x-5,y:q.y-5,width:10,height:10))
                ctx.fill(dot,with:.color(Self.inks[p.colors[first.slot]]))
                ctx.stroke(dot,with:.color(.white),lineWidth:1.8)
            }
        }
        .background(Color(uiColor:.secondarySystemGroupedBackground)).clipped()
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("Graph of "+plot.caption)
    }
}

struct GraphStudio16: View {
    @State private var p: Plot16
    let onSave:(Plot16)->Void
    let editing:Bool
    let transcript:String?
    @State private var pan:CGPoint?
    @State private var radius:Double?
    @State private var full = false
    @State private var showAnalysis = false
    @State private var analysis = ""
    @State private var animated:String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    init(plot:Plot16,editing:Bool = false,transcript:String? = nil,onSave:@escaping(Plot16)->Void) {
        var initial = plot
        if let transcript, plot.linked { initial.follow(transcript) }
        _p = State(initialValue:initial); self.onSave = onSave; self.editing = editing; self.transcript = transcript
    }
    private var graph:some View {
        GeometryReader { g in
            PlotSurface16(plot:p).contentShape(Rectangle())
                .onTapGesture(coordinateSpace:.local) { point in
                    p.trace = min(1,max(-1,2*Double(point.x)/max(1,Double(g.size.width))-1))
                }
                .gesture(DragGesture(minimumDistance:4).onChanged { value in
                    let start = pan ?? CGPoint(x:CGFloat(p.centerX),y:CGFloat(p.centerY))
                    pan = start
                    let ratio: Double = 2*p.radius/max(1,Double(g.size.width))
                    p.centerX = Double(start.x) - Double(value.translation.width)*ratio
                    p.centerY = Double(start.y) + Double(value.translation.height)*ratio
                }.onEnded { _ in pan = nil })
                .simultaneousGesture(MagnificationGesture().onChanged { value in
                    if radius == nil { radius = p.radius }
                    p.radius = min(10000,max(0.05,(radius ?? p.radius)/Double(value)))
                }.onEnded { _ in radius = nil })
        }.clipShape(RoundedRectangle(cornerRadius:12))
    }
    private var rows:some View {
        ForEach(0..<3,id:\.self) { i in
            HStack {
                Button { p.visible[i].toggle() } label: {
                    Image(systemName:p.visible[i] ? "eye" : "eye.slash").frame(width:44,height:44)
                }.accessibilityLabel("Toggle curve \(i+1)")
                TextField("y = …",text:$p.sources[i]).textFieldStyle(.roundedBorder).disabled(i == 0 && p.linked)
                    .accessibilityLabel("Curve \(i+1)")
                Button { p.colors[i] = (p.colors[i]+1)%5 } label: {
                    Circle().fill(PlotSurface16.inks[p.colors[i]]).frame(width:19,height:19).frame(width:44,height:44)
                }.accessibilityLabel("Change color of curve \(i+1)")
            }
        }
    }
    private var actions:some View {
        HStack {
            Button("Reset view") { p.centerX = 0; p.centerY = 0; p.radius = 6; p.trace = 0 }
            Spacer()
            Menu {
                Toggle("Grid",isOn:$p.grid); Toggle("Axes",isOn:$p.axes)
                Button("Unit circle") { p = Plot16(seed:"cos(t);sin(t)"); p.radius = 1.6 }
                Button("Polar rose") { p = Plot16(seed:"r=3*cos(4t)") }
                Button("Parabola & line") { p = Plot16() }
            } label: { Image(systemName:"slider.horizontal.3").frame(width:44,height:44) }.accessibilityLabel("Graph options")
            Button { full.toggle() } label: {
                Image(systemName:full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right").frame(width:44,height:44)
            }.accessibilityLabel(full ? "Exit full screen" : "Full screen")
        }
    }
    private var trace: some View {
        VStack(alignment:.leading,spacing:4) {
            if let curves = try? p.curves(),let c = curves.first {
                let t = c.isFunction ? p.centerX+p.radius*p.trace : (p.trace+1)*Double.pi
                let q = c.point(t)
                Text(q.x.isFinite && q.y.isFinite ? String(format:"x ≈ %.5g    y ≈ %.5g",Double(q.x),Double(q.y)) : "Undefined here").font(.callout.monospacedDigit())
                Slider(value:$p.trace,in:-1...1).accessibilityLabel("Trace first visible curve")
            } else { Text("Enter a visible curve and check your definitions.").foregroundStyle(.orange) }
        }
    }
    private var parameters:some View {
        VStack(alignment:.leading,spacing:8) {
            ForEach(p.sliderKeys(),id:\.self) { k in
                let v = Binding<Double>(get:{ min(p.limit,max(-p.limit,p.parameters[k] ?? 1)) },set:{ p.parameters[k] = $0 })
                HStack {
                    Text("\(k) = \(v.wrappedValue,specifier:"%.2f")").monospacedDigit()
                    Slider(value:v,in:(-p.limit)...p.limit,step:p.step).accessibilityLabel("Parameter "+k)
                    if !reduceMotion {
                        Button { animated = animated == k ? nil : k } label: {
                            Image(systemName:animated == k ? "pause.fill" : "play.fill").frame(width:44,height:44)
                        }.accessibilityLabel("Animate "+k)
                    }
                }
            }
        }
    }
    private var options:some View {
        DisclosureGroup("Variables & axes") {
            VStack(alignment:.leading,spacing:10) {
                TextField("a=2, one definition per line",text:$p.definitions,axis:.vertical).textFieldStyle(.roundedBorder)
                if let transcript,transcript.replacingOccurrences(of:" ",with:"").components(separatedBy:"\n").contains(where: { $0.hasPrefix("y=") || $0.hasPrefix("f(x)=") }) {
                    Toggle("Link saved page equation",isOn:$p.linked).onChange(of:p.linked) { _,on in
                        if on { p.follow(transcript) }
                    }
                }
                Stepper("Range ±\(Int(p.limit))",value:$p.limit,in:1...50,step:1)
                    .onChange(of:p.limit) { _,limit in
                        p.parameters = p.parameters.mapValues { min(limit,max(-limit,$0)) }
                    }
                Picker("Step",selection:$p.step) { Text("0.01").tag(0.01); Text("0.1").tag(0.1); Text("1").tag(1.0) }
                Button("Reset parameters") { animated = nil; p.parameters = [:] }
                TextField("Horizontal centre",value:$p.centerX,format:.number).textFieldStyle(.roundedBorder)
                TextField("Vertical centre",value:$p.centerY,format:.number).textFieldStyle(.roundedBorder)
            }.padding(.vertical,8)
        }
    }
    private var inspect:some View {
        DisclosureGroup("Analyse first curve",isExpanded:$showAnalysis) {
            VStack(alignment:.leading,spacing:10) {
                Toggle("Derivative",isOn:$p.derivative)
                Picker("At trace",selection:$p.line) { Text("Off").tag(0); Text("Tangent").tag(1); Text("Normal").tag(2) }
                Picker("Shade",selection:$p.fill) { Text("Off").tag(0); Text("Integral").tag(1); Text("Between").tag(2) }
                if p.fill != 0 {
                    HStack {
                        TextField("From",value:$p.lower,format:.number).accessibilityLabel("Lower limit")
                        TextField("To",value:$p.upper,format:.number).accessibilityLabel("Upper limit")
                    }.textFieldStyle(.roundedBorder)
                }
                Text(analysis).font(.callout.monospacedDigit()).textSelection(.enabled)
                Text("Numerical estimates in this window. Check for gaps, steep slopes and missed roots. Use continuous curves for area.").font(.caption).foregroundStyle(.secondary)
            }.padding(.vertical,8)
        }.task(id:showAnalysis ? Optional(p) : nil) {
            guard showAnalysis,let curves = try? p.curves(),let first = curves.first else { analysis = ""; return }
            let snapshot = p
            try? await Task.sleep(nanoseconds:140_000_000)
            guard !Task.isCancelled else { return }
            let info = await Task.detached { first.analysis(snapshot,curves.dropFirst().first) }.value
            if !Task.isCancelled { analysis = info }
        }
    }
    private var table:some View {
        DisclosureGroup("Value table") {
            if let curves = try? p.curves(),let c = curves.first {
                Stepper("Step \(p.interval,specifier:"%.2f")",value:$p.interval,in:0.25...20,step:0.25)
                Grid(horizontalSpacing:24,verticalSpacing:5) {
                    GridRow { Text("x").bold(); Text("y").bold() }
                    ForEach((-5 as Int)...5,id:\.self) { i in
                        let q = c.point(p.centerX+Double(i)*p.interval)
                        GridRow { Text(String(format:"%.5g",Double(q.x))); Text(q.y.isFinite ? String(format:"%.5g",Double(q.y)) : "—") }
                    }
                }.monospacedDigit()
            }
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            rows
            Text("Radians · if(x<0,-x,x) · y=x² · y>sin(x) · r=cos(3t) · cos(t);sin(t)").font(.caption).foregroundStyle(.secondary)
            graph.frame(height:286)
            if p.linked { Text("Linked to the last valid saved y or f(x) equation.").font(.caption) }
            actions
            trace
            parameters
            options
            inspect
            table
            Button(editing ? "Save changes" : "Add graph to page") { onSave(p) }
                .buttonStyle(.borderedProminent).disabled(((try? p.curves()) ?? []).isEmpty)
        }.textInputAutocapitalization(.never).autocorrectionDisabled()
        .fullScreenCover(isPresented:$full) {
            VStack { actions; graph; trace; parameters }.padding()
        }
        .task(id:animated) {
            guard let k = animated,!reduceMotion else { return }
            let start = Date()
            while !Task.isCancelled {
                let v = sin(Date().timeIntervalSince(start))*p.limit
                p.parameters[k] = (v/p.step).rounded()*p.step
                try? await Task.sleep(nanoseconds:33_000_000)
            }
        }
    }
}

