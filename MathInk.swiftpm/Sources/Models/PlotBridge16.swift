import Foundation
extension Plot16 {
    mutating func follow(_ text:String?) {
        guard linked,let text,!text.isEmpty else { return }
        let sanitized = text.replacingOccurrences(of:" ",with:"")
        guard sanitized.components(separatedBy:"\n").contains(where: { $0.hasPrefix("y=") || $0.hasPrefix("f(x)=") }) else { return }
        let updated = Plot16(seed:sanitized)
        guard (try? updated.curves())?.isEmpty == false else { return }
        sources[0] = updated.sources[0]; definitions = updated.definitions
    }
}

extension Plot16 {
    func note(id:UUID = UUID()) -> MathNote? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return MathNote(id:id,problem:caption,value:linked ? "Linked graph" : "Interactive graph",graph16:data)
    }
}

extension MathNote {
    func plot(_ transcript:String?) -> Plot16? {
        guard var item = Plot16.read(graph16) else { return nil }
        item.follow(transcript)
        return item
    }
}
