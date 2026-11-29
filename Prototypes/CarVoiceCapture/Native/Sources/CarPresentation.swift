import SwiftUI

struct CarPresentation {
    let phase: CarVoiceCaptureCoordinator.Phase
    var carStatusTitle: String {
        switch phase {
        case .recording: "Listening"
        case .paused: "Paused"
        case .saving: "Saving"
        case .saved: "Saved"
        case .discarded: "Discarded"
        case .awaitingDiscardConfirmation: "Confirm discard"
        case .blocked: "Unavailable"
        default: "Ready"
        }
    }
    var title: String {
        switch phase {
        case .greeting: "Hi, I’m Jot."
        case .recording: "I’m listening."
        case .paused: "Take your time."
        case .awaitingDiscardConfirmation: "Discard this recording?"
        case .saving: "Saving your thought…"
        case .saved: "Your thought is saved."
        case .discarded: "Recording discarded."
        case .blocked: "Car recording isn’t enabled."
        default: "A place for your thoughts."
        }
    }
    var subtitle: String {
        switch phase {
        case .greeting: "What would you like to note?"
        case .recording: "Say “Jot, pause” or “Jot, stop”."
        case .paused: "Say “Jot, resume” when you’re ready."
        case .awaitingDiscardConfirmation: "Say “discard” to confirm, or “keep recording”."
        case .saved: "Demo result · no real note was created."
        case .discarded: "Only the current demo draft was discarded."
        case .blocked: "Platform approval and microphone checks are required."
        default: "Voice only. Save locally. Organise later."
        }
    }
    var symbol: String {
        switch phase {
        case .paused: "pause.fill"
        case .saved: "checkmark"
        case .discarded: "trash"
        case .awaitingDiscardConfirmation: "questionmark"
        case .blocked: "lock.fill"
        default: "waveform"
        }
    }
}

/// The exact face rendered by the real WidgetKit extension and native preview host.
struct CarWidgetFace: View {
    var title = "Your next thought."
    var action = "Open Jot"
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack { Image(systemName: "waveform").foregroundStyle(.pink); Text("JOT").font(.caption.weight(.bold)).tracking(3); Spacer() }
            Spacer(minLength: 0)
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 7) { Image(systemName: "mic.fill"); Text(action).fontWeight(.semibold) }
                .font(.caption).foregroundStyle(.white)
                .padding(.vertical, 9).padding(.horizontal, 12)
                .background(.pink.opacity(0.75), in: Capsule())
        }
        .padding(17)
    }
}
