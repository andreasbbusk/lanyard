import SwiftUI

// Building blocks for the settings window: a page, labelled groups of rows, and fields.
// Native controls inside, Lanyard's type and palette around them.

struct Page<Content: View>: View {
    @Environment(\.ink) private var ink
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.geist(22, medium: true)).foregroundStyle(ink.text)
                    Text(subtitle).font(.geist(12.5)).foregroundStyle(ink.muted)
                }
                content
            }
            .padding(.horizontal, 30).padding(.top, 10).padding(.bottom, 30)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
    }
}

/// `PERSONAL` over a card of rows, with an optional footnote.
struct RowGroup<Content: View>: View {
    @Environment(\.ink) private var ink
    var label: String?
    var labelColor: Color?
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label {
                Text(label.uppercased())
                    .font(.mono(10.5, medium: true)).tracking(0.8)
                    .foregroundStyle(labelColor ?? ink.muted)
                    .padding(.leading, 2)
            }
            VStack(spacing: 0) { content }
                .background(ink.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ink.rule))
            if let note {
                Text(note).font(.geist(11.5)).foregroundStyle(ink.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
        }
    }
}

struct SettingRow<Trailing: View>: View {
    @Environment(\.ink) private var ink
    let title: String
    var detail: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.geist(13)).foregroundStyle(ink.text)
                if let detail {
                    Text(detail).font(.geist(11.5)).foregroundStyle(ink.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(minHeight: 44)
    }
}

extension SettingRow where Trailing == EmptyView {
    init(title: String, detail: String? = nil) {
        self.init(title: title, detail: detail) { EmptyView() }
    }
}

/// The hairline between rows of a group.
struct RowRule: View {
    @Environment(\.ink) private var ink
    var body: some View { Rectangle().fill(ink.rule).frame(height: 1).padding(.leading, 14) }
}

/// A text field that sits right-aligned in a row, with a quiet frame that brightens while editing.
struct Field: View {
    @Environment(\.ink) private var ink
    let placeholder: String
    @Binding var text: String
    var mono = false
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(mono ? .mono(12.5) : .geist(13))
            .foregroundStyle(ink.text)
            .multilineTextAlignment(.trailing)
            .focused($focused)
            .onSubmit(onSubmit)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .frame(width: 230)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ink.raised))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(focused ? Color.accentColor.opacity(0.8) : ink.rule))
            .animation(.easeOut(duration: 0.12), value: focused)
    }
}

/// A green "ok" or a red problem, in the row's trailing slot.
struct Status: View {
    @Environment(\.ink) private var ink
    let ok: Bool
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(ok ? Color.green : ink.warn).frame(width: 7, height: 7)
                .shadow(color: (ok ? Color.green : ink.warn).opacity(ink.glow > 0 ? 0.6 : 0), radius: 3)
            Text(text).font(.geist(12)).foregroundStyle(ok ? ink.text : ink.warn)
                .multilineTextAlignment(.trailing)
        }
    }
}
