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

/// A slice of the panel, drawn with the current settings.
private struct PanelPreview: View {
    @Environment(\.ink) private var ink
    @Environment(\.density) private var density
    @EnvironmentObject var appearance: Appearance
    @EnvironmentObject var store: RepoStore
    @EnvironmentObject var config: Config

    /// Your first repo in each section, or a stand-in when the section is empty.
    private func example(_ account: Account) -> (name: String, branch: String) {
        if let repo = store.visible.first(where: { $0.remote.host == account.host }) {
            return (repo.name, repo.branch.isEmpty ? "main" : repo.branch)
        }
        return (account.isDefault ? "company-app" : "side-project", "main")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: density == .compact ? 2 : 6) {
            ForEach(Array(config.accounts.prefix(2).enumerated()), id: \.element.id) { index, account in
                header(account, config.email(for: account)).padding(.top, index > 0 ? 10 : 0)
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
            Text(account.name.uppercased()).foregroundStyle(ink.lit(account))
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
