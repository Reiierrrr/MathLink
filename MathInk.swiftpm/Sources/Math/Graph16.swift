import Foundation

struct Plot16: Codable, Equatable {
    var sources = ["a*x^2+b*x+c","2*x+1",""]
    var visible = [true,true,true]
    var colors = [0,1,2]
    var parameters = ["a":1.0,"b":0.0,"c":-2.0]
    var definitions = ""
    var centerX = 0.0, centerY = 0.0, radius = 6.0
    var grid = true, axes = true, derivative = false
    var line = 0, trace = 0.0, lower = -1.0, upper = 1.0, fill = 0
    var limit = 10.0, step = 0.1, interval = 1.0
    var linked = false
    var caption:String { sources.filter { !$0.isEmpty }.joined(separator:" · ") }
    init(seed:String = "") {
        let text = seed.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let lines = text.components(separatedBy:"\n")
        let equations = lines.filter { $0.hasPrefix("y=") || $0.hasPrefix("f(x)=") }
        if let first = equations.first {
            sources = [first,"",""]
            definitions = lines.filter { !equations.contains($0) }.joined(separator:"\n")
            parameters = [:]
        } else if lines.count == 1 {
            sources = [text.hasSuffix("=") ? String(text.dropLast()) : text,"",""]
            parameters = [:]
        }
    }
    static func read(_ data:Data?) -> Self? {
        guard let data, let item = try? JSONDecoder().decode(Self.self,from:data),
          item.sources.count == 3,item.colors.count == 3,item.visible.count == 3,
          item.colors.allSatisfy({(0..<5).contains($0)}),(0.05...10000).contains(item.radius),
          (1...50).contains(item.limit),item.step > 0 else { return nil }
        return item
    }
    func curves() throws -> [Curve16] {
        let values = try Live15.resolve(definitions)
        let env = parameters.merging(values) { _,new in new }
        return try sources.indices.compactMap { i in
            if !visible[i] || sources[i].trimmingCharacters(in:.whitespaces).isEmpty { return nil }
            return try Curve16(sources[i],slot:i,env:env)
        }
    }
    func sliderKeys() -> [String] {
        let fixed = Set((try? Live15.resolve(definitions))?.keys.map{$0} ?? [])
        return Set(((try? curves()) ?? []).flatMap { $0.variables }).subtracting(fixed).sorted()
    }
}

struct Curve16 {
    let slot:Int
    var kind = "y"
    var a:Expr15, b:Expr15?
    var env:[String:Double]
    var variables:Set<String> { a.variables.union(b?.variables ?? []).subtracting(isFunction ? ["x"] : ["t"]) }
    var isFunction:Bool { !["polar","param"].contains(kind) }
    init(_ source:String,slot:Int = 0,env:[String:Double] = [:]) throws {
        self.slot = slot
        var s = source.filter { !$0.isWhitespace }
        if s.hasPrefix("r=") { kind = "polar"; s.removeFirst(2) }
        else if s.contains(";") {
            let parts = s.components(separatedBy:";")
            guard parts.count == 2 else { throw MathIssue.invalid("Use x(t);y(t).") }
            kind = "param"; s = parts[0]; b = try Expr15.parse(parts[1])
        } else if let prefix = ["y<=","y>=","y<","y>","y=","f(x)="].first(where:{s.hasPrefix($0)}) {
            kind = prefix.contains(">") ? "above" : prefix.contains("<") ? "below" : "y"
            s.removeFirst(prefix.count)
        }
        a = try Expr15.parse(s)
        self.env = env
        if isFunction { self.env.removeValue(forKey:"x") }
        for k in variables where self.env[k] == nil { self.env[k] = 1 }
    }
    func value(_ x:Double) -> Double { a.eval(x,env) }
    func point(_ t:Double) -> CGPoint {
        if isFunction { return CGPoint(x:t,y:value(t)) }
        var local = env; local["t"] = t
        let v = a.eval(0,local)
        if let b { return CGPoint(x:v,y:b.eval(0,local)) }
        return CGPoint(x:v*cos(t),y:v*sin(t))
    }
    func segments(_ plot:Plot16, samples:Int = 480) -> [[CGPoint]] {
        let start = isFunction ? plot.centerX-plot.radius : 0
        let span = isFunction ? 2*plot.radius : 2*Double.pi
        var parts = [[CGPoint]](), run = [CGPoint]()
        func valid(_ p:CGPoint) -> Bool {
            p.x.isFinite && p.y.isFinite && abs(p.y-plot.centerY)<plot.radius*8 && abs(p.x-plot.centerX)<plot.radius*8
        }
        func close() { if run.count > 1 { parts.append(run) }; run.removeAll(keepingCapacity:true) }
        let dt = span/Double(samples)
        for i in 0...samples {
            let t = start+dt*Double(i), p = point(t)
            guard valid(p) else { close(); continue }
            if let old = run.last {
                let mid = point(t-dt/2)
                if !valid(mid) || hypot(mid.x-(old.x+p.x)/2,mid.y-(old.y+p.y)/2)>plot.radius*0.04 { close() }
            }
            run.append(p)
        }
        close(); return parts
    }
    static func roots(_ lo:Double,_ hi:Double,_ f:(Double)->Double) -> [Double] {
        var roots = [Double]()
        var l = lo,fl = f(lo)
        for i in 1...600 {
            let r = lo+(hi-lo)*Double(i)/600, fr = f(r)
            defer { l = r; fl = fr }
            guard fl.isFinite,fr.isFinite,fl != fr,fl*fr <= 0 else { continue }
            var a = l,b = r
            for _ in 0..<50 {
                let m = (a+b)/2,y = f(m)
                if !y.isFinite { break }
                if y*fl > 0 { a = m } else { b = m }
            }
            let x = (a+b)/2
            if abs(f(x)) < 1e-7,abs((roots.last ?? .infinity)-x)>1e-6 { roots.append(x) }
            if roots.count >= 16 { break }
        }
        return roots
    }
    func analysis(_ p:Plot16,_ second:Curve16?) -> String {
        guard isFunction else { return "Parameter t runs from 0 to 2π." }
        let lo = p.centerX-p.radius,hi = p.centerX+p.radius
        func fmt(_ n:Double) -> String { abs(n)<1e-9 ? "0" : String(format:"%.5g",n) }
        func list(_ xs:[Double]) -> String { xs.isEmpty ? "none detected" : xs.map(fmt).joined(separator:", ") }
        var roots = Self.roots(lo,hi,value)
        var info = [String]()
        if value(0).isFinite { info.append("y-intercept ≈ "+fmt(value(0))) }
        if let d = try? a.derivative() {
            let stationary = Self.roots(lo,hi) { d.eval($0,env) }
            for x in stationary where value(x).isFinite {
                let left = d.eval(x-1e-5,env),right = d.eval(x+1e-5,env)
                guard left*right < 0 else { continue }
                if abs(value(x)) < 1e-9 && !roots.contains(where:{abs($0-x)<1e-6}) { roots.append(x) }
                info.append((left < 0 ? "Minimum" : "Maximum")+" ≈ ("+fmt(x)+", "+fmt(value(x))+")")
            }
        }
        info.insert("Roots ≈ "+list(roots.sorted()),at:0)
        if let second,second.isFunction {
            info.append("Intersections, x ≈ "+list(Self.roots(lo,hi){ value($0)-second.value($0) }))
        }
        if p.fill != 0 {
            var integrand = a
            if p.fill == 2 {
                guard let second,second.isFunction else { return info.joined(separator:"\n")+"\nChoose two functions." }
                integrand = .call("abs",.binary("-",a,second.a))
            }
            let merged = env.merging(second?.env ?? [:]) { a,_ in a }
            if let area = try? integrand.integral(p.fill == 2 ? min(p.lower,p.upper) : p.lower,p.fill == 2 ? max(p.lower,p.upper) : p.upper,merged) {
                info.append((p.fill == 2 ? "Area ≈ " : "Signed integral ≈ ")+fmt(area))
            } else { info.append("Integral unavailable. Check the interval.") }
        }
        return info.joined(separator:"\n")
    }
}

struct Stats16 {
    let points:[CGPoint]
    let mean,median,variance:Double
    let modes:[Double]
    let fit:(slope:Double,offset:Double)?,correlation:Double?
    init(_ input:String) throws {
        let lines = input.split(whereSeparator:\.isNewline)
        guard (1...500).contains(lines.count),input.count < 12000 else { throw MathIssue.invalid("Use 1–500 rows.") }
        var samples = [CGPoint](), columns = 0
        for (i,line) in lines.enumerated() {
            let pair = line.split(whereSeparator:{$0 == "," || $0.isWhitespace})
            let v = pair.compactMap { Double($0) }
            guard pair.count == v.count,(1...2).contains(v.count),(columns == 0 || columns == v.count),
                  v.allSatisfy({ abs($0) <= 1e12 }) else { throw MathIssue.invalid("Use one value or one x,y pair on each line.") }
            columns = v.count
            samples.append(CGPoint(x:v.count == 1 ? Double(i+1) : v[0],y:v.last!))
        }
        points = samples
        let n = Double(samples.count), xs = samples.map { Double($0.x) }, ys = samples.map { Double($0.y) }
        let x = xs.reduce(0,+)/n,y = ys.reduce(0,+)/n
        let sorted = ys.sorted(),m = sorted.count/2
        mean = y; median = (sorted[m]+sorted[(sorted.count-1)/2])/2
        let counts = Dictionary(grouping:ys,by:{$0}).mapValues(\.count)
        let largest = counts.values.max()!
        modes = largest == 1 ? [] : counts.filter { $0.value == largest }.keys.sorted()
        let xx = xs.reduce(0.0){ $0+($1-x)*($1-x) }, yy = ys.reduce(0.0){ $0+($1-y)*($1-y) }
        var xy = 0.0
        for i in xs.indices { xy += (xs[i]-x)*(ys[i]-y) }
        variance = yy/n
        fit = xx > 0 ? (xy/xx,y-xy/xx*x) : nil
        correlation = xx*yy > 0 ? xy/sqrt(xx*yy) : nil
    }
}
