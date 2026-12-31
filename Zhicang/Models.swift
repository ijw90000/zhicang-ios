import Foundation
enum JSONValue: Codable, Equatable {
  case null, bool(Bool), num(Double), str(String), arr([JSONValue]), obj([String:JSONValue])
  init(from d: Decoder) throws {
    let c = try d.singleValueContainer()
    if c.decodeNil() { self = .null }
    else if let v = try? c.decode(Bool.self) { self = .bool(v) }
    else if let v = try? c.decode(Double.self) { self = .num(v) }
    else if let v = try? c.decode(String.self) { self = .str(v) }
    else if let v = try? c.decode([JSONValue].self) { self = .arr(v) }
    else { self = .obj(try c.decode([String:JSONValue].self)) }
  }
  func encode(to e: Encoder) throws {
    var c = e.singleValueContainer()
    switch self {
    case .null: try c.encodeNil()
    case .bool(let v): try c.encode(v)
    case .num(let v): try c.encode(v)
    case .str(let v): try c.encode(v)
    case .arr(let v): try c.encode(v)
    case .obj(let v): try c.encode(v)
    }
  }
  var s: String { if case .str(let v)=self { return v }; return "" }
  var n: Double { if case .num(let v)=self { return v }; if case .str(let v)=self { return Double(v) ?? 0 }; return 0 }
  var o: [String:JSONValue] { if case .obj(let v)=self { return v }; return [:] }
  var a: [JSONValue] { if case .arr(let v)=self { return v }; return [] }
  func stable() -> String {
    switch self {
    case .null: return "null"
    case .bool(let v): return v ? "true" : "false"
    case .num(let v):
      if v == v.rounded() && abs(v) < 1e15 { return String(Int64(v)) }
      return String(v)
    case .str(let v):
      let d = try! JSONSerialization.data(withJSONObject: [v])
      let t = String(data: d, encoding: .utf8)!
      return String(t.dropFirst().dropLast())
    case .arr(let v): return "[" + v.map{$0.stable()}.joined(separator:",") + "]"
    case .obj(let v): return "{" + v.keys.sorted().map{ JSONValue.str($0).stable() + ":" + v[$0]!.stable() }.joined(separator:",") + "}"
    }
  }
  func djb2() -> String {
    var h: UInt32 = 5381
    for u in stable().utf16 { h = ((h << 5) &+ h) &+ UInt32(u) }
    return String(h, radix: 16)
  }
}
typealias Row = [String:JSONValue]
func fmtQ(_ v: Double) -> String {
  guard v.isFinite else { return "0" }
  if v == v.rounded() && abs(v) < 9e15 { return String(Int64(v)) }
  var t = String(format: "%.3f", v)
  while t.hasSuffix("0") { t.removeLast() }
  if t.hasSuffix(".") { t.removeLast() }
  return t
}
func fmtDate(_ ms: Double) -> String {
  guard ms > 0 else { return "" }
  let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
  return f.string(from: Date(timeIntervalSince1970: ms/1000))
}
