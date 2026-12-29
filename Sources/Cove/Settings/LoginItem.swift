import ServiceManagement
import SwiftUI

@MainActor protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

// macOS owns this preference. Never re-register on launch or on a settings reset.
@MainActor @Observable
final class LoginItem {
    private let service: any LoginItemService
    private(set) var status: SMAppService.Status
    private(set) var error: String?

    init(service: any LoginItemService = SMAppService.mainApp) {
        self.service = service
        status = service.status
    }

    var enabled: Bool { status == .enabled }
    var needsApproval: Bool { status == .requiresApproval }
    // On a first install the main app can have no login item record yet.
    private var absent: Bool { status == .notRegistered || status == .notFound }

    func refresh() {
        let current = service.status
        if current != status {
            status = current
            error = nil
        }
    }

    func setEnabled(_ value: Bool) {
        refresh()
        error = nil
        guard value ? absent : (enabled || needsApproval) else { return }
        var failure: String?
        do {
            if value { try service.register() }
            else { try service.unregister() }
        } catch {
            failure = error.localizedDescription
        }
        // Another client may have applied the requested change during the call.
        refresh()
        if value ? !(enabled || needsApproval) : !absent {
            error = failure ?? "macOS hasn’t applied the change. Check Login Items in System Settings."
        }
    }

    var summary: String {
        switch status {
        case .enabled: "enabled"
        case .notRegistered, .notFound: "off"
        case .requiresApproval: "requires approval"
        @unknown default: "unknown"
        }
    }
}

struct LoginItemSection: View {
    let item: LoginItem

    var body: some View {
        Section {
            Toggle("Launch at Login", isOn: Binding(
                get: { item.enabled },
                set: { requested in
                    if requested && item.needsApproval {
                        SMAppService.openSystemSettingsLoginItems()
                    } else {
                        item.setEnabled(requested)
                    }
                }
            ))
            .toggleStyle(.switch)
            .help("Start Cove in the menu bar when you sign in to this Mac.")
            if item.needsApproval || item.error != nil {
                VStack(alignment: .leading, spacing: 7) {
                    Text(item.error ?? "Allow Cove in System Settings to start at login.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                        if item.needsApproval {
                            Button("Remove Request") { item.setEnabled(false) }
                        }
                    }
                    .controlSize(.small)
                }
            }
        }
        .onAppear { item.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            item.refresh()
        }
    }
}
