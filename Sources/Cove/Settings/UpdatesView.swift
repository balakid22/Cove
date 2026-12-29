import SwiftUI

struct UpdatesView: View {
    @Bindable var updates: UpdateCenter
    @ViewState private var confirm = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "water.waves")
                        .font(.system(size: 29, weight: .semibold))
                        .foregroundStyle(Preferences.Accent.mint.color)
                        .frame(width: 56, height: 56)
                        .background(.black.gradient, in: RoundedRectangle(cornerRadius: 15))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Cove").font(.title2.weight(.semibold))
                        Text(verbatim: updates.installed.map { "Version \($0)" } ?? "Development build")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if updates.working {
                        ProgressView().controlSize(.small)
                        if updates.phase != .installing {
                            Button("Cancel") { updates.cancel() }
                        }
                    } else {
                        Button("Check for Updates") { updates.check() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.vertical, 5)
                status
            } footer: {
                if let date = updates.lastCheck {
                    Text("Last checked \(date.formatted(date: .abbreviated, time: .shortened))")
                }
            }

            Section {
                Toggle("Check for updates when Cove opens", isOn: $updates.checkOnLaunch)
                    .toggleStyle(.switch)
                Toggle("Include public betas", isOn: $updates.includeBetas)
                    .toggleStyle(.switch).disabled(updates.working)
                Link(destination: CoveRelease.releases) {
                    Label("View releases on GitHub", systemImage: "arrow.up.right.square")
                }
            } header: {
                Text("Release preferences")
            } footer: {
                Text(updates.checkOnLaunch
                     ? "Cove checks GitHub once at launch, including at login. Click the notice in the notch or Dynamic Island to review an update. Downloads require your confirmation."
                     : "Cove checks GitHub only when you ask. Enable launch checks to see a notice in the notch or Dynamic Island when a new version is available.")
            }
        }
        .formStyle(.grouped)
        .alert("Update and restart Cove?", isPresented: $confirm) {
            Button("Cancel", role: .cancel) {}
            Button("Update and Restart") { updates.install() }
        } message: {
            Text("Restarting clears the file shelf and clipboard history. Save any temporary attachments first. macOS may ask for permissions again.")
        }
    }

    @ViewBuilder private var status: some View {
        switch updates.phase {
        case .idle: EmptyView()
        case .checking: Text("Checking GitHub…")
        case .current:
            Label("Cove is up to date.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .available(let release):
            VStack(alignment: .leading, spacing: 10) {
                Label("Cove \(release.version.description)\(release.beta ? " beta" : "") is available",
                      systemImage: "arrow.down.circle.fill").font(.headline)
                if release.imageSize == nil {
                    Text("This release has no signed Apple silicon update. Review the release notes on GitHub.")
                }
                HStack(spacing: 14) {
                    if release.imageSize != nil {
                        Button("Update and Restart…") { confirm = true }
                            .buttonStyle(.borderedProminent)
                    }
                    Link("Release notes", destination: release.notes)
                }
            }.padding(.vertical, 6)
        case .downloading: Text("Downloading and verifying Cove…")
        case .installing: Text("Installing Cove and restarting…")
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
