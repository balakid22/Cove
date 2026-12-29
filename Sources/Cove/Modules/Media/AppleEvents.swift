import AppKit
import CoreServices

// Four-character codes come from the apps' Music and Spotify scripting dictionaries.
func aeCode(_ value: String) -> FourCharCode {
    precondition(value.utf8.count == 4)
    return value.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
}

typealias Descriptor = NSAppleEventDescriptor

struct AppleEvents {
    let pid: pid_t

    func authorize() throws {
        let target = Descriptor(processIdentifier: pid)
        guard let address = target.aeDesc else { throw PlayerError.closed }
        let status = AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, true)
        if status != noErr { throw Self.failure(status) }
    }

    static func failure(_ status: OSStatus) -> PlayerError {
        switch status {
        case -1743: .denied
        case -1744: .needsConsent
        case -600, -609: .closed
        default: .unresponsive
        }
    }

    // A property specifier nested in another specifier addresses, for example,
    // the artist of the current track without fetching an entire library object.
    static func property(_ key: String, of container: Descriptor = .null()) throws -> Descriptor {
        try object("prop", form: "prop", selector: Descriptor(typeCode: aeCode(key)), of: container)
    }

    static func object(_ kind: String, form: String, selector: Descriptor,
                       of parent: Descriptor) throws -> Descriptor {
        let record = Descriptor.record()
        record.setDescriptor(Descriptor(typeCode: aeCode(kind)), forKeyword: aeCode("want"))
        record.setDescriptor(Descriptor(enumCode: aeCode(form)), forKeyword: aeCode("form"))
        record.setDescriptor(selector, forKeyword: aeCode("seld"))
        record.setDescriptor(parent, forKeyword: aeCode("from"))
        guard let result = record.coerce(toDescriptorType: aeCode("obj ")) else {
            throw PlayerError.unresponsive
        }
        return result
    }

    func get(_ key: String, of object: Descriptor = .null()) throws -> Descriptor? {
        try send("core", "getd", subject: Self.property(key, of: object))
    }

    @discardableResult func send(_ suite: String, _ command: String, subject: Descriptor? = nil,
                                 value: Descriptor? = nil) throws -> Descriptor? {
        let event = Descriptor(eventClass: aeCode(suite), eventID: aeCode(command),
                               targetDescriptor: Descriptor(processIdentifier: pid),
                               returnID: -1, transactionID: 0)
        if let subject { event.setParam(subject, forKeyword: aeCode("----")) }
        if let value { event.setParam(value, forKeyword: aeCode("data")) }
        // Never trigger a permission dialog from a poll. Connect is the only prompt path.
        let noPrompt = Descriptor.SendOptions(rawValue: UInt(kAEDoNotPromptForUserConsent))
        let reply: Descriptor
        do {
            reply = try event.sendEvent(options: [.waitForReply, .neverInteract, noPrompt], timeout: 1.5)
        } catch {
            throw Self.failure(Int32(truncatingIfNeeded: (error as NSError).code))
        }
        let status = reply.paramDescriptor(forKeyword: aeCode("errn"))?.int32Value ?? 0
        if status == -1728 || status == -1719, command == "getd" { return nil }
        if status != 0 { throw Self.failure(status) }
        guard let result = reply.paramDescriptor(forKeyword: aeCode("----")),
              result.descriptorType != aeCode("null"),
              !(result.descriptorType == aeCode("type") && result.typeCodeValue == aeCode("msng"))
        else { return nil }
        return result
    }
}
