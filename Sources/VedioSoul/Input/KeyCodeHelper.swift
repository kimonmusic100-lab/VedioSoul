import Carbon.HIToolbox
import Cocoa

enum KeyCodeHelper {
  private static let virtualKeyNames: [UInt16: String] = [
    UInt16(kVK_Space): "SPACE",
    UInt16(kVK_Return): "ENTER",
    UInt16(kVK_ANSI_KeypadEnter): "KP_ENTER",
    UInt16(kVK_Tab): "TAB",
    UInt16(kVK_Delete): "BS",
    UInt16(kVK_Escape): "ESC",
    UInt16(kVK_ForwardDelete): "DEL",
    UInt16(kVK_LeftArrow): "LEFT",
    UInt16(kVK_RightArrow): "RIGHT",
    UInt16(kVK_DownArrow): "DOWN",
    UInt16(kVK_UpArrow): "UP",
    UInt16(kVK_Home): "HOME",
    UInt16(kVK_End): "END",
    UInt16(kVK_PageUp): "PGUP",
    UInt16(kVK_PageDown): "PGDWN",
    UInt16(kVK_F1): "F1",
    UInt16(kVK_F2): "F2",
    UInt16(kVK_F3): "F3",
    UInt16(kVK_F4): "F4",
    UInt16(kVK_F5): "F5",
    UInt16(kVK_F6): "F6",
    UInt16(kVK_F7): "F7",
    UInt16(kVK_F8): "F8",
    UInt16(kVK_F9): "F9",
    UInt16(kVK_F10): "F10",
    UInt16(kVK_F11): "F11",
    UInt16(kVK_F12): "F12"
  ]

  private static let symbolCharacters = CharacterSet.punctuationCharacters.union(.symbols)

  private static let displaySymbols: [String: String] = [
    "SPACE": "Space",
    "LEFT": "←",
    "RIGHT": "→",
    "UP": "↑",
    "DOWN": "↓",
    "ESC": "Esc",
    "BS": "⌫",
    "DEL": "⌦",
    "ENTER": "↩",
    "KP_ENTER": "↩",
    "TAB": "⇥",
    "PGUP": "PgUp",
    "PGDWN": "PgDn"
  ]

  static func keyString(from event: NSEvent) -> String? {
    let modifiers = event.modifierFlags
    guard let keyToken = resolveBaseKey(for: event), !keyToken.isEmpty else {
      return nil
    }

    var components: [String] = []
    if modifiers.contains(.control) { components.append("Ctrl") }
    if modifiers.contains(.option) { components.append("Alt") }
    if modifiers.contains(.shift), !isSingleSymbolCharacter(keyToken) {
      components.append("Shift")
    }
    if modifiers.contains(.command) { components.append("Meta") }
    components.append(keyToken)

    return components.joined(separator: "+")
  }

  static func displayLabel(for key: String) -> String {
    let tokens = key.split(separator: "+", omittingEmptySubsequences: false).map(String.init)
    guard let keyToken = tokens.last, !tokens.isEmpty else { return key }

    let modGlyphs = tokens.dropLast().map { token -> String in
      switch token.lowercased() {
      case "ctrl": return "⌃"
      case "alt": return "⌥"
      case "shift": return "⇧"
      case "meta": return "⌘"
      default: return token
      }
    }

    let formattedKey = displaySymbols[keyToken.uppercased()]
      ?? (keyToken.count == 1 ? keyToken.uppercased() : keyToken)

    return modGlyphs.joined() + formattedKey
  }

  private static func resolveBaseKey(for event: NSEvent) -> String? {
    if let mapped = virtualKeyNames[event.keyCode] {
      return mapped
    }
    guard let rawChars = event.charactersIgnoringModifiers,
          let firstScalar = rawChars.unicodeScalars.first,
          firstScalar.value < 0xF700 else {
      return nil
    }
    return rawChars.lowercased()
  }

  private static func isSingleSymbolCharacter(_ token: String) -> Bool {
    guard token.unicodeScalars.count == 1, let scalar = token.unicodeScalars.first else {
      return false
    }
    return symbolCharacters.contains(scalar)
  }
}
