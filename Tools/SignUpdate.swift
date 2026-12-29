// Developer-only utility. Never include this executable or a private key in Cove.app.
import CryptoKit
import Foundation
import Security

typealias SigningKey = Curve25519.Signing.PrivateKey

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func key(create: Bool) throws -> SigningKey {
    let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "local.cove.island.release-signing",
        kSecAttrAccount as String: "balakid22/Cove"
    ]
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query.merging([kSecReturnData as String: true]) { _, new in new }
                                    as CFDictionary, &result)
    if status == errSecSuccess, let data = result as? Data {
        return try SigningKey(rawRepresentation: data)
    }
    guard create && status == errSecItemNotFound else {
        fail("Cove signing key unavailable in the login Keychain (\(status)).")
    }
    let newKey = SigningKey()
    var item = query
    item[kSecAttrLabel as String] = "Cove GitHub update signing key"
    item[kSecValueData as String] = newKey.rawRepresentation
    let added = SecItemAdd(item as CFDictionary, nil)
    guard added == errSecSuccess else { fail("Could not save signing key (\(added)).") }
    return newKey
}

do {
    let args = CommandLine.arguments
    if args.count == 2, args[1] == "--setup" {
        print(try key(create: true).publicKey.rawRepresentation.base64EncodedString())
    } else {
        guard args.count == 3, args[1].hasSuffix(".dmg") else {
            fail("Usage: sign-update --setup | sign-update IMAGE.dmg EXPECTED_PUBLIC_KEY")
        }
        let signer = try key(create: false)
        guard signer.publicKey.rawRepresentation.base64EncodedString() == args[2] else {
            fail("Signing key does not match the release public key.")
        }
        let file = URL(fileURLWithPath: args[1])
        let contents = try Data(contentsOf: file)
        let signature = try signer.signature(for: contents)
        guard signer.publicKey.isValidSignature(signature, for: contents) else { fail("Verification failed.") }
        try signature.write(to: file.appendingPathExtension("sig"), options: .atomic)
        print("Verified update signature for \(file.lastPathComponent)")
    }
} catch { fail("Signing failed. Check the input file and login Keychain.") }
