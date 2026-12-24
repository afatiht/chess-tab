/// Güncellemeleri imzalayan anahtarın açık yarısı (base64, Ed25519). `scripts/make-update-key.sh` yazar.
/// Boşken yalnız SHA-256 özeti denetlenir; doluyken imzasız sürüm kurulmaz.
enum UpdateKey {
    static let publicKey = ""
}
