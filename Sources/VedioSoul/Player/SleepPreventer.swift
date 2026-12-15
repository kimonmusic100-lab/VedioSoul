import Foundation
import IOKit.pwr_mgt

final class SleepPreventer {
  private enum SleepTarget: Equatable {
    case display
    case system

    var assertionType: CFString {
      switch self {
      case .display:
        return kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString
      case .system:
        return kIOPMAssertionTypePreventUserIdleSystemSleep as CFString
      }
    }
  }

  private struct ActiveAssertion {
    let id: IOPMAssertionID
    let target: SleepTarget
  }

  private var activeAssertion: ActiveAssertion?

  deinit {
    release()
  }

  func update(isPlaying: Bool, hasVideo: Bool) {
    let desiredTarget: SleepTarget? = isPlaying ? (hasVideo ? .display : .system) : nil
    guard desiredTarget != activeAssertion?.target else { return }

    release()
    guard let desiredTarget else { return }

    var createdID: IOPMAssertionID = 0
    let status = IOPMAssertionCreateWithName(
      desiredTarget.assertionType,
      IOPMAssertionLevel(kIOPMAssertionLevelOn),
      "VedioSoul media playback active" as CFString,
      &createdID
    )

    if status == kIOReturnSuccess {
      activeAssertion = ActiveAssertion(id: createdID, target: desiredTarget)
    } else {
      Log.warn("IOPMAssertionCreateWithName failed with status \(status)")
    }
  }

  func release() {
    guard let current = activeAssertion else { return }
    IOPMAssertionRelease(current.id)
    activeAssertion = nil
  }
}
