import ServiceManagement
import SwiftUI
import Testing
@testable import Cove

@MainActor final class TestLoginService: LoginItemService {
    var status: SMAppService.Status = .notRegistered
    var approvalRequired = false
    var failure: Error?
    var requests = [Bool]()

    func register() throws {
        requests.append(true)
        if let failure { throw failure }
        status = approvalRequired ? .requiresApproval : .enabled
    }

    func unregister() throws {
        requests.append(false)
        if let failure { throw failure }
        status = .notRegistered
    }
}

@Test @MainActor func loginItemTracksMacOSAcrossLaunchAndReset() throws {
    let service = TestLoginService()
    let item = LoginItem(service: service)
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = SettingsStore(defaults: defaults, loginItem: item)
    #expect(!item.enabled && service.requests.isEmpty)
    store.loginItem.setEnabled(true)
    store.loginItem.setEnabled(true)
    store.values.trigger = .trackpad
    store.values.resetBehavior()
    #expect(LoginItem(service: service).enabled)
    #expect(service.requests == [true])
    item.setEnabled(false)
    item.setEnabled(false)
    #expect(!LoginItem(service: service).enabled)
    #expect(service.requests == [true, false])
}

@Test @MainActor func externalLoginChangesNeverTriggerReRegistration() {
    let service = TestLoginService()
    service.status = .enabled
    let item = LoginItem(service: service)
    #expect(item.enabled)
    service.status = .requiresApproval
    item.refresh()
    item.setEnabled(true)
    #expect(item.needsApproval && !item.enabled)
    service.status = .notRegistered
    item.refresh()
    #expect(!item.enabled && !item.needsApproval)
    service.status = .enabled
    item.refresh()
    #expect(item.enabled)
    #expect(service.requests.isEmpty)
}

@Test @MainActor func pendingLoginApprovalCanBeCancelled() {
    let service = TestLoginService()
    let item = LoginItem(service: service)
    service.approvalRequired = true
    item.setEnabled(true)
    #expect(item.needsApproval && !item.enabled && item.error == nil)
    item.setEnabled(false)
    #expect(service.requests == [true, false])
    #expect(!item.needsApproval && item.status == .notRegistered)
}

@Test @MainActor func loginItemErrorsPreserveSystemStateAndAllowRetry() {
    let service = TestLoginService()
    let item = LoginItem(service: service)
    service.failure = CocoaError(.fileWriteNoPermission)
    item.setEnabled(true)
    #expect(!item.enabled && item.error != nil)
    service.failure = nil
    item.setEnabled(true)
    #expect(item.enabled && item.error == nil)
    service.failure = CocoaError(.fileWriteNoPermission)
    item.setEnabled(false)
    #expect(item.enabled && item.error != nil)
    service.status = .notRegistered
    item.refresh()
    #expect(!item.enabled && item.error == nil)
    #expect(service.requests == [true, true, false])
}

@Test @MainActor func firstInstallationCanCreateMissingLoginItem() {
    let service = TestLoginService()
    service.status = .notFound
    let item = LoginItem(service: service)
    #expect(!item.enabled && item.summary == "off")
    item.setEnabled(false)
    #expect(service.requests.isEmpty)
    item.setEnabled(true)
    #expect(service.requests == [true])
    #expect(item.enabled && item.error == nil)
}

@Test @MainActor func loginItemSettingsWindow() throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let service = TestLoginService()
    let item = LoginItem(service: service)
    let store = SettingsStore(defaults: defaults, loginItem: item)
    let media = MediaCenter(defaults: defaults)
    let island = IslandController(settings: store, media: media, openSettings: {})
    for (status, image) in [(SMAppService.Status.enabled, "LoginEnabled"),
                            (.requiresApproval, "LoginApproval")] {
        service.status = status
        item.refresh()
        let window = SettingsView(store: store, state: island.state, media: media, togglePin: {}).makeWindow()
        let view = try #require(window.contentView)
        #expect(view.bounds.size == CGSize(width: 704, height: 616))
        try recordIfRequested(view, as: image)
    }
    #expect(service.requests.isEmpty)
}
