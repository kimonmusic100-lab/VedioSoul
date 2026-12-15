import Foundation

enum DirectoryScanner {
  enum MediaCategory {
    case video
    case audio
  }

  static let videoExtensions: Set<String> = [
    "mp4", "m4v", "mkv", "mov", "avi", "webm", "flv",
    "ts", "m2ts", "mts", "wmv", "mpg", "mpeg", "rmvb",
    "rm", "3gp", "ogv", "vob", "mxf"
  ]

  static let audioExtensions: Set<String> = [
    "mp3", "m4a", "flac", "wav", "aac", "ogg", "opus",
    "wma", "aiff", "aif", "alac", "ape", "dsf"
  ]

  static let subtitleExtensions: Set<String> = [
    "srt", "ass", "ssa", "vtt", "sub", "idx", "sup", "lrc", "smi"
  ]

  private static let subtitleSubfolders: Set<String> = [
    "subs", "sub", "subtitles"
  ]

  private static let ignoredResolutionNumbers: Set<Int> = [264, 265, 480, 720]

  private static let shallowScanOptions: FileManager.DirectoryEnumerationOptions = [
    .skipsHiddenFiles,
    .skipsPackageDescendants,
    .skipsSubdirectoryDescendants
  ]

  static func category(for url: URL) -> MediaCategory? {
    let ext = url.pathExtension.lowercased()
    if videoExtensions.contains(ext) { return .video }
    if audioExtensions.contains(ext) { return .audio }
    return nil
  }

  static func isSubtitleURL(_ url: URL) -> Bool {
    subtitleExtensions.contains(url.pathExtension.lowercased())
  }

  static func expandURLs(_ urls: [URL]) -> [URL] {
    var expanded: [URL] = []
    for url in urls {
      guard url.isFileURL && isFolder(url) else {
        expanded.append(url)
        continue
      }
      let mediaFiles = shallowFiles(in: url)
        .filter { category(for: $0) != nil }
        .sorted(by: naturalNameOrder)
      expanded.append(contentsOf: mediaFiles)
    }
    return expanded
  }

  static func siblingFiles(for fileURL: URL) -> (before: [String], after: [String]) {
    guard fileURL.isFileURL, let targetCategory = category(for: fileURL) else {
      return ([], [])
    }

    let parentFolder = fileURL.deletingLastPathComponent()
    let matchingFiles = shallowFiles(in: parentFolder)
      .filter { category(for: $0) == targetCategory }
      .sorted(by: naturalNameOrder)

    let targetStdPath = fileURL.standardizedFileURL.path
    let targetFilename = fileURL.lastPathComponent
    guard let matchIndex = matchingFiles.firstIndex(where: { $0.standardizedFileURL.path == targetStdPath })
            ?? matchingFiles.firstIndex(where: { $0.lastPathComponent == targetFilename }) else {
      return ([], [])
    }

    let preceding = matchingFiles[..<matchIndex].map(\.path)
    let following = matchingFiles[matchingFiles.index(after: matchIndex)...].map(\.path)
    return (preceding, following)
  }

  static func matchingExternalSubtitles(for videoURL: URL) -> [String] {
    guard videoURL.isFileURL else { return [] }
    let parentFolder = videoURL.deletingLastPathComponent()
    let entries = shallowEntries(in: parentFolder)

    var candidates = entries.filter { !isFolder($0) && isSubtitleURL($0) }
    for subfolder in entries where isFolder(subfolder) && subtitleSubfolders.contains(subfolder.lastPathComponent.lowercased()) {
      candidates.append(contentsOf: shallowFiles(in: subfolder).filter { isSubtitleURL($0) })
    }

    guard !candidates.isEmpty else { return [] }

    let videoStem = videoURL.deletingPathExtension().lastPathComponent
    let lowerVideoStem = videoStem.lowercased()
    let videoEpisode = extractEpisodeNumber(from: videoStem)

    return candidates
      .filter { subURL in
        let subStem = subURL.deletingPathExtension().lastPathComponent
        if subStem.lowercased().hasPrefix(lowerVideoStem) {
          return true
        }
        if let videoEpisode, let subEpisode = extractEpisodeNumber(from: subStem) {
          return videoEpisode == subEpisode
        }
        return false
      }
      .sorted(by: naturalNameOrder)
      .map(\.path)
  }

  static func extractEpisodeNumber(from stem: String) -> Int? {
    let rawPatterns = [
      #"(?i)S\d{1,2}\s*E(\d{1,3})"#,
      #"(?i)(?:EP?|Episode)[\s._-]*(\d{1,3})(?!\d)"#,
      #"第\s*(\d{1,3})\s*[集话話回]"#,
      #"[\[\(\s._-](\d{1,3})(?:[\]\)\s._-]|$)"#
    ]

    for rawPattern in rawPatterns {
      guard let regex = try? Regex(rawPattern),
            let match = stem.firstMatch(of: regex),
            match.output.count > 1,
            let digits = match.output[1].substring,
            let episode = Int(digits),
            episode > 0,
            !ignoredResolutionNumbers.contains(episode) else {
        continue
      }
      return episode
    }
    return nil
  }

  private static func shallowEntries(in directory: URL) -> [URL] {
    (try? FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: shallowScanOptions
    )) ?? []
  }

  private static func shallowFiles(in directory: URL) -> [URL] {
    shallowEntries(in: directory).filter { !isFolder($0) }
  }

  private static func isFolder(_ url: URL) -> Bool {
    (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
  }

  private static func naturalNameOrder(_ lhs: URL, _ rhs: URL) -> Bool {
    lhs.lastPathComponent.localizedStandardCompare(rhs.lastPathComponent) == .orderedAscending
  }
}
