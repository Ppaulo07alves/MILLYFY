import Foundation

/// A JSON answer read by name: whatever is missing is simply empty, so a page
/// YouTube changed loses a row and not the screen.
@dynamicMemberLookup
struct J {
    let raw: Any?
    init(_ raw: Any?) { self.raw = raw }

    subscript(dynamicMember key: String) -> J { self[key] }
    subscript(key: String) -> J { J((raw as? [String: Any])?[key]) }
    subscript(index: Int) -> J {
        guard let list = raw as? [Any], list.indices.contains(index) else { return J(nil) }
        return J(list[index])
    }

    var string: String? { raw as? String }
    var list: [J] { (raw as? [Any])?.map(J.init) ?? [] }
    var exists: Bool { raw != nil }
    /// The text of a `runs` or `simpleText` node.
    var text: String { self["runs"].list.isEmpty ? (self["simpleText"].string ?? "") : self["runs"].list.compactMap { $0["text"].string }.joined() }

    /// Every value under `key`, at any depth, in the page's order where it matters.
    func find(_ key: String) -> [J] {
        var found: [J] = []
        func walk(_ node: Any?) {
            if let object = node as? [String: Any] {
                if let hit = object[key] { found.append(J(hit)) }
                for (_, value) in object where value is [String: Any] || value is [Any] { walk(value) }
            } else if let list = node as? [Any] {
                list.forEach(walk)
            }
        }
        walk(raw)
        return found
    }
    func first(_ key: String) -> J { find(key).first ?? J(nil) }
}
