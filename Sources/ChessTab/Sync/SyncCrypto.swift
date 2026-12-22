import ChessPlay
import CryptoKit
import Foundation
import IOKit

/// Uçtan uca şifreleme. Oda kimliği ve şifreleme anahtarı gizli anahtardan ayrı ayrı türetilir;
/// röle odayı bilir ama ne anahtarı ne içeriği görebilir.
struct SyncCrypto: Sendable {
    enum Failure: Error { case unreadable }

    /// 64 küçük harfli onaltılık basamak
    let room: String
    private let key: SymmetricKey

    init(key: SyncKey) { self.init(secret: key.bytes, salt: "ChessTab senkron v1") }

    init(code: FriendCode) { self.init(secret: code.bytes, salt: "ChessTab arkadaş v1") }

    private init(secret bytes: [UInt8], salt: String) {
        let secret = SymmetricKey(data: Data(bytes))
        func derive(_ purpose: String) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: secret, salt: Data(salt.utf8),
                                   info: Data(purpose.utf8), outputByteCount: 32)
        }
        room = derive("oda").withUnsafeBytes { bytes in bytes.map { String(format: "%02x", $0) }.joined() }
        self.key = derive("yük")
    }

    /// nonce + şifreli metin + etiket. Oda kimliği doğrulanır: başka odanın yükü burada açılmaz.
    func seal(_ data: Data) throws -> Data {
        guard let combined = try AES.GCM.seal(data, using: key, authenticating: Data(room.utf8)).combined else { throw Failure.unreadable }
        return combined
    }

    func open(_ blob: Data) throws -> Data {
        guard let box = try? AES.GCM.SealedBox(combined: blob),
              let data = try? AES.GCM.open(box, using: key, authenticating: Data(room.utf8)) else { throw Failure.unreadable }
        return data
    }
}

/// Bu Mac'in tek yönlü işareti. Yalnız yerel kayıtta durur, hiçbir yere gönderilmez:
/// kayıt klasörü başka Mac'e taşınınca iki cihazın aynı kimliği kullanmasını önler.
enum HostTag {
    static let current: String? = {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let uuid = IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? String else { return nil }
        return SHA256.hash(data: Data("ChessTab \(uuid)".utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }()
}
