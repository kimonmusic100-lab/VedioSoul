import SwiftUI

struct PluginFeedHeaderBar: View {
  let header: PluginFeedHeader
  let plugin: InstalledPlugin
  let runningActionKey: String?
  let onAction: (PluginAction) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if plugin.manifest.compactBackButton != true, let back = header.backAction {
        let backKey = "\(plugin.id)::channel::\(back.id)"
        let isBackLoading = runningActionKey == backKey
        PluginPillButton(
          icon: back.icon ?? "chevron.left",
          title: back.title,
          isLoading: isBackLoading,
          disabled: runningActionKey != nil && !isBackLoading
        ) {
          onAction(back)
        }
      }

      HStack(alignment: .center, spacing: 16) {
        if let artworkURL = header.parsedArtworkURL {
          PluginImageView(url: artworkURL)
            .frame(width: 76, height: 76)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Theme.shadowColor, radius: 10, y: 4)
        }

        VStack(alignment: .leading, spacing: 4) {
          Text(header.title)
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(Theme.primaryText)
            .lineLimit(2)

          if let subtitle = header.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines),
             !subtitle.isEmpty {
            Text(subtitle)
              .font(.system(size: 13))
              .foregroundStyle(Theme.secondaryText)
              .lineLimit(1)
          }
        }

        Spacer(minLength: 16)

        if let primary = header.primaryAction {
          let actionKey = "\(plugin.id)::channel::\(primary.id)"
          let isRunning = runningActionKey == actionKey
          if header.primaryActionProminent == true {
            EnergyPrimaryButton(
              title: primary.title,
              icon: primary.icon,
              isLoading: isRunning,
              disabled: runningActionKey != nil && !isRunning
            ) {
              onAction(primary)
            }
          } else {
            PluginPillButton(
              icon: primary.icon,
              title: primary.title,
              isLoading: isRunning,
              disabled: runningActionKey != nil && !isRunning
            ) {
              onAction(primary)
            }
          }
        }
      }
    }
    .padding(.bottom, 4)
  }
}

struct LayoutSegmentButton: View {
  let icon: String
  let helpText: String
  let active: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let shape = Capsule(style: .continuous)
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 11.5, weight: active ? .semibold : .regular))
        .foregroundStyle(active ? Theme.accent : (isHovered ? Theme.brightText : Theme.primaryText))
        .frame(width: 26, height: 22)
        .background(
          shape.fill(active ? Theme.energyContainer : (isHovered ? Theme.pillHoverBg.opacity(0.6) : Color.clear))
        )
        .contentShape(shape)
        .animation(.easeOut(duration: 0.12), value: active)
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}

struct StageStatusLightButton: View {
  let isActive: Bool
  var isLoading: Bool = false
  var disabled: Bool = false
  let helpText: String
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let dotColor = isActive ? Theme.energyMint : Theme.statusInactive
    Button(action: action) {
      Group {
        if isLoading {
          ProgressView().controlSize(.mini)
        } else {
          ZStack {
            if isActive {
              Circle()
                .fill(dotColor.opacity(0.26))
                .frame(width: 16, height: 16)
            }
            Circle()
              .fill(dotColor)
              .frame(width: 9, height: 9)
              .shadow(color: dotColor.opacity(isActive ? 0.80 : 0.45), radius: isHovered ? 6 : (isActive ? 5 : 3))
          }
        }
      }
      .frame(width: 28, height: 28)
      .energySurface(Circle(), style: .floating)
      .background(Circle().fill(isHovered && !disabled ? Theme.pillHoverBg : Color.clear))
      .overlay(
        Circle()
          .stroke(isHovered && !disabled ? Theme.surfaceBorderStrong : Theme.surfaceBorder, lineWidth: 1)
      )
      .contentShape(Circle())
      .animation(.easeOut(duration: 0.14), value: isHovered)
      .animation(.easeInOut(duration: 0.2), value: isActive)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isLoading)
    .pointerCursor(!disabled && !isLoading)
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}

struct MinimalHomeIconShape: Shape {
  func path(in rect: CGRect) -> Path {
    let w = rect.width
    let h = rect.height
    var path = Path()
    // Minimal symmetric gable roofline + open rounded U-frame underneath.
    path.move(to: CGPoint(x: w * 0.14, y: h * 0.45))
    path.addLine(to: CGPoint(x: w * 0.50, y: h * 0.14))
    path.addLine(to: CGPoint(x: w * 0.86, y: h * 0.45))
    path.addLine(to: CGPoint(x: w * 0.86, y: h * 0.78))
    path.addQuadCurve(
      to: CGPoint(x: w * 0.74, y: h * 0.90),
      control: CGPoint(x: w * 0.86, y: h * 0.90)
    )
    path.addLine(to: CGPoint(x: w * 0.26, y: h * 0.90))
    path.addQuadCurve(
      to: CGPoint(x: w * 0.14, y: h * 0.78),
      control: CGPoint(x: w * 0.14, y: h * 0.90)
    )
    path.closeSubpath()
    return path
  }
}

struct PluginPillButton: View {
  enum Style { case plain, floating }
  let icon: String?
  let title: String
  var style: Style = .plain
  var isLoading: Bool = false
  var disabled: Bool = false
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let capsule = Capsule(style: .continuous)
    Button(action: action) {
      HStack(spacing: style == .plain ? 6 : 5) {
        if isLoading {
          ProgressView().controlSize(.mini)
        } else if let icon, !icon.isEmpty {
          Image(systemName: icon)
            .font(.system(size: style == .plain ? 11.5 : 11, weight: style == .floating ? .semibold : .regular))
        }
        Text(title)
          .font(style == .plain ? .caption.weight(.medium) : .system(size: 12, weight: .medium))
      }
      .foregroundStyle(style == .plain ? Theme.primaryText : (isHovered ? Theme.brightText : Theme.primaryText))
      .padding(.horizontal, 11)
      .padding(.vertical, style == .plain ? 6 : 5)
      .modifier(PluginPillChrome(style: style, isHovered: isHovered, disabled: disabled, capsule: capsule))
      .contentShape(capsule)
      .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isLoading)
    .opacity(disabled && !isLoading ? 0.45 : 1.0)
    .pointerCursor(!disabled && !isLoading)
    .onHover { isHovered = $0 }
  }
}

private struct PluginPillChrome<S: InsettableShape>: ViewModifier {
  let style: PluginPillButton.Style
  let isHovered: Bool
  let disabled: Bool
  let capsule: S

  func body(content: Content) -> some View {
    if style == .plain {
      content
        .background(capsule.fill(isHovered ? Theme.pillHoverBg : Theme.pillBg))
        .overlay(capsule.stroke(Theme.surfaceBorder, lineWidth: 1))
    } else {
      content
        .energySurface(capsule, style: .floating)
        .background(capsule.fill(isHovered && !disabled ? Theme.pillHoverBg : Color.clear))
        .overlay(
          capsule.stroke(isHovered && !disabled ? Theme.surfaceBorderStrong : Theme.surfaceBorder, lineWidth: 1)
        )
    }
  }
}

struct PluginSegmentPill: View {
  enum Style { case category, stage }
  let title: String
  let selected: Bool
  var style: Style = .category
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    let capsule = Capsule(style: .continuous)
    Button(action: action) {
      Text(title)
        .font(style == .category ? .caption.weight(selected ? .semibold : .medium) : .system(size: 11.5, weight: selected ? .semibold : .medium))
        .foregroundStyle(selected ? Theme.accent : (isHovered ? Theme.primaryText : Theme.secondaryText))
        .padding(.horizontal, style == .category ? 12 : 10)
        .padding(.vertical, style == .category ? 5 : 3.5)
        .background(
          capsule.fill(
            selected
              ? Theme.energyContainer
              : (isHovered ? Theme.pillHoverBg : (style == .category ? Theme.pillBg : Color.clear))
          )
        )
        .overlay(
          capsule.stroke(
            selected
              ? Theme.energyContainerBorder
              : (style == .category ? Theme.surfaceBorder : Color.clear),
            lineWidth: 1
          )
        )
        .contentShape(capsule)
    }
    .buttonStyle(SnappyButtonStyle())
    .pointerCursor()
    .onHover { isHovered = $0 }
  }
}

struct PluginIconButton: View {
  enum Style { case header, utility, rowAction }
  let icon: String
  let helpText: String
  var style: Style = .header
  var active: Bool = false
  var isLoading: Bool = false
  var disabled: Bool = false
  var tint: Color? = nil
  var restingOpacity: Double = 1.0
  let action: () -> Void

  @State private var isHovered = false

  private var iconColor: Color {
    switch style {
    case .header, .utility:
      return active ? Theme.accent : (isHovered ? Theme.brightText : Theme.primaryText)
    case .rowAction:
      return tint ?? (isHovered ? Theme.brightText : Theme.primaryText)
    }
  }

  private var iconSize: CGFloat {
    style == .header ? 13 : 12.5
  }

  private var frameHeight: CGFloat {
    style == .utility ? 24 : 28
  }

  private var backgroundFill: Color {
    switch style {
    case .header:
      return active ? Theme.energyContainer : (isHovered && !disabled && !isLoading ? Theme.pillHoverBg : Theme.pillBg)
    case .utility:
      return active ? Theme.energyContainer : (isHovered && !disabled ? Theme.pillHoverBg : Color.clear)
    case .rowAction:
      return isHovered && !disabled ? Theme.pillHoverBg : Color.clear
    }
  }

  private var borderColor: Color {
    switch style {
    case .header:
      return active ? Theme.energyContainerBorder : Theme.surfaceBorder
    case .utility:
      return active ? Theme.energyContainerBorder : Color.clear
    case .rowAction:
      return Color.clear
    }
  }

  private var restingAlpha: Double {
    if disabled && !isLoading {
      switch style {
      case .header: return 0.45
      case .utility: return 0.42
      case .rowAction: return 0.35
      }
    }
    return style == .rowAction ? restingOpacity : 1.0
  }

  var body: some View {
    let shape = Circle()
    Button(action: action) {
      Group {
        if isLoading {
          ProgressView().controlSize(.mini)
        } else if icon == "minimal.home" {
          MinimalHomeIconShape()
            .stroke(
              iconColor,
              style: StrokeStyle(
                lineWidth: active ? 1.7 : 1.45,
                lineCap: .round,
                lineJoin: .round
              )
            )
            .frame(width: 13.5, height: 13.5)
        } else {
          Image(systemName: icon)
            .font(.system(size: iconSize, weight: active ? .semibold : .regular))
            .foregroundStyle(iconColor)
        }
      }
      .frame(width: 28, height: frameHeight)
      .background(shape.fill(backgroundFill))
      .overlay {
        if style != .rowAction {
          shape.stroke(borderColor, lineWidth: 1)
        }
      }
      .contentShape(shape)
      .animation(.easeOut(duration: 0.12), value: isHovered)
    }
    .buttonStyle(SnappyButtonStyle())
    .disabled(disabled || isLoading)
    .opacity(restingAlpha)
    .pointerCursor(!disabled && !isLoading)
    .help(helpText)
    .onHover { isHovered = $0 }
  }
}
