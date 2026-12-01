import SwiftUI
import LanyardCore

struct AppearancePane: View {
    @EnvironmentObject var appearance: Appearance

    var body: some View {
        Page(title: "Appearance", subtitle: "How the panel looks. Saved on this Mac only.") {
            PanelPreview()

            RowGroup(label: "Theme") {
                SettingRow(title: "Theme", detail: "System follows your Mac's light or dark mode") {
                    Picker("Theme", selection: $appearance.theme) {
                        ForEach(Theme.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                RowRule()
                SettingRow(title: "LED glow", detail: "A soft bloom around lit dots") {
                    Toggle("LED glow", isOn: $appearance.glow).toggleStyle(.switch).labelsHidden()
                }
            }

            RowGroup(label: "Colours", note: "Each account keeps its own colour, so the letter and its colour both tell them apart.") {
                SettingRow(title: "Personal") { Swatches(selection: $appearance.personalColor, taken: appearance.workColor) }
                RowRule()
                SettingRow(title: "Work") { Swatches(selection: $appearance.workColor, taken: appearance.personalColor) }
            }

            RowGroup(label: "Panel") {
                SettingRow(title: "Density") {
                    Picker("Density", selection: $appearance.density) {
                        ForEach(Density.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                RowRule()
                SettingRow(title: "Branch names", detail: "The second line of each row") {
                    Toggle("Branch names", isOn: $appearance.showBranch).toggleStyle(.switch).labelsHidden()
                }
                RowRule()
                SettingRow(title: "Emails in section headers") {
                    Toggle("Emails in section headers", isOn: $appearance.showEmails).toggleStyle(.switch).labelsHidden()
                }
            }

            HStack {
                Spacer()
                Button("Restore Defaults") { withAnimation(.easeOut(duration: 0.2)) { appearance.reset() } }
            }
        }
    }
}

/// A row of LED colours. The other account's colour is taken, so the two always differ.
private struct Swatches: View {
    @Environment(\.ink) private var ink
    @Binding var selection: LEDColor
    let taken: LEDColor

    var body: some View {
        HStack(spacing: 10) {
            ForEach(LEDColor.allCases) { color in
                let fill = ink.isDark ? color.onDark : color.onLight
                let selected = color == selection
                Button { selection = color } label: {
                    Circle().fill(fill)
                        .frame(width: 18, height: 18)
                        .shadow(color: fill.opacity(selected ? max(ink.glow * 2, 0.25) : 0), radius: 4)
                        .padding(3)
                        .overlay(Circle().strokeBorder(selected ? ink.text : .clear, lineWidth: 1.5))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(color == taken)
                .opacity(color == taken ? 0.22 : 1)
                .help(color == taken ? "\(color.name) is the other account's colour" : color.name)
                .accessibilityLabel(color.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(.easeOut(duration: 0.15), value: selection)
    }
}

/// A slice of the panel, drawn with the current settings.
private struct PanelPreview: View {
    @Environment(\.ink) private var ink
    @Environment(\.density) private var density
    @EnvironmentObject var appearance: Appearance
    @EnvironmentObject var store: RepoStore
    @EnvironmentObject var config: Config

    /// Your first repo in each section, or a stand-in when the section is empty.
    private func example(_ account: Account) -> (name: String, branch: String) {
        if let repo = store.visible.first(where: { $0.remote.account == account }) {
            return (repo.name, repo.branch.isEmpty ? "main" : repo.branch)
        }
        return account == .personal ? ("side-project", "main") : ("company-app", "main")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: density == .compact ? 2 : 6) {
            ForEach(Account.allCases.reversed(), id: \.self) { account in
                header(account, config.email(for: account)).padding(.top, account == .work ? 10 : 0)
                let sample = example(account)
                row(sample.name, sample.branch, account)
            }
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ink.ground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ink.rule))
        .animation(.easeOut(duration: 0.2), value: ink.isDark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the panel")
    }

    private func header(_ account: Account, _ email: String) -> some View {
        HStack(spacing: 6) {
            Text(account.rawValue.uppercased()).foregroundStyle(ink.lit(account))
            if appearance.showEmails { Text(email).foregroundStyle(ink.muted) }
        }
        .font(.mono(10.5, medium: true)).tracking(0.6)
    }

    private func row(_ name: String, _ branch: String, _ account: Account) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.geist(13, medium: true)).foregroundStyle(ink.text)
                if appearance.showBranch { Text(branch).font(.mono(10.5)).foregroundStyle(ink.muted) }
            }
            Spacer()
            DotMatrix(account: account, pitch: density == .compact ? 3.6 : 4.4)
        }
    }
}
