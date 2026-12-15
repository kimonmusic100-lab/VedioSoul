import Foundation

struct ChapterItem: Identifiable, Equatable {
  let id: Int
  let index: Int
  let title: String
  let time: Double

  init?(index: Int, node: MPVNodeValue) {
    guard let map = node.mapValue,
          let time = map["time"]?.doubleValue else {
      return nil
    }
    self.id = index
    self.index = index
    self.time = max(0, time)
    let rawTitle = map["title"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
    self.title = (rawTitle?.isEmpty == false) ? rawTitle! : "第 \(index + 1) 章"
  }
}
