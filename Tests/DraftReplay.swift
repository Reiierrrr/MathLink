import Foundation

/// Strict joint scoring. Identical answers for different transcripts fail.
@main struct DraftReplay {
    struct Sample: Decodable {
        let kind: String
        let label: String
        let paths: [[[Double]]]
        let heads: [String]
    }
    static func main() async throws {
        for file in CommandLine.arguments.dropFirst() {
            let data = try Data(contentsOf:URL(fileURLWithPath:file))
            let samples = try JSONDecoder().decode([Sample].self,from:data)
            var automatic = 0, previews = 0, first = 0, offered = 0, corrections = 0, wrongAuto = 0
            var inline = 0, twice = 0
            var counts = [String:[Int]]()
            for s in samples {
                let p = s.paths.map { $0.map { CGPoint(x:$0[0],y:$0[1]) } }
                let b = p.map { $0.reduce(CGRect.null) { $0.union(CGRect(x:$1.x-0.5,y:$1.y-0.5,width:1,height:1)) } }
                let reading = await InkRecognition(boxes:b,paths:p,trailingEquals:true).read { ids in
                    InkSample(heads:ids.count == p.count ? s.heads : [])
                }
                let exact = reading.best == s.label
                var row = [1,exact ? 1:0,0,0,0,0]
                switch AutoDecision.evaluate(reading) {
                case .review:
                    row[4] = 1
                    let drafts = AnswerDraft.choices(for:reading,mode:"Balanced")
                    precondition(AnswerDraft.choices(for:reading,mode:"Precise").isEmpty)
                    if drafts.isEmpty {
                        corrections += 1
                        print("Full review",s.kind,s.label,reading.best,reading.choices.prefix(3),reading.hint ?? "")
                    } else {
                        previews += 1
                        if drafts.first?.expression == s.label { first += 1 }
                        if drafts.contains(where:{ $0.expression == s.label }) { offered += 1 }
                        else {
                            // Simulate a person who knows the intended line using
                            // the same digit menu as the app. No reference text is
                            // available to recognition or draft generation.
                            var edits = 99
                            let target = Array(s.label)
                            for draft in drafts where draft.expression.count == target.count {
                                let original = Array(draft.expression)
                                var updated = draft
                                var steps = 0
                                for index in draft.digitOffsets where original[index] != target[index] {
                                    guard let d = target[index].wholeNumberValue,
                                          let next = updated.changing(index,to:d) else { break }
                                    updated = next
                                    steps += 1
                                }
                                if updated.expression == s.label && updated.value == InkMathReview.review(s.label).answer {
                                    edits = min(edits,steps)
                                }
                            }
                            if edits == 1 { inline += 1 }
                            else if edits == 2 { twice += 1 }
                            else { print("Needs full edit", s.kind, s.label, drafts[0].expression) }
                        }
                    }
                case .answer(_,let answer):
                    let same = InkMathReview.review(s.label).answer == answer
                    row[exact && same ? 2 : 3] = 1
                    if same && !exact { row[5] = 1 }
                    if exact && same { automatic += 1 } else { wrongAuto += 1 }
                    precondition(AnswerDraft.choices(for:reading,mode:"Balanced").isEmpty)
                }
                for name in [s.kind,"TOTAL"] {
                    let old = counts[name] ?? Array(repeating:0,count:6)
                    counts[name] = zip(old,row).map(+)
                }
            }
            precondition(automatic + wrongAuto + previews + corrections == samples.count)
            print("DRAFT",samples.count,"correct automatic",automatic,"wrong automatic",wrongAuto,"previews",previews,"first exact",first,"exact offered",offered,"one digit",inline,"two digits",twice,"no draft",corrections,"total requiring full editor",corrections+previews-offered-inline-twice)
            print(file,"[N, exact, exact auto, wrong auto, reviews, wrong transcript with same value]")
            for key in counts.keys.sorted() { print(key,counts[key]!) }
        }
    }
}
