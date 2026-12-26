import Foundation

// Image-derived component rectangles and simulated engine strings exercise
// layout and candidate selection. No screenshots or user ink are in the app.
@main
struct RecognitionTests {
    static func boxes(_ text: String, scale: CGFloat = 1) -> [CGRect] {
        text.split(separator: " ").map { token in
            let v = token.split(separator: ",").map { CGFloat(Int($0)!) * scale }
            return CGRect(x: v[0], y: v[1], width: v[2], height: v[3])
        }
    }
    static func main() async {
        var checks = 0
        var failures = 0
        func check(_ name: String, _ condition: Bool) {
            checks += 1
            if !condition { failures += 1; print("FAIL · " + name) }
        }
        let addition = "209,188,16,21 227,192,16,14 252,189,14,18 272,196,15,4 273,203,14,4"
        let y = "204,238,11,26 218,251,14,4 222,258,11,2 250,247,12,16 264,250,9,15 276,242,12,9 292,252,12,12 314,250,9,16 326,251,12,16"
        let dy = "197,277,10,18 211,284,11,17 199,302,30,4 201,312,10,19 217,313,11,11 245,300,10,4 246,306,10,2"
        let square = "407,236,12,17 426,228,9,10 449,244,13,4 448,250,14,4"
        let cube = "394,285,19,25 421,278,10,17 433,297,16,4 433,302,14,4"
        let square2 = "376,338,26,33 411,331,13,14 421,358,13,2 422,366,12,3"
        let tenth = "524,245,18,30 553,237,4,18 561,243,11,11 572,262,13,5 571,269,16,4"
        let tenth2 = "375,390,19,27 403,388,7,16 411,390,10,11 427,403,11,4 427,412,13,2"
        let sine = "525,297,12,19 541,304,4,13 548,296,2,2 550,303,11,15 572,304,7,17 583,305,9,18 594,311,10,11 606,307,7,21 618,309,14,7 622,318,11,3"
        let polynomial = "249,448,18,33 267,456,27,21 299,456,6,29 316,467,15,4 317,475,13,5 352,454,15,28 370,464,17,18 389,447,13,20 406,463,19,17 448,461,16,23 470,467,13,17 488,448,12,15 511,465,20,17 550,460,16,25 570,465,14,17 593,470,13,3 622,458,5,23 632,465,13,13"
        let stacked = "261,506,14,31 277,522,15,22 263,549,32,5 260,563,14,26 280,570,17,14 308,552,13,6 310,561,10,4"
        for scale: CGFloat in [0.5, 0.8, 1, 1.6, 2] {
            let rows = [addition,y,dy,square,cube,square2,tenth,tenth2,sine]
            let groups = rows.map { boxes($0, scale: scale) }
            let input = groups.flatMap { $0 } + boxes("778,274,20,80 770,376,2,2", scale: scale)
            let output = SpatialInk.rows(input)
            var start = 0
            for (i,row) in groups.enumerated() {
                check("row \(i) at \(scale)", output.contains(Array(start..<(start + row.count))))
                start += row.count
            }
            let large = boxes(polynomial, scale: scale)
            let bottom = boxes(stacked, scale: scale)
            check("whole polynomial at \(scale)", SpatialInk.rows(large+bottom).contains(Array(large.indices)))
            check("two powers at \(scale)", SpatialInk.elevated(large, excluding: []) == [7,11])
            check("fraction at \(scale)", SpatialInk.stacks(bottom).first?.indices.count == 5)
            check("two-digit power at \(scale)", SpatialInk.elevated(groups[6], excluding: []) == [1,2])
            check("second tenth power at \(scale)", SpatialInk.elevated(groups[7], excluding: []) == [1,2])
            check("no exponent on sin at \(scale)", SpatialInk.elevated(groups[8], excluding: []).isEmpty)
            check("decimal dot at \(scale)", SpatialInk.elevated(boxes("0,10,12,18 15,26,2,2 20,10,12,18", scale: scale), excluding: []).isEmpty)
            check("cross at \(scale)", SpatialInk.elevated(boxes("0,10,12,17 0,11,12,16 17,10,13,18", scale: scale), excluding: []).isEmpty)
            check("flat 23 at \(scale)", SpatialInk.elevated(boxes("10,10,12,22 30,11,14,21", scale: scale), excluding: []).isEmpty)
        }
        check("minus stays minus", SpatialInk.stacks(boxes("0,0,10,15 15,8,12,2 32,0,10,16")).isEmpty)
        check("far definition", !SpatialInk.nearbyDefinition(CGRect(x: 20,y: 0,width: 120,height: 20),CGRect(x: 20,y: 300,width: 80,height: 42)))
        check("overlapping columns", !SpatialInk.sameColumn(CGRect(x: 20,y: 0,width: 420,height: 20),CGRect(x: 300,y: 60,width: 80,height: 42)))
        check("close definition", SpatialInk.nearbyDefinition(CGRect(x: 204,y: 238,width: 134,height: 28),CGRect(x: 197,y: 277,width: 59,height: 54)))
        check("never promote an unrelated number", InkCandidates.rank(["s1n (3O)", "300","300"], trailingEquals: true).first == "sin(30)=")
        check("missing function", InkCandidates.conflict("300=", strokes: 8, hasEquals: false, heads: ["300"]) != nil)
        check("no bonus for math", InkCandidates.rank(["?+6", "6"], trailingEquals: true).first == "?+6=")
        check("reject lone dy", InkCandidates.fraction(upper: ["dy"], lower: ["7"], combined: []) == nil)
        check("preserve fraction", InkCandidates.fraction(upper: ["6"], lower: ["3"], combined: []) == "(6)/(3)")
        check("cos survives cleanup", InkCandidates.preferred("C0S(6O°)") == "cos(60°)")
        check("reject unclear implicit power", InkCandidates.restore("y=x+5x", powers: ["2"], baseCount: 5) == nil)
        check("correct term", InkCandidates.restore("y=x+5x2", powers: ["2"], baseCount: 5) == "y=x+5x^2")
        let two = [CGPoint(x:0,y:3),CGPoint(x:2,y:0),CGPoint(x:6,y:0),CGPoint(x:7,y:2),CGPoint(x:6,y:5),CGPoint(x:0,y:10),CGPoint(x:8,y:10)]
        let seven = [CGPoint(x:0,y:0),CGPoint(x:4,y:0),CGPoint(x:8,y:0),CGPoint(x:6,y:5),CGPoint(x:4,y:10)]
        let z = [CGPoint(x:0,y:0),CGPoint(x:5,y:0),CGPoint(x:8,y:0),CGPoint(x:0,y:10),CGPoint(x:8,y:10)]
        let three = [CGPoint(x:0,y:1),CGPoint(x:6,y:0),CGPoint(x:7,y:2),CGPoint(x:3,y:5),CGPoint(x:8,y:7),CGPoint(x:6,y:10),CGPoint(x:0,y:9)]
        let box = CGRect(x:0,y:0,width:8,height:10)
        check("shape 2", StrokeFeatures.digit(two, in: box) == "2")
        check("shape 3", StrokeFeatures.digit(three, in: box) == "3")
        check("7 is not 2", StrokeFeatures.digit(seven, in: box) != "2")
        check("z is not 2", StrokeFeatures.digit(z, in: box) != "2")
        func scan(_ line: String, _ heads: [String], _ parts: [[Int]: String] = [:],
                  paths: [[CGPoint]]? = nil, suffix: Bool = true) async -> InkReading {
            let rects = Array(boxes(line).dropLast(suffix ? 2 : 0))
            let engine = InkRecognition(boxes: rects, paths: paths ?? Array(repeating: [], count: rects.count), trailingEquals: suffix)
            return await engine.read { indices in
                if indices.count == rects.count { return InkSample(heads: heads) }
                return InkSample(heads: parts[indices].map { [$0] } ?? [])
            }
        }
        func answer(_ result: InkReading) -> String? {
            guard let text = result.approved else { return nil }
            return InkMathReview.review(text).answer
        }
        check("A", answer(await scan(addition, ["5+5"])) == "= 10")
        check("B1", answer(await scan(square, ["22"], paths: [two,two])) == "= 4")
        check("B2", answer(await scan(square2, ["22"], [[0]:"2", [1]:"2"])) == "= 4")
        check("B3", answer(await scan(cube, ["23"], paths: [two,three])) == "= 8")
        check("B uncertain", await scan(square, ["22"]).approved == nil)
        check("B conflict", await scan(square, ["2^3"], paths: [two,two]).approved == nil)
        check("5 to the tenth", answer(await scan(tenth, ["510"], [[0]:"5", [1,2]:"10"])) == "= 9765625")
        check("C", answer(await scan("1,1,6,10 12,1,6,10 22,4,8,1 22,8,8,1", ["22"], paths: [two,two])) == "= 22")
        check("C product", InkMathReview.review("2×2=").answer == "= 4")
        let request = await scan(dy, ["dydx"], [[0,1]:"dy",[3,4]:"dx"])
        var d = request
        d.attach(InkReading(choices: ["y=3x^2+x"]))
        check("D", answer(d) == "= 6x + 1")
        let def = await scan(y, ["y=5x2+3x"], [[0,1,2,3,4]:"y=5x",[5]:"2",[6,7,8]:"+3x"], suffix: false)
        var deriv = request
        deriv.attach(def)
        check("screen 1 derivative", answer(deriv) == "= 10x + 3")
        let poly = await scan(polynomial, ["f(x)=3x3+2x2+5x-10"], [[7]:"3", [11]:"2"], suffix: false)
        var long = await scan(stacked, ["dy/dx"], [[0,1]:"dy", [3,4]:"d×"])
        long.attach(poly)
        check("screen 2 derivative", answer(long) == "= 9x² + 4x + 5")
        check("E", InkMathReview.review("y=5x²+5\ndy/dx=").answer == "= 10x")
        check("F", InkMathReview.review(InkCandidates.preferred("6x5=")).answer == "= 30")
        check("G", answer(await scan(sine, ["300","S1n (3O)"])) == "= 0.5")
        check("G partial", await scan(sine, ["300"]).approved == nil)
        check("G undefined", InkMathReview.review("tan(90)=").detail.contains("undefined"))
        check("H", InkMathReview.review("3x+5=").answer == nil)
        check("I", answer(request) == nil)
        check("J", InkMathReview.review("2x+6=18=").answer == "x = 6")
        check("K", InkMathReview.review("d/dx((x+1)^2)").answer == "= 2x + 2")
        check("K integral", InkMathReview.review("∫(6x²+4)dx").answer == "= 2x³ + 4x + C")
        let xx = "0,0,10,19 18,2,12,13 18,2,12,13 35,1,12,17 55,6,12,2 55,11,12,2"
        let crosses = [[],[CGPoint(x:18,y:2),CGPoint(x:30,y:15)], [CGPoint(x:18,y:15),CGPoint(x:30,y:2)],[]]
        let droppedX = await scan(xx, ["65"], [[0]:"6", [3]:"5"], paths: crosses)
        check("recover crossed multiplication", answer(droppedX) == "= 30")
        check("unresolved cross", await scan(xx, ["65"], paths: crosses).approved == nil)
        check("explicit exponent with empty crops", answer(await scan(tenth, ["5¹⁰"])) == "= 9765625")
        check("conflicting power base", await scan(square, ["52"], paths: [two,two]).approved == nil)
        check("numerical disagreement", await scan(addition, ["5+5","5+6"]).approved == nil)
        let paren = [CGPoint(x:5,y:0),CGPoint(x:1,y:3),CGPoint(x:0,y:5),CGPoint(x:1,y:7),CGPoint(x:5,y:10)]
        let close = paren.map { CGPoint(x: 5 - $0.x, y: $0.y) }
        let sinePaths: [[CGPoint]] = [[],[],[],[],paren,[],[],close]
        let splitTrig = await scan(sine, ["300"], [[0,1,2,3]:"sin", [5,6]:"30"], paths: sinePaths)
        check("separate name and angle", answer(splitTrig) == "= 0.5")
        let wrongStack = await scan(stacked, ["23"], [[0,1]:"2", [3,4]:"3"])
        check("normal fraction stays numeric", wrongStack.approved == "(2)/(3)=")
        let zeroDenominator = await scan(stacked, ["20"], [[0,1]:"2", [3,4]:"0"])
        check("fraction division by zero", answer(zeroDenominator) == nil)
        check("no substitute for missing stack", await scan(stacked, ["23"]).approved == nil)
        check("reject mixed anonymous digit and formula", await scan(y, ["53"], [[5]:"2"], suffix: false).approved == nil)
        check("same-column definition too ambiguous", def.hint == nil && def.best == "y=5x^2+3x")
        func decision(_ text: String, hint: String? = nil) -> AutoDecision {
            AutoDecision.evaluate(InkReading(choices: [text], hint: hint))
        }
        check("receipt for valid calculation", decision("5+5=") == .answer(problem: "5+5", value: "= 10"))
        check("uncertain reading requires edit", decision("22=", hint: "Check the raised digits") == .review("Check the raised digits"))
        check("missing function body", decision("f(x)=") == .review("Finish the function"))
        check("incomplete definition", decision("y=") == .review("Finish the function"))
        check("derivative without context", decision("dy/dx=") == .review("Write y = … above this line"))
        check("incomplete x", decision("3x+5=") == .review("Give x a value or finish the equation"))
        check("undefined trig", decision("tan(90)=") == .review("Tangent is undefined at this angle."))
        check("empty OCR", decision("") == .review("Check the handwriting"))
        check("no automatic answer without terminal equals", decision("2+3") == .review("Check “2+3”"))
        let longText = String(repeating: "z", count: 35)
        let short = String(repeating: "z", count: 25)
        check("preview is capped", decision(longText) == .review("Check “\(short)”"))
        check("value from preceding line", InkMathReview.review("x = 2\n2x + 5 =").answer == "= 9")
        check("negative x in a power", InkMathReview.review("x=-3\nx^2+2x=").answer == "= 3")
        check("decimal x", InkMathReview.review("x=0.25\n4x=").answer == "= 1")
        check("invalid binding", InkBinding.value("x=4=3") == nil)
        check("value is not an equation", InkBinding.evaluate("2x=4","2x+5=") == nil)
        check("no implicit assignment", InkBinding.evaluate("x=","2x+5=") == nil)
        check("equation has its own right side", InkBinding.evaluate("x=2","3x=12=") == nil)
        check("no division by zero", InkBinding.evaluate("x=0","3/x=") == nil)
        var useX = InkReading(choices: ["2x+5="])
        useX.attach(InkReading(choices: ["x=4"], hint: "Check the digits"))
        check("unconfirmed x", answer(useX) == nil)
        useX.attach(InkReading(choices: ["x=2"]))
        check("context retained with problem", answer(useX) == "= 9" && useX.best.hasPrefix("x=2\n"))
        let five = [CGPoint(x:8,y:0),CGPoint(x:2,y:0),CGPoint(x:1,y:5),CGPoint(x:4,y:4),
                    CGPoint(x:7,y:5),CGPoint(x:8,y:7),CGPoint(x:6,y:9),CGPoint(x:2,y:10),CGPoint(x:0,y:9)]
        let topFive = Array(five.prefix(2))
        let bodyFive = Array(five.dropFirst())
        let splitPower = "10,15,11,1 9,15,13,21 25,6,8,12 37,21,13,1 37,26,13,1"
        let multipart = await scan(splitPower, [], paths: [topFive,bodyFive,two])
        check("two stroke base without text OCR", answer(multipart) == "= 25")
        check("reverse paths", answer(await scan(square, [], paths: [Array(two.reversed()),two])) == "= 4")
        check("flattened OCR override", answer(await scan(square, ["52"], paths: [five,two])) == "= 25")
        check("conflicting powers require review", await scan(square, ["5^3"], paths: [five,two]).approved == nil)
        let numericStack = "7,1,11,16 2,21,22,1 7,25,12,15 30,19,10,1 30,24,10,1"
        let line = [CGPoint(x:0,y:0),CGPoint(x:22,y:0)]
        let fractionScan = await scan(numericStack, ["52"], paths: [five,line,two])
        check("fraction bar overrides flat OCR", answer(fractionScan) == "= 2.5")
        let crossover = boxes("3,1,4,65 14,0,2,2 14,7,2,11 22,6,13,13 40,9,14,1 40,15,14,1 5,55,11,17 23,55,12,18 40,61,14,1 40,66,14,1")
        let clusters = SpatialInk.rows(crossover)
        check("descending mark cannot fuse two equations", clusters.count == 2)
        check("preserve dot with stem", clusters.contains { $0.contains(1) && $0.contains(2) })
        let polynomialSource = InkReading(choices: ["y=3x^2+2x+5"])
        var linkedDerivative = request
        linkedDerivative.attach(polynomialSource)
        check("latest page derivative", answer(linkedDerivative) == "= 6x + 2")
        let leftSide = CGRect(x:20,y:10,width:100,height:31)
        check("never cross columns for x", !SpatialInk.nearbyDefinition(leftSide, CGRect(x:245,y:47,width:80,height:27)))
        check("do not reuse remote x", !SpatialInk.nearbyDefinition(leftSide, CGRect(x:21,y:350,width:120,height:23)))
        // Multi-stroke Pencil-like paths, with no help from a text recognizer.
        let handmadeD = [CGPoint(x:9,y:0),CGPoint(x:8,y:8),CGPoint(x:6,y:9),CGPoint(x:2,y:9),
                         CGPoint(x:0,y:7),CGPoint(x:1,y:5),CGPoint(x:5,y:4),CGPoint(x:8,y:5)]
        let handmadeY = [CGPoint(x:3,y:0),CGPoint(x:0,y:3),CGPoint(x:2,y:3),CGPoint(x:6,y:3),
                         CGPoint(x:9,y:0),CGPoint(x:7,y:8),CGPoint(x:4,y:9),CGPoint(x:1,y:9),CGPoint(x:0,y:8)]
        let xA = [CGPoint(x:0,y:0),CGPoint(x:9,y:9)]
        let xB = [CGPoint(x:9,y:0),CGPoint(x:0,y:9)]
        let bar = [CGPoint(x:0,y:0),CGPoint(x:21,y:0)]
        let hook = [CGPoint(x:9,y:1),CGPoint(x:8,y:0),CGPoint(x:6,y:0),CGPoint(x:5,y:1),
                    CGPoint(x:4,y:8),CGPoint(x:3,y:9),CGPoint(x:1,y:9),CGPoint(x:0,y:8)]
        let stackStem = "7,1,11,16 2,21,26,1 4,25,9,15 16,28,10,11 16,28,10,11 "
        let operand = "37,14,13,15 37,14,13,15 53,7,9,10 "
        let trigger = "101,19,10,1 101,24,10,1"
        let stackedOp = await scan(stackStem + operand + trigger, [], paths:[handmadeD,bar,handmadeD,xA,xB,xA,xB,two])
        check("stacked d/dx times x² · " + stackedOp.best, answer(stackedOp) == "= 2x")
        let handwrittenDY = "3,1,10,16 16,4,10,14 2,21,26,1 4,25,9,15 16,28,10,11 16,28,10,11 " + trigger
        var readDY = await scan(handwrittenDY, [], paths:[handmadeD,handmadeY,bar,handmadeD,xA,xB])
        readDY.attach(polynomialSource)
        check("stacked dy/dx context · " + readDY.best, answer(readDY) == "= 6x + 2")
        let handwrittenLine = "1,2,11,21 15,4,12,20 31,0,10,22 45,3,11,18 59,6,12,14 59,6,12,14 " + trigger
        var inline = await scan(handwrittenLine, [], paths:[handmadeD,handmadeY,xB,handmadeD,xA,xB])
        inline.attach(polynomialSource)
        check("linear dy/dx context · " + inline.best, answer(inline) == "= 6x + 2")
        let integrand = "12,1,14,40 " + operand + "70,10,10,19 84,14,12,14 84,14,12,14 " + trigger
        let curves = [hook,xA,xB,two,handmadeD,xA,xB]
        let dotted = "12,1,14,40 " + operand + "65,19,2,2 70,10,10,19 84,14,12,14 84,14,12,14 " + trigger
        let dotPath = [CGPoint(x:65,y:19), CGPoint(x:66,y:20)]
        let dottedRead = await scan(dotted, [], paths:[hook,xA,xB,two,dotPath,handmadeD,xA,xB])
        check("dot before differential", answer(dottedRead) == "= x³/3 + C")
        let readInt = await scan(integrand, [], paths:curves)
        check("handwritten integral · " + readInt.best, answer(readInt) == "= x³/3 + C")
        let backwards = await scan(integrand, ["Sx2dx"], paths:[Array(hook.reversed())] + Array(curves.dropFirst()))
        check("reverse integral sign with OCR error", answer(backwards) == "= x³/3 + C")
        let ambiguous = await scan(integrand, ["∫x^3dx"], paths:curves)
        check("conflicting integrand", ambiguous.approved == nil)
        let straight = [CGPoint(x:1,y:0),CGPoint(x:1,y:9)]
        let plainLine = await scan(integrand, [], paths:[straight] + Array(curves.dropFirst()))
        check("straight stroke is not an integral", !plainLine.best.hasPrefix("∫"))
        var linkedInt = InkReading(choices:["∫y dx="])
        linkedInt.attach(polynomialSource)
        check("integrate preceding function", answer(linkedInt) == "= x³ + x² + 5x + C")
        var prime = InkReading(choices:["f′(x)="])
        prime.attach(InkReading(choices:["f(x)=5x²-3x"]))
        check("prime notation", answer(prime) == "= 10x - 3")
        check("no fabricated function", InkMathReview.review("∫y dx=").answer == nil)
        check("prime alone", InkMathReview.review("y′=").answer == nil)
        check("manual derivative", InkMathReview.review(CalculusAction.differentiate.expression("y=3x²+2x+5")).answer == "= 6x + 2")
        check("manual integral", InkMathReview.review(CalculusAction.integrate.expression("f(x) = 6x²+4")).answer == "= 2x³ + 4x + C")
        check("operator control on expression", InkMathReview.review(CalculusAction.integrate.expression("x=")).answer == "= x²/2 + C")
        check("operator control avoids equation", !CalculusAction.available("2x=4"))
        check("typed calculus aliases", InkMathReview.review("diff(x³)").answer == "= 3x²" && InkMathReview.review("int(2x)").answer == "= x² + C")
        check("zero integral", InkMathReview.review("∫0dx").answer == "= C")
        check("integral is not an equation", InkMathReview.review("∫x=5").answer == nil)
        let tightTrigger = "39,19,10,1 39,24,10,1"
        let dxPair = "4,25,9,15 16,28,10,11 16,28,10,11 "
        let compactDY = "3,1,10,16 16,4,10,14 2,21,26,1 " + dxPair + tightTrigger
        let compactOperator = stackStem + operand + "69,19,10,1 69,24,10,1"
        for scale: CGFloat in [0.65,1,1.5,2] {
            for sample in [compactDY,compactOperator,integrand] {
                let rects = boxes(sample, scale:scale)
                let rows = SpatialInk.rows(rects)
                check("calculus row at \(scale) · \(rows)", rows == [Array(rects.indices)])
            }
        }
        let open4 = [CGPoint(x:1,y:0),CGPoint(x:1,y:5),CGPoint(x:3,y:5),CGPoint(x:8,y:0),CGPoint(x:9,y:9)]
        check("open four", StrokeFeatures.openFour(open4))
        check("reverse open four", StrokeFeatures.openFour(Array(open4.reversed())))
        check("one is not four", !StrokeFeatures.openFour([CGPoint(x:0,y:3),CGPoint(x:5,y:0),CGPoint(x:5,y:9)]))
        let strokeFailures = await PrototypeCheck.strokeChecks()
        check("on-device synthetic strokes · \(strokeFailures)", strokeFailures.isEmpty)
        let noisy = await scan(compactDY, ["??"], [[0,1]:"dy", [3,4,5]:"??"],
                              paths:[[],[],bar,handmadeD,xA,xB])
        check("noisy OCR cannot hide a verified dx", noisy.approved == "dy/dx=")
        var linkedCube = noisy
        linkedCube.attach(InkReading(choices: ["y=3x^3+5x"]))
        check("differentiate cubic from video", answer(linkedCube) == "= 9x² + 5")
        var doubleRead = InkReading(choices: ["6+6="])
        doubleRead.checkDigits(against: "5+5=")
        check("two conflicting digits block insertion", doubleRead.approved == nil && doubleRead.choices.contains("5+5="))
        var flatRead = InkReading(choices: ["5^3="])
        flatRead.checkDigits(against: "53=")
        check("flat agrees with exponent", flatRead.approved == "5^3=")
        flatRead.checkDigits(against: "54=")
        check("flat disagrees with exponent", flatRead.approved == nil)
        let six = [CGPoint(x:8,y:0), CGPoint(x:3,y:1), CGPoint(x:1,y:4), CGPoint(x:0,y:6),
                   CGPoint(x:2,y:9), CGPoint(x:6,y:9), CGPoint(x:9,y:7), CGPoint(x:8,y:5),
                   CGPoint(x:4,y:4), CGPoint(x:1,y:5)]
        check("closed six", StrokeFeatures.fiveOrSix(six) == "6")
        check("reversed six", StrokeFeatures.fiveOrSix(Array(six.reversed())) == "6")
        check("open five", StrokeFeatures.fiveOrSix(five) == "5")
        check("reversed five", StrokeFeatures.fiveOrSix(Array(five.reversed())) == "5")
        check("different genuine answer", InkMathReview.review("6+6=").answer == "= 12")
        let hybrid = await scan(compactDY, ["dydx"], [[0,1]:"dy"], paths:[[],[],bar,handmadeD,xA,xB])
        check("OCR numerator and stroke denominator", hybrid.approved == "dy/dx=")
        let cropped = await scan(integrand, ["Sx2dx"], [[1,2,3]:"x²", [1,2]:"x", [3]:"2"],
                                 paths:[hook,[],[],two,handmadeD,xA,xB])
        check("crop integrand before OCR · " + cropped.best, answer(cropped) == "= x³/3 + C")
        let rawF = [CGPoint(x:9,y:1),CGPoint(x:7,y:0),CGPoint(x:5,y:0),CGPoint(x:4,y:1),CGPoint(x:3,y:9)]
        let foo = "2,3,13,20 1,11,14,1 20,3,6,22 30,7,11,15 30,7,11,15 46,3,6,22 59,11,10,1 59,16,10,1 75,7,11,15 75,7,11,15 88,0,8,10"
        let fScan = await scan(foo, [], paths:[rawF,[CGPoint(x:0,y:4),CGPoint(x:8,y:4)],paren,xA,xB,close,bar,bar,xA,xB,two], suffix:false)
        check("read handwritten f(x) · " + fScan.best, fScan.approved == "f(x)=x^2")
        check("constant derivative", InkMathReview.review(CalculusAction.differentiate.expression("y=7")).answer == "= 0")
        check("reject empty polynomial", InkMathReview.review("∫dx=").answer == nil)
        check("typed integration sign", InkMathReview.review("∫(3x²+2x+5) dx=").answer == "= x³ + x² + 5x + C")
        check("negative coefficient", InkMathReview.review("∫-2x²dx=").answer == "= -2x³/3 + C")
        // P6: late edits, spatial safety, learned model and grammar.
        check("late edit retains equals", SpatialInk.trailingEqualsIndices(boxes("0,0,10,20 36,8,12,1 36,13,12,1 19,0,10,20")) == [1,2])
        check("right-hand side is not an equals suffix", SpatialInk.trailingEqualsIndices(boxes("0,0,10,20 16,8,12,1 16,13,12,1 36,0,10,20")).isEmpty)
        check("lowered digit detected", SpatialInk.lowered(boxes("0,0,15,24 16,22,9,11"),excluding:[]) == [1])
        check("baseline digit not subscript", SpatialInk.lowered(boxes("0,0,15,24 18,1,9,22"),excluding:[]).isEmpty)
        check("unsupported subscript grammar", !InkGrammar.plausible("x_2="))
        check("unclosed parenthesis grammar", !InkGrammar.plausible("(5+5="))
        check("dangling power grammar", !InkGrammar.plausible("5^="))
        check("contextual derivative grammar", InkGrammar.plausible("dy/dx="))
        check("contextual solve grammar", InkGrammar.plausible("y="))
        check("embedded compact model", CompactGlyphNet.shared != nil)
        check("learned geometric proximity", StrokeMerge.probability(CGRect(x:0,y:5,width:14,height:2),CGRect(x:6,y:0,width:2,height:14)) > StrokeMerge.probability(CGRect(x:0,y:5,width:14,height:2),CGRect(x:40,y:0,width:2,height:14)))
        print("\(checks - failures) of \(checks) recognition and layout fixture checks passed.")
        if failures != 0 { exit(1) }
    }
}
