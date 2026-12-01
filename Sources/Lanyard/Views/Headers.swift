import SwiftUI
import LanyardCore

/// `PERSONAL  jane@example.com  01`
struct SectionHeader: View {
    @Environment(\.ink) private var ink
    @EnvironmentObject var appearance: Appearance
    let account: Account
    let email: String
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            Text(account.rawValue.uppercased()).foregroundStyle(ink.lit(account))
            if appearance.showEmails {
                Text(email).foregroundStyle(ink.muted).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Text(String(format: "%02d", count)).foregroundStyle(ink.muted).monospacedDigit()
        }
        .font(.mono(10.5, medium: true))
        .tracking(0.6)
        .padding(.leading, Row.textInset).padding(.trailing, Row.trailingInset)
    }
}

/// The collapsible `HIDDEN 03` group at the bottom of the list.
struct HiddenHeader: View {
    @Environment(\.ink) private var ink
    let count: Int
    @Binding var expanded: Bool

    var body: some View {
        Button { withAnimation(.snappy(duration: 0.28)) { expanded.toggle() } } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                Text("HIDDEN")
                Spacer(minLength: 8)
                Text(String(format: "%02d", count)).monospacedDigit()
            }
            .font(.mono(10.5, medium: true)).tracking(0.6).foregroundStyle(ink.muted)
            .padding(.leading, Row.textInset - 14).padding(.trailing, Row.trailingInset).padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(expanded ? "Collapse" : "Expand") \(count) hidden repos")
    }
}
