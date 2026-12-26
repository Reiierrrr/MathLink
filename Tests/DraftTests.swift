import Foundation

@main struct DraftTests {
    static func main() {
        var conflict = InkReading(choices:["5+5=", "6+6=", "5+5=", "+5=", "1/0="])
        conflict.block(.disagreement("5+5=", "6+6="))
        let before = AutoDecision.evaluate(conflict)
        let choices = AnswerDraft.choices(for:conflict,mode:"Balanced")
        precondition(choices.map { $0.expression } == ["5+5=","6+6="])
        precondition(choices.map { $0.value } == ["= 10","= 12"])
        precondition(before == AutoDecision.evaluate(conflict) && conflict.approved == nil)
        precondition(AnswerDraft.choices(for:conflict,mode:"Precise").isEmpty)
        precondition(AnswerDraft.choices(for:conflict,mode:"Fluid") == choices)
        conflict.block(.subscriptInk)
        precondition(AnswerDraft.choices(for:conflict,mode:"Balanced").isEmpty)
        for text in ["", "1+", "1+=", "x=5", "2=3=", "2^=", "y=3x+5\ny=", "1/0="] {
            let scan = InkReading(choices:[text], hint:"Unsure")
            precondition(AnswerDraft.choices(for:scan,mode:"Balanced").isEmpty, text)
        }
        let top = choices[0]
        precondition(top.digitOffsets == [0,2])
        precondition(top.marking(2) == "5+□=")
        precondition(top.changing(2,to:7)?.value == "= 12")
        precondition(top.changing(2,to:7)?.expression == "5+7=")
        precondition(top.changing(1,to:5) == nil && top.changing(0,to:12) == nil)
        precondition(top.changing(-1,to:0) == nil)
        let ratio = AnswerDraft.choices(for:InkReading(choices:["(3)/(2)="],hint:"Unsure"),mode:"Balanced").first!
        precondition(ratio.changing(5,to:0) == nil)
        precondition(ratio.changing(5,to:3)?.value == "= 1")
        let trusted = InkReading(choices:["5+5="])
        precondition(AnswerDraft.choices(for:trusted,mode:"Balanced").isEmpty)
        print("PASS draft alternatives, results, conflicts, invalid expressions, approval isolation and modes")
    }
}
