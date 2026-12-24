// Güncelleme imzası (Ed25519). macOS'un LibreSSL'i Ed25519 bilmeyebildiği için CryptoKit kullanılır.
//   swift scripts/update-key.swift new <dosya>            anahtar üretir: gizli yarısı dosyaya, açık yarısı ekrana
//   swift scripts/update-key.swift public                 UPDATE_SIGNING_KEY'in açık yarısı
//   swift scripts/update-key.swift sign <arşiv>           <arşiv>.sig dosyasını yazar (UPDATE_SIGNING_KEY ile)
//   swift scripts/update-key.swift verify <arşiv> <açık>  <arşiv>.sig imzasını denetler
import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("HATA: \(message)\n".utf8))
    exit(1)
}

func decoded(_ text: String) -> Data? { Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)) }

func privateKey() -> Curve25519.Signing.PrivateKey {
    guard let text = ProcessInfo.processInfo.environment["UPDATE_SIGNING_KEY"], let raw = decoded(text),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else {
        fail("UPDATE_SIGNING_KEY yok ya da geçerli bir anahtar değil.")
    }
    return key
}

let arguments = Array(CommandLine.arguments.dropFirst())
do {
    switch (arguments.first, arguments.count) {
    case ("new", 2):
        let key = Curve25519.Signing.PrivateKey()
        // Dosya baştan yalnız sahibine açık oluşturulur; var olanın üstüne yazılmaz.
        let file = open(arguments[1], O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard file >= 0 else { fail("\(arguments[1]) oluşturulamadı; dosya zaten var olabilir.") }
        try FileHandle(fileDescriptor: file, closeOnDealloc: true).write(contentsOf: Data(key.rawRepresentation.base64EncodedString().utf8))
        print(key.publicKey.rawRepresentation.base64EncodedString())
    case ("public", 1):
        print(privateKey().publicKey.rawRepresentation.base64EncodedString())
    case ("sign", 2):
        let signature = try privateKey().signature(for: Data(contentsOf: URL(fileURLWithPath: arguments[1])))
        try Data((signature.base64EncodedString() + "\n").utf8).write(to: URL(fileURLWithPath: arguments[1] + ".sig"))
    case ("verify", 3):
        let archive = try Data(contentsOf: URL(fileURLWithPath: arguments[1]))
        let text = try String(contentsOf: URL(fileURLWithPath: arguments[1] + ".sig"), encoding: .utf8)
        guard let raw = decoded(arguments[2]), let signature = decoded(text),
              try Curve25519.Signing.PublicKey(rawRepresentation: raw).isValidSignature(signature, for: archive) else {
            fail("İmza tutmuyor.")
        }
        print("İmza geçerli.")
    default:
        fail("Kullanım: update-key.swift new <dosya> | public | sign <arşiv> | verify <arşiv> <açık anahtar>")
    }
} catch { fail(error.localizedDescription) }
