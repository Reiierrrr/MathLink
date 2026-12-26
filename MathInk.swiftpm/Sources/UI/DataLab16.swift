import SwiftUI

struct DataLab16: View {
    let seed:String
    let onInsert:(MathNote)->Void
    @State private var raw = "1,2\n2,5\n3,6\n4,9\n5,9"
    @State private var mode = 0
    private func summary(_ s:Stats16) -> String {
        let f = LinearMath.format
        var rows = ["Mean "+f(s.mean),"Median "+f(s.median),"Mode "+(s.modes.isEmpty ? "none" : s.modes.map(f).joined(separator:", ")),
                    "Population variance "+f(s.variance),"Population SD "+f(sqrt(s.variance))]
        if let fit = s.fit {
            rows.append("y ≈ "+f(fit.slope)+"x + ("+f(fit.offset)+")")
        }
        if let r = s.correlation { rows.append("r ≈ "+f(r)) }
        return rows.joined(separator:"\n")
    }
    private func chart(_ s:Stats16) -> some View {
        Canvas { ctx,size in
            let xs = s.points.map(\.x), ys = s.points.map(\.y)
            let x0 = xs.min()!,x1 = xs.max()!,y0 = min(0,ys.min()!),y1 = max(0,ys.max()!)
            let w = size.width-36,h = size.height-36
            func point(_ x:CGFloat,_ y:CGFloat) -> CGPoint {
                CGPoint(x:18+(x-x0)/max(1e-12,x1-x0)*w,y:18+(y1-y)/max(1e-12,y1-y0)*h)
            }
            if mode == 0 {
                if let fit = s.fit {
                    var line = Path()
                    line.move(to:point(x0,fit.slope*x0+fit.offset))
                    line.addLine(to:point(x1,fit.slope*x1+fit.offset))
                    ctx.stroke(line,with:.color(.orange),lineWidth:2)
                }
                for sample in s.points {
                    let q = point(sample.x,sample.y)
                    ctx.fill(Path(ellipseIn:CGRect(x:q.x-4,y:q.y-4,width:8,height:8)),with:.color(.blue))
                }
            } else {
                var bins = ys
                let lo = ys.min()!, hi = ys.max()!
                if mode == 2 {
                    bins = [CGFloat](repeating:0,count:lo == hi ? 1 : 8)
                    for y in ys {
                        let i = min(7,Int((y-lo)/max(1e-12,hi-lo)*8))
                        bins[i] += 1
                    }
                }
                let high = max(0,bins.max()!),low = min(0,bins.min()!),bw = w/CGFloat(bins.count)
                let scale = h/max(1e-12,high-low)
                for (i,v) in bins.enumerated() {
                    let rect = CGRect(x:18+CGFloat(i)*bw,y:18+(high-max(0,v))*scale,width:bw*(mode == 1 ? 0.8:0.98),height:abs(v)*scale)
                    ctx.fill(Path(rect),with:.color(.teal))
                }
            }
        }.frame(height:185).clipped().background(Color(uiColor:.secondarySystemGroupedBackground)).accessibilityLabel(summary(s))
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("One y or x,y pair per line. Statistics use y. Single values use row numbers for x.").font(.caption)
            TextEditor(text:$raw).frame(height:105).autocorrectionDisabled().textInputAutocapitalization(.never)
            if !seed.isEmpty { Button("Use current reading") { raw = seed } }
            Picker("Chart",selection:$mode) { Text("Scatter").tag(0); Text("Bars").tag(1); Text("Bins").tag(2) }.pickerStyle(.segmented)
            if let stats = try? Stats16(raw) {
                chart(stats)
                if mode == 2 {
                    let values = stats.points.map(\.y)
                    Text("Equal-width bins from \(values.min()!,specifier:"%.3g") to \(values.max()!,specifier:"%.3g") · height shows count").font(.caption)
                }
                Text(summary(stats)).monospacedDigit().textSelection(.enabled)
                Button("Insert statistics") { onInsert(MathNote(problem:"Statistics · \(stats.points.count) values",value:summary(stats))) }
            } else { Text("Check each row. Use the same number of columns throughout.").foregroundStyle(.orange) }
        }
    }
}

/// Orthographic projection. Rotation changes the view, never the source data.
struct Surface16: View {
    @State private var source = "x^2+y^2"
    @State private var preset = 0
    @State private var az = 0.65
    @State private var elevation = 0.48
    @State private var zoom = 1.0
    @State private var start:CGPoint?
    private func mesh(_ e:Expr15) -> some View {
        Canvas { ctx,size in
            let scale = min(size.width,size.height)*0.145*zoom
            func project(_ x:Double,_ y:Double,_ z:Double) -> CGPoint {
                let horiz = x*cos(az)-y*sin(az),depth = x*sin(az)+y*cos(az)
                return CGPoint(x:size.width/2+scale*horiz,y:size.height*0.58+scale*(sin(elevation)*depth-cos(elevation)*z))
            }
            func line(_ a:CGPoint,_ b:CGPoint,_ c:Color) {
                var path = Path();path.move(to:a);path.addLine(to:b)
                ctx.stroke(path,with:.color(c),lineWidth:1.6)
            }
            let o = project(0,0,0)
            for (q,label,color) in [(project(3,0,0),"x",Color.red),(project(0,3,0),"y",Color.green),(project(0,0,3),"z",Color.blue)] {
                line(o,q,color)
                ctx.draw(Text(label).font(.caption).foregroundColor(color),at:q)
            }
            if preset == 2 {
                let q = project(1.5,1.5,2)
                line(o,q,.orange)
                ctx.fill(Path(ellipseIn:CGRect(x:q.x-4,y:q.y-4,width:8,height:8)),with:.color(.orange))
                return
            }
            for dir in 0...1 {
                for i in 0...20 {
                    var path = Path(),last:CGPoint?
                    for j in 0...48 {
                        let a = Double(i)/20,b = Double(j)/48
                        let u = dir == 0 ? a:b,v = dir == 0 ? b:a
                        let pt:CGPoint
                        if preset == 1 {
                            let t = 2*Double.pi*u, r = Double.pi*v
                            pt = project(2*sin(r)*cos(t),2*sin(r)*sin(t),2*cos(r))
                        } else {
                            let x = 4*u-2,y = 4*v-2,z = e.eval(x,["y":y])
                            guard z.isFinite, abs(z)<20 else { last = nil; continue }
                            pt = project(x,y,z)
                        }
                        if let prev = last,hypot(prev.x-pt.x,prev.y-pt.y)<scale*1.5 { path.addLine(to:pt) }
                        else { path.move(to:pt) }
                        last = pt
                    }
                    ctx.stroke(path,with:.color((dir == 0 ? Color.teal : Color.blue).opacity(0.72)),lineWidth:0.9)
                }
            }
        }.frame(height:270).clipped().background(Color(uiColor:.secondarySystemGroupedBackground))
        .contentShape(Rectangle()).gesture(DragGesture().onChanged { v in
            let from = start ?? CGPoint(x:az,y:elevation); start = from
            az = from.x+v.translation.width*0.012
            elevation = max(-1.5,min(1.5,from.y+v.translation.height*0.012))
        }.onEnded { _ in start = nil })
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Picker("Object",selection:$preset) { Text("Surface").tag(0); Text("Sphere").tag(1); Text("Vector").tag(2) }.pickerStyle(.segmented)
            if preset == 0 { TextField("z in x and y",text:$source).textFieldStyle(.roundedBorder).textInputAutocapitalization(.never) }
            if preset == 2 { Text("⟨1.5, 1.5, 2⟩") }
            if let e = try? Expr15.parse(preset == 0 ? source : "0"),e.variables.isSubset(of:["x","y"]) { mesh(e) }
            else { Text("Use x and y only.") }
            Text("Drag to rotate · experimental wireframe").font(.caption)
            Slider(value:$zoom,in:0.25...2).accessibilityLabel("Camera zoom")
            Button("Reset camera") { az = 0.65; elevation = 0.48; zoom = 1 }
        }
    }
}
