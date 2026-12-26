import CryptoKit
import Foundation
import Security

/// Who calls, for the moment when the app is closed: a push holds no name (plan, rule R5). It lies encrypted on this
/// iPhone, outside of every backup, and can be read as soon as the phone was unlocked once after it was switched on.
final class Names {
  /// The fixed line of the push. The texts here are copies of `Texts` (docs/COPY.md).
  static let nobody = "EDRAK call"

  /// Apple's screen has one line only, so the line says it too when somebody is not in the contacts.
  static func shown(_ name: String?, saved: Bool) -> String {
    guard let name else { return nobody }
    return saved ? name : "\(name) (not in your contacts)"
  }

  private static let place = "com.edrakteam.edrak.call-names"

  private var known: [String: Any]?

  private var file: URL? {
    try? FileManager.default
      .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent("call_names")
  }

  /// Nil when nobody is signed in on this phone.
  var server: String? { read()["server"] as? String }

  func of(_ chat: String) -> String? {
    guard
      let names = read()["names"] as? [String: Any],
      let who = names[chat] as? [String: Any],
      let name = who["name"] as? String
    else { return nil }
    return Self.shown(name, saved: who["saved"] as? Bool ?? false)
  }

  func write(_ what: [String: Any]) {
    known = what
    guard
      var file, let key = secret(),
      let plain = try? JSONSerialization.data(withJSONObject: what),
      let sealed = try? AES.GCM.seal(plain, using: key).combined
    else { return }
    do {
      try sealed.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try file.setResourceValues(values)
    } catch {
      // Then it rings without a name.
    }
  }

  func forget() {
    known = [:]
    if let file { try? FileManager.default.removeItem(at: file) }
    SecItemDelete(item as CFDictionary)
  }

  private func read() -> [String: Any] {
    if let known { return known }
    guard
      let file, let sealed = try? Data(contentsOf: file), let key = secret(),
      let box = try? AES.GCM.SealedBox(combined: sealed),
      let plain = try? AES.GCM.open(box, using: key),
      let what = try? JSONSerialization.jsonObject(with: plain) as? [String: Any]
    else { return [:] }
    known = what
    return what
  }

  private var item: [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: Self.place, kSecAttrAccount: "key"]
  }

  private func secret() -> SymmetricKey? {
    var found: CFTypeRef?
    let question = item.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
    switch SecItemCopyMatching(question as CFDictionary, &found) {
    case errSecSuccess:
      return (found as? Data).map { SymmetricKey(data: $0) }
    case errSecItemNotFound:
      let new = SymmetricKey(size: .bits256)
      let add = item.merging([
        kSecValueData: new.withUnsafeBytes { Data($0) },
        kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
      ]) { $1 }
      return SecItemAdd(add as CFDictionary, nil) == errSecSuccess ? new : nil
    default:
      return nil
    }
  }
}
