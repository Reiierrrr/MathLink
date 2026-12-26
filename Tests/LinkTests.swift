import Foundation
@main struct Links {
 static func main() {
    var graph = Plot16(seed:"y=x")
    graph.linked = true
    let note = graph.note()!
    precondition(note.plot("y = x^2")?.sources.first == "y=x^2")
    precondition(note.plot("2x=5\nx=2.5")?.sources.first == "y=x")
    precondition(note.plot("y=1/")?.sources.first == "y=x")
    print("3 saved-equation link checks passed")
 }
}
