import Foundation

enum Gesture15: String {
    case circle, scratch, underline
    static func detect(_ path:[CGPoint], previous:[CGRect]) -> (Gesture15,[Int])? {
        guard let first = path.first, let last = path.last,path.count >= 4,!previous.isEmpty else { return nil }
        var box = CGRect(origin:first,size:.zero)
        var length:CGFloat = 0, turns = 0, increasing:Bool?, pivot = first.x
        for (p,q) in zip(path,path.dropFirst()) {
            length += hypot(p.x-q.x,p.y-q.y)
            box = box.union(CGRect(origin:q,size:.zero))
            if abs(q.x-pivot) > 16 {
                let right = q.x > pivot
                if let was = increasing,was != right { turns += 1 }
                pivot = q.x; increasing = right
            }
        }
        guard box.width >= 70 else { return nil }
        let inside = previous.indices.filter { box.contains(previous[$0]) }
        if box.height > 36,inside.count >= 2,hypot(last.x-first.x,last.y-first.y) < box.width*0.2,
           length > 1.25*(box.width+box.height), length < 2*(box.width+box.height), turns <= 3 {
            return (.circle,inside)
        }
        if turns >= 4,length > 3.2*box.width,box.height >= 10 {
            let hit = previous.indices.filter { i in
                let b = previous[i]
                return b.width < box.width*1.3 && b.height < box.height*3 &&
                    box.contains(CGPoint(x:b.midX,y:b.midY))
            }
            if !hit.isEmpty { return (.scratch,hit) }
        }
        if length < box.width*1.07,box.height < 6,last.x > first.x {
            let above = previous.indices.filter { i in
                let b = previous[i]
                return b.minX >= box.minX-4 && b.maxX <= box.maxX+4 && box.minY-b.maxY >= 3 && box.minY-b.maxY < 25
            }
            if above.count >= 3, !previous.contains(where:{$0.maxX > box.minX && $0.minX < box.maxX && $0.minY > box.midY && $0.minY < box.maxY+60}) {
                return (.underline,above)
            }
        }
        return nil
    }
}
