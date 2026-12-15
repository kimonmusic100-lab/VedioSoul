import CMPV
import Foundation

enum MPVNodeValue: Equatable {
  case none
  case string(String)
  case flag(Bool)
  case int64(Int64)
  case double(Double)
  case array([MPVNodeValue])
  case map([String: MPVNodeValue])

  var stringValue: String? {
    guard case .string(let value) = self else { return nil }
    return value
  }

  var boolValue: Bool? {
    switch self {
    case .flag(let value):
      return value
    case .int64(let value):
      return value != 0
    default:
      return nil
    }
  }

  var intValue: Int? {
    guard case .int64(let value) = self else { return nil }
    return Int(value)
  }

  var doubleValue: Double? {
    switch self {
    case .double(let value):
      return value
    case .int64(let value):
      return Double(value)
    default:
      return nil
    }
  }

  var arrayValue: [MPVNodeValue]? {
    guard case .array(let items) = self else { return nil }
    return items
  }

  var mapValue: [String: MPVNodeValue]? {
    guard case .map(let entries) = self else { return nil }
    return entries
  }

  static func from(_ node: mpv_node) -> MPVNodeValue {
    switch node.format {
    case MPV_FORMAT_STRING:
      guard let ptr = node.u.string else { return .none }
      return .string(String(cString: ptr))

    case MPV_FORMAT_FLAG:
      return .flag(node.u.flag != 0)

    case MPV_FORMAT_INT64:
      return .int64(node.u.int64)

    case MPV_FORMAT_DOUBLE:
      return .double(node.u.double_)

    case MPV_FORMAT_NODE_ARRAY:
      guard let listPtr = node.u.list else { return .array([]) }
      let count = Int(listPtr.pointee.num)
      guard count > 0, let valuesPtr = listPtr.pointee.values else { return .array([]) }
      let buffer = UnsafeBufferPointer(start: valuesPtr, count: count)
      return .array(buffer.map { from($0) })

    case MPV_FORMAT_NODE_MAP:
      guard let listPtr = node.u.list else { return .map([:]) }
      let count = Int(listPtr.pointee.num)
      guard count > 0, let keysPtr = listPtr.pointee.keys, let valuesPtr = listPtr.pointee.values else {
        return .map([:])
      }
      let keys = UnsafeBufferPointer(start: keysPtr, count: count)
      let values = UnsafeBufferPointer(start: valuesPtr, count: count)
      var result: [String: MPVNodeValue] = [:]
      result.reserveCapacity(count)
      for idx in 0..<count {
        guard let cKey = keys[idx] else { continue }
        result[String(cString: cKey)] = from(values[idx])
      }
      return .map(result)

    default:
      return .none
    }
  }
}
