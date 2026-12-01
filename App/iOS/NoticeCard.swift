import SwiftUI

/// A message from Jot that needs the person's attention, shown as a card above the capture bar.
struct JotNotice: Identifiable, Equatable {
    enum Action: Equatable {
        case openNote(UUID)
        case reviewRecording(UUID)
        case retryRecovery
    }

    let id: String
    let title: String
    let message: String
    let actionTitle: String?
    let action: Action?
}

/// One reusable card: a title, a short description, one clear button and a close cross, on the
/// same glass surface as the recording controls (a thin material before iOS 26).
struct NoticeCard: View {
    let notice: JotNotice
    let perform: (JotNotice.Action) -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(notice.title)
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("noticeTitle")
                Button(action: dismiss) {
                    Image(systemName: "xmark").font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -12).padding(.trailing, -10)
                .accessibilityLabel("Dismiss")
                .accessibilityHint("Closes this message")
                .accessibilityIdentifier("dismissNotice-\(notice.id)")
            }
            Text(notice.message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("noticeMessage")
            if let title = notice.actionTitle, let action = notice.action {
                Button { perform(action) } label: {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .jotGlass(in: Capsule(), interactive: true, tint: Color(red: 243 / 255, green: 61 / 255, blue: 103 / 255))
                .accessibilityIdentifier("noticeAction-\(notice.id)")
            }
        }
        .padding(14)
        .jotGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notice-\(notice.id)")
    }
}
