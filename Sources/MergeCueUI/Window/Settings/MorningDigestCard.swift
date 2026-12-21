import SwiftUI

/// Settings › Notifications › Morning digest (D116): on/off, the time, and "Send Now" to see what it says.
struct MorningDigestCard: View {
    let model: AppModel

    var body: some View {
        let settings = model.morningDigest
        Card("Morning digest", systemImage: "sun.horizon") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Toggle("One summary each morning", isOn: Binding(
                        get: { model.morningDigest.isOn },
                        set: { model.morningDigest.isOn = $0 }
                    ))
                    .toggleStyle(.switch)
                    Spacer(minLength: 8)
                    if settings.isOn {
                        DatePicker("At", selection: timeBinding, displayedComponents: .hourAndMinute)
                            .fixedSize()
                            .accessibilityLabel("Digest time")
                    }
                    Button("Send Now") { model.sendMorningDigestNow() }
                        .help("Shows today's digest now")
                }
                Text("One quiet notification with what needs you, like “3 need you · 2 ready to review · 1 red build”. Clicking it opens the Inbox. It skips days off, waits out quiet hours and pauses, and stays silent when nothing needs you.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: { RuleEditorSheet.date(minute: model.morningDigest.minute) },
            set: { model.morningDigest.minute = RuleEditorSheet.minute(of: $0) }
        )
    }
}
