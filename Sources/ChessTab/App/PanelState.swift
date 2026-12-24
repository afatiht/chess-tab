import AppKit
import Observation
import ServiceManagement

/// Panelin görünümlere açık durumu. Pencereyi PanelController yönetir.
@MainActor @Observable final class PanelState {
    private(set) var isPinned: Bool
    private(set) var isVisible = false
    /// Menüden istenen ekran; RootView gösterince nil yapar.
    var requestedScreen: Screen?
    /// Oturum açılışı ayarı uygulanamadıysa kullanıcıya gösterilecek açıklama
    private(set) var launchAtLoginMessage: String?
    /// Güncelleme ve senkron şeritlerinin kapladığı yükseklik; RootView ölçer, PanelController tahtayı ona göre sığdırır.
    var bannerHeight: CGFloat = 0
    /// Ayarlarda yeni kısayol bekleniyor; eskisi bu sırada paneli kapatmasın.
    var isRecordingShortcut = false
    /// Kısayol kaydedilemediyse kullanıcıya gösterilecek açıklama
    var shortcutMessage: String?

    /// GitHub üzerinden güncelleme; görünümler `panel.updater` ile okur.
    @ObservationIgnored let updater: Updater
    /// Bilgisayarlar arası senkron; görünümler `panel.sync` ile okur.
    @ObservationIgnored var sync: SyncClient?
    /// Gerçek rakiplerle masalar; görünümler `panel.duels` ile okur.
    @ObservationIgnored var duels: DuelHub?

    private var opensAtLogin = false

    @ObservationIgnored var onPinChange: ((Bool) -> Void)?
    @ObservationIgnored var onClose: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        updater = Updater(defaults: defaults)
        isPinned = defaults.bool(forKey: "panelPinned")
        refreshLaunchAtLogin()
    }

    func togglePin() {
        isPinned.toggle()
        defaults.set(isPinned, forKey: "panelPinned")
        onPinChange?(isPinned)
    }

    func close() { onClose?() }

    func setVisible(_ visible: Bool) {
        if isVisible != visible { isVisible = visible }
    }

    /// Sabitlenen panelin sol üst köşesi
    var savedTopLeft: CGPoint? {
        get {
            guard let values = defaults.array(forKey: "panelTopLeft") as? [Double], values.count == 2 else { return nil }
            return CGPoint(x: values[0], y: values[1])
        }
        set {
            if let newValue {
                defaults.set([Double(newValue.x), Double(newValue.y)], forKey: "panelTopLeft")
            } else {
                defaults.removeObject(forKey: "panelTopLeft")
            }
        }
    }

    // MARK: Oturum açılışı

    /// SMAppService yalnızca gerçek bir .app paketinde çalışır.
    private var hasBundle: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    var launchAtLogin: Bool {
        get { opensAtLogin }
        set {
            guard hasBundle else {
                launchAtLoginMessage = "Bu ayar yalnızca Uygulamalar klasöründeki ChessTab ile kullanılabilir."
                return
            }
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                refreshLaunchAtLogin()
                if newValue, SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } catch {
                refreshLaunchAtLogin()
                if newValue, SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                } else if newValue != opensAtLogin {
                    launchAtLoginMessage = "Ayar değiştirilemedi: \(error.localizedDescription)"
                }
            }
        }
    }

    /// Kullanıcı ayarı Sistem Ayarları'ndan da değiştirebilir.
    func refreshLaunchAtLogin() {
        guard hasBundle else { return }
        let status = SMAppService.mainApp.status
        opensAtLogin = status == .enabled || status == .requiresApproval
        launchAtLoginMessage = status == .requiresApproval
            ? "Sistem Ayarları › Genel › Giriş Öğeleri bölümünden izin ver." : nil
    }
}
