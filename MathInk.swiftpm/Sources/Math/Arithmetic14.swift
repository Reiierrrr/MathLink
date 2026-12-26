import Foundation

/// Optional arithmetic pass. Recognize only a complete, unambiguous partition
/// of the physical ink. Unsupported layouts go to the full expression reader.
struct Arithmetic14 {
    let boxes: [CGRect]
    let paths: [[CGPoint]]
    typealias IDs = [Int]
    func frame(_ ids: IDs) -> CGRect {
        ids.reduce(CGRect.null) { $0.union(boxes[$1]) }
    }
    func straight(_ i: Int, horizontal: Bool) -> Bool {
        let box = boxes[i]
        let length = horizontal ? box.width : box.height
        let thickness = horizontal ? box.height : box.width
        guard length >= 4, length > thickness*3, let p = paths[i].first,
              let q = paths[i].last else { return false }
        return hypot(q.x-p.x,q.y-p.y) >= 0.72*length
    }
    struct Term {
        let text: String
        let score: Float
        let similarity: Float
        var conflict = false
        func join(_ rhs: Term, _ op: String) -> Term {
            let label = op == "/" ? "("+text+")/("+rhs.text+")" : text+op+rhs.text
            return Term(text:label,score:min(score,rhs.score),similarity:min(similarity,rhs.similarity),conflict:conflict || rhs.conflict)
        }
    }
    func digit(_ ids: IDs) -> Term? {
        guard !ids.isEmpty, ids.count <= 5 else { return nil }
        let b = frame(ids)
        guard b.height >= 4, b.width < b.height*1.6 else { return nil }
        let order = ids.sorted { boxes[$0].minX < boxes[$1].minX }
        var edge = boxes[order[0]].maxX
        for i in order.dropFirst() {
            if boxes[i].minX > edge+0.07*b.height { return nil }
            edge = max(edge,boxes[i].maxX)
        }
        let ink = ids.sorted().map { paths[$0] }
        guard let prediction = Digit14.shared?.predict(ink) else { return nil }
        // Consult the older, broader glyph reader for close decisions.
        // Its classes include letters and operators that the SVM cannot see.
        if prediction.margin < 0.2 || prediction.similarity < 0.55 {
            guard let other = Glyph7.shared?.classify(ink).first,
                  String(other.token) == prediction.digit else { return nil }
        }
        let conflict = !UserDefaults.standard.bool(forKey:"mathlink.skipVerifier17") && Visual17.shared?.conflict(ink,prediction.digit) == true
        return Term(text:prediction.digit,score:prediction.margin,similarity:prediction.similarity,conflict:conflict)
    }
    func parse(_ ids: IDs, depth: Int) -> Term? {
        guard depth < 6, !ids.isEmpty, !Task.isCancelled else { return nil }
        let bars = ids.filter { straight($0,horizontal:true) }
        // An isolated crossing with complete operands on both sides.
        for i in bars {
            let h = boxes[i]
            for j in ids where j != i && straight(j,horizontal:false) {
                let v = boxes[j]
                guard abs(h.midX-v.midX)<h.width*0.32, abs(h.midY-v.midY)<v.height*0.32,
                      v.height > h.width*0.5, v.height < h.width*2 else { continue }
                let left = ids.filter { boxes[$0].maxX < h.minX }
                let right = ids.filter { boxes[$0].minX > h.maxX }
                guard !left.isEmpty, !right.isEmpty, left.count+right.count+2 == ids.count,
                      frame(left).minY < h.midY, frame(left).maxY > h.midY,
                      frame(right).minY < h.midY, frame(right).maxY > h.midY else { continue }
                guard let a = parse(left,depth:depth+1), let b = parse(right,depth:depth+1) else { return nil }
                return a.join(b,"+")
            }
        }
        for i in bars {
            let h = boxes[i]
            let top = ids.filter { boxes[$0].maxY < h.midY }
            let bottom = ids.filter { boxes[$0].minY > h.midY }
            guard !top.isEmpty, !bottom.isEmpty, top.count+bottom.count+1 == ids.count else { continue }
            let up = frame(top), down = frame(bottom)
            guard max(up.width,down.width)<h.width*1.15,
                  abs(up.midX-h.midX)<h.width*0.34, abs(down.midX-h.midX)<h.width*0.34,
                  max(h.midY-up.midY,down.midY-h.midY)<h.width*1.2,
                  let a = digit(top), let b = digit(bottom), b.text != "0" else { continue }
            return a.join(b,"/")
        }
        if ids.count > 1 {
            let order = ids.sorted { boxes[$0].midX < boxes[$1].midX }
            for k in 1..<ids.count {
                let base = Array(order.prefix(k)), power = Array(order.dropFirst(k))
                let a = frame(base), b = frame(power)
                guard b.minX >= a.maxX-0.04*a.height, b.minX-a.maxX < a.height*0.9,
                      b.height <= 0.78*a.height, b.midY < a.minY+0.18*a.height,
                      b.maxY < a.midY, b.minY > a.minY-a.height,
                      let x = digit(base), let y = digit(power) else { continue }
                return x.join(y,"^")
            }
        }
        return depth > 0 ? digit(ids) : nil
    }
    func read(_ whole: InkSample) -> InkReading? {
        guard let t = parse(Array(paths.indices),depth:0), t.similarity > 0.32,
              t.score > 0.015, !Task.isCancelled else { return nil }
        let label = t.text+"="
        let heads = whole.heads.map { InkCandidates.preferred($0) }
        for h in heads {
            let s = h.last == "=" ? String(h.dropLast()) : h
            if s == t.text || s == t.text.replacingOccurrences(of:"^",with:"") { continue }
            // In Auto, strong direct stroke evidence can outrank an OCR digit
            // substitution. Disagreement over operators still requires review.
            guard t.score > 0.1, s.count == t.text.count,
                  zip(s,t.text).allSatisfy({ $0 == $1 || ($0.isNumber && $1.isNumber) }) else { return nil }
        }
        guard InkGrammar.plausible(label), InkMathReview.review(label).answer != nil else { return nil }
        var result = InkReading(choices:[label],log:[String(format:"Auto · digit margin %.3f · similarity %.3f",t.score,t.similarity)])
        for h in heads where !h.isEmpty {
            let alt = h.hasSuffix("=") ? h : h+"="
            if !result.choices.contains(alt) { result.choices.append(alt) }
        }
        if t.conflict {
            result.block(.uncertain)
            result.log.append("Visual17 disagrees with the trajectory reader. Review the digits.")
        }
        return result
    }
}
