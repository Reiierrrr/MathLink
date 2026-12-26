import Foundation

// Every fixture draws actual centerlines in page coordinates. It enters the
// row grouper with a physical equals sign. Vision votes are supplied explicitly.
@main struct HandwritingTests {
    typealias Ink = [[CGPoint]]
    static let strokes: [Character:[[Int]]] = [
        "0":[[50,20,3,16,39,79,97,93,80,50]],"1":[[50,59]],"2":[[3,20,60,82,64,9,99]],
        "3":[[1,40,80,91,82,34,64,85,87,68,39,9]],"4":[[60,6,96],[70,79]],
        "5":[[90,20,14,43,74,85,87,69,29,8]],"6":[[80,40,12,5,18,39,79,97,75,44,15]],
        "x":[[0,99],[90,9]],"y":[[30,2,3,53,82,90,78,49,19,8]],"d":[[90,88,69,29,7,15,45,85]],
        "+":[[5,95],[50,59]],"-":[[5,95]],"=":[[3,93],[6,96]],
        "∫":[[91,80,60,51,48,39,19,8]],"(":[[90,42,5,27,89]],")":[[0,91,96,69,39]]
    ]
    static func draw(_ s: String, x: Double = 0, y: Double = 20, scale: Double = 1) -> Ink {
        var pen: Ink = [], cursor = x, raised = false
        for c in s {
            if c == "^" { raised = true; continue }
            let w = (raised ? 10.0 : (c == "∫" ? 14 : 16))*scale
            let h = (raised ? 13.0 : (c == "∫" ? 42 : 22))*scale
            for path in strokes[c]! {
                pen.append(path.map { i in
                    let xx = cursor+Double(i/10)*w/9
                    let yy = y+(raised ? -9 : (c == "∫" ? -10 : 0))*scale+Double(i%10)*h/9
                    return CGPoint(x:xx,y:yy)
                })
            }
            raised = false
            cursor += w+5*scale
        }
        return pen
    }
    static func fraction(_ a: String, _ b: String, x: Double = 0) -> Ink {
        let top = draw(a,x:x+4,y:0,scale:0.7)
        let bar = [[CGPoint(x:x,y:20),CGPoint(x:x+30,y:20)]]
        return top+bar+draw(b,x:x+4,y:25,scale:0.7)
    }
    static func boxes(_ paths: Ink) -> [CGRect] {
        paths.map { path in path.reduce(CGRect.null) { $0.union(CGRect(x:$1.x-0.5,y:$1.y-0.5,width:1,height:1)) } }
    }
    static func main() async {
        var failures = 0, count = 0
        func check(_ value: Bool, _ name: String) {
            count += 1
            if !value { failures += 1; print("FAIL",name) }
        }
        func scan(_ paths: Ink, _ votes: [String] = [], suffix: Bool = true) async -> InkReading {
            let bounds = boxes(paths)
            let groups = SpatialInk.rows(bounds)
            check(groups == [Array(paths.indices)],"single row \(groups)")
            let end = SpatialInk.trailingEqualsIndices(bounds)
            check((end.count == 2) == suffix,"equals \(end)")
            let ids = paths.indices.filter { !end.contains($0) }
            let r = await InkRecognition(boxes:ids.map { bounds[$0] },paths:ids.map { paths[$0] },trailingEquals:suffix)
                .read { part in InkSample(heads:part.count == ids.count ? votes : []) }
            if !r.glyphs.isEmpty {
                check(r.glyphs.flatMap { $0.ids }.sorted() == Array(ids.indices),"stroke coverage")
            }
            print("Read",r.best,"|",r.hint ?? "approved","|", r.log.joined(separator:" / "))
            if r.hint != nil { print(r.glyphs.map { $0.description }.joined(separator:" | ")) }
            return r
        }
        func answer(_ r: InkReading,_ text: String,_ value: String) {
            check(r.best == text,"expected "+text)
            if case .answer(_,let observed) = AutoDecision.evaluate(r) {
                check(observed == value,"answer "+observed)
            } else { check(false,"requires review for "+text) }
        }
        answer(await scan(draw("5+5=")),"5+5=","= 10")
        answer(await scan(draw("5+5="),["5→5"]),"5+5=","= 10")
        answer(await scan(draw("5^3="),["53"]),"5^3=","= 125")
        answer(await scan(draw("5^4=")),"5^4=","= 625")
        answer(await scan(draw("6+6=")),"6+6=","= 12")
        let eq = draw("=",x:38,y:9)
        answer(await scan(fraction("5","5")+eq),"(5)/(5)=","= 1")
        answer(await scan(fraction("5","2")+eq),"(5)/(2)=","= 2.5")
        let two = fraction("1","2")+draw("+",x:37,y:9)+fraction("3","4",x:60)+draw("=",x:98,y:9)
        answer(await scan(two),"(1)/(2)+(3)/(4)=","= 1.25")
        let mixed = draw("1+",y:9)+fraction("5","2",x:45)+draw("=",x:82,y:9)
        answer(await scan(mixed),"1+(5)/(2)=","= 3.5")
        var bad = await scan(draw("5+5="),["6+6","6+6"])
        check(bad.approved == nil && bad.choices.contains("5+5="),"conflicting OCR")
        bad.hint = nil
        check(bad.approved == nil,"sticky veto")
        check(await scan(draw("5^3="),["6^3"]).approved == nil,"wrong base")
        check(await scan(draw("5+5="),["6+4"]).approved == nil,"same sum different digits")
        check(await scan(fraction("5","5")+eq,["6/6"]).approved == nil,"same ratio different digits")
        check(await scan(draw("5+5="),["5-5"]).approved == nil,"wrong operation")
        let source = await scan(draw("5y+5=0"),suffix:false)
        var request = await scan(draw("y="))
        check(source.approved == "5y+5=0" && request.approved == "y=","equation & request")
        request.attachEquation(source)
        answer(request,"5y+5=0\ny=","y = -1")
        var ambiguous = InkReading(choices:["y="])
        ambiguous.attachEquation(InkReading(choices:["5y+5=0"],hint:"Digit conflict"))
        check(ambiguous.approved == nil,"uncertain source cannot bind")
        check(!InkGrammar.plausible("++6=") && !InkGrammar.plausible("+4="),"missing operand")
        let partial = await scan(draw("+1="))
        check(partial.approved == nil,"leading operator must be reviewed")
        let unfinished = await scan(draw("(4"),suffix:false)
        check(unfinished.approved == nil,"unclosed bracket must be reviewed")
        let crossing = [[CGPoint(x:0,y:0),CGPoint(x:16,y:0),CGPoint(x:6,y:22)],
                        [CGPoint(x:1,y:12),CGPoint(x:14,y:12)]]
        let mark = PenSymbols.match(crossing,box:CGRect(x:0,y:0,width:16,height:22),labels:"7+")
        check(mark?.label != "+","bent stroke with a crossbar")
        let def = await scan(draw("y=3x^3+5x"),suffix:false)
        var diff = await scan(fraction("dy","dx")+eq)
        diff.attach(def)
        answer(diff,"y=3x^3+5x\ndy/dx=","= 9x² + 5")
        answer(await scan(draw("∫3x^2+x+5dx=")),"∫3x^2+x+5dx=","= x³ + x²/2 + 5x + C")
        let report = await PrototypeCheck.run()
        print(report)
        check(report.contains("P12 equations · pass"),"P12 sequence self-check")
        check(report.contains("P7 CNN · pass") && report.contains("Page layout · 4 of 4"),"on-device check")
        let slope = (0..<9).map { i in CGRect(x:i*22,y:i*5,width:16,height:22) }
        let parallel = slope.map { $0.offsetBy(dx:0,dy:42) }
        let groups = SpatialInk.rows(slope+parallel)
        check(groups.count == 2 && groups.contains(Array(0..<9)) && groups.contains(Array(9..<18)),"parallel slanted rows")
        let cancelled = Task { () -> InkReading in
            await InkRecognition(boxes:boxes(two),paths:two,trailingEquals:true).read { _ in
                try? await Task.sleep(nanoseconds:10_000_000)
                return InkSample(heads:["5+5"])
            }
        }
        cancelled.cancel()
        let aborted = await cancelled.value
        check(aborted.approved == nil,"cancelled recognition")
        print(count-failures,"of",count,"aligned ink checks passed")
        if failures > 0 { exit(1) }
    }
}
