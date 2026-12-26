import Foundation
@main struct Consensus13Tests {
 static func main() {
  let glyph = GlyphEvidence(label:"2",ids:[0],source:.cnn,probability:0.82,margin:0.55,corroboration:0.8,compactLabel:"2",compactScore:0.8)
  let candidate = LayoutDecoder.Candidate(text:"2+2",score:0,evidence:[glyph,.mark("+",[1]),.mark("2",[2])],unsupportedLayout:false)
  func test(_ c: LayoutDecoder.Candidate = candidate, _ heads:[String] = ["2+2="], _ shape:String = "2+2=", _ joint:String = "", _ strong:Bool = false, _ separated:Bool = true, _ blocked:Bool = false, _ mode:String = "Balanced", _ strokes:Int = 3) -> Bool {
   ExactConsensus.accepts(c,strokes:strokes,proposed:"2+2=",heads:heads,shape:shape,joint:joint,jointStrong:strong,separated:separated,blocked:blocked,mode:mode)
  }
  precondition(test())
  precondition(test(candidate,["2+2="],"","2+2=",true))
  precondition(!test(candidate,["2+3="]))
  precondition(!test(candidate,["2+2=","2+3="]))
  precondition(!test(candidate,[]))
  precondition(!test(candidate,["2+2="],""))
  precondition(!test(candidate,["2+2="],"","2+2=",false))
  precondition(!test(candidate,["2+2="],"2+2=","",false,false))
  precondition(!test(candidate,["2+2="],"2+2=","",false,true,true))
  precondition(!test(candidate,["2+2="],"2+2=","",false,true,false,"Precise"))
  precondition(!test(candidate,["2+2="],"2+2=","",false,true,false,"Balanced",4))
  var bad = candidate; bad.needsReview = true; precondition(!test(bad))
  print("12 P13 consensus checks passed")
 }
}
