# Nexora

macOS için yerel API'lerle çalışan bir sistem yönetim ve optimizasyon uygulaması.
Swift 6, SwiftUI ve Swift Concurrency ile yazıldı; üçüncü taraf kütüphane kullanmaz.

| Modül | Ne yapar |
| --- | --- |
| **Dashboard** | CPU, bellek, disk (kapasite ve okuma/yazma hızları) ve ağ kullanımını gerçek zamanlı izler (son 60 saniye grafikleri). |
| **Process Manager** | Kullanıcı uygulamalarını ve süreçlerini listeler, arar, sıralar, sonlandırır. |
| **Port Manager** | Port kullanan süreçleri listeler; portu kullanan uygulamayı gösterir ve süreci sonlandırır. |
| **App Uninstaller** | Uygulamayı ilişkili dosyalarıyla birlikte bulur, seçerek Çöp'e taşır. |
| **System Cleaner** | Önbellek, günlük, eski geçici dosya ve uygulama kalıntılarını analiz edip temizler; öğe adı, yol ve kategoriye göre arama yapılabilir. |
| **Menü çubuğu paneli** | macOS menü çubuğundaki simgeye tıklanınca açılır; CPU, bellek, disk, ağ ve en çok CPU kullanan süreçleri gösterir. |

### Menü çubuğu paneli

Uygulama menü çubuğunda bir simgeyle çalışır. Simgeye tıklanınca açılan panelde üstteki simgeli sekmelerle CPU, Bellek, Disk, Ağ ve Süreçler (en çok CPU kullanan ilk 8) arasında geçiş yapılır. Panel yalnızca açıkken veri toplar (2 saniyede bir); kapanınca yoklama durur. Panelde "Nexora'yı Aç" ve "Çık" düğmeleri vardır. Ana pencere kapatılsa bile uygulama menü çubuğunda çalışmaya devam eder.

## Gereksinimler

- macOS 14 veya üzeri
- Xcode 16 veya üzeri (proje nesne sürümü 77; Xcode 26 ile oluşturuldu)
- Swift 6 dil modu

## Derleme, çalıştırma, test

```bash
scripts/build.sh          # Debug derlemesi (Release için: scripts/build.sh Release)
scripts/run.sh            # Derleyip uygulamayı açar
scripts/test.sh           # Birim + bütünleşme testleri
```

Veya doğrudan:

```bash
xcodebuild -project Nexora.xcodeproj -scheme Nexora -destination 'platform=macOS' build
xcodebuild -project Nexora.xcodeproj -scheme Nexora -destination 'platform=macOS' test
```

Proje `Nexora.xcodeproj` olarak elle yazıldı; XcodeGen, Tuist veya başka bir araç gerektirmez.
Kaynak klasörleri "file system synchronized group" olarak bağlıdır; yeni dosyalar Xcode'a otomatik eklenir.

Uygulama simgesi `scripts/make_icon.swift` ile üretilir (1024x1024); diğer boyutlar `sips` ile türetilir.

## Mimari

```
Nexora/
├── App/                 Uygulama girişi, RootView, Sidebar
├── Core/
│   ├── Components/      Kart, rozet, grafik, durum ekranları, simge görünümü, sekme çubuğu
│   ├── Errors/          NexoraError (merkezi hata tipi)
│   ├── Extensions/      Biçimlendirme ve yerleşim yardımcıları
│   ├── Services/        Sistem API sarmalayıcıları (CPU, bellek, disk, ağ, süreç, dosya boyutu…)
│   └── Utilities/       PathGuard, SystemPaths, PrivilegedCommandRunner, Log
├── Models/              Paylaşılan değer tipleri (Sendable)
├── Resources/           Varlık kataloğu (simge, vurgu rengi)
└── Features/
    ├── Dashboard/       Views · ViewModels · Services
    ├── ProcessManager/  Views · ViewModels · Services
    ├── PortManager/     Views · ViewModels · Services
    ├── AppUninstaller/  Views · ViewModels · Services
    ├── SystemCleaner/   Views · ViewModels · Services
    └── MenuBar/         Menü çubuğu paneli (Views · ViewModels)
NexoraTests/             Birim ve bütünleşme testleri
scripts/                 build · run · test · simge üretimi
```

- **MVVM:** Her modülün kendi `@MainActor @Observable` ViewModel'i vardır; görünümler yalnızca durumu okur ve olayları iletir.
- **Servisler protokollerle soyutlanmıştır** (`SystemMonitoring`, `ProcessProviding`, `PortProviding`, `AppUninstalling`, `SystemCleaning`).
- **Arka plan işleri actor'lerde yürür:** tarama, boyut hesaplama ve süreç listeleme arayüzü kilitlemez.
- **Yoklama yalnızca ekran görünürken yapılır** (`.task` / `.onDisappear`): Dashboard 1 sn, Process Manager 2 sn (sistem görünümünde 5 sn), Port Manager 5 sn.
- **Merkezi hata yönetimi:** `NexoraError` + `os.Logger` tabanlı `Log`.

## Kullanılan yerel API'ler

| Alan | API |
| --- | --- |
| CPU | `host_statistics(HOST_CPU_LOAD_INFO)`, `sysctl hw.logicalcpu / hw.physicalcpu` |
| Bellek | `host_statistics64(HOST_VM_INFO64)`, `host_page_size`, `sysctl hw.memsize / vm.swapusage / kern.memorystatus_vm_pressure_level` |
| Disk | `FileManager.mountedVolumeURLs` + `URLResourceValues`; okuma/yazma için IOKit `IOBlockStorageDriver` istatistikleri |
| Ağ | `getifaddrs` + `if_data` sayaçları, `getnameinfo` |
| Süreçler | `sysctl(KERN_PROC_ALL)`, `proc_pidpath`, `proc_pidinfo(PROC_PIDTASKINFO)`, `proc_pid_rusage(RUSAGE_INFO_V4)`, `NSWorkspace.runningApplications`, `kill`, `NSRunningApplication.terminate()` |
| Portlar | `proc_pidinfo(PROC_PIDLISTFDS)`, `proc_pidfdinfo(PROC_PIDFDSOCKETINFO)`, `inet_ntop` |
| Dosya boyutu | `getattrlistbulk` (toplu okuma), yedek olarak `FileManager.enumerator` |
| Açık dosyalar | `proc_pidfdinfo(PROC_PIDFDVNODEPATHINFO)` |
| Grafikler | Swift Charts |

## Güvenlik kararları

- **App Sandbox açık değildir.** Süreç/port bilgisi ve başka uygulamaların dosyaları sandbox içinden okunamaz; bu nedenle uygulama sandbox'suz çalışır. Dağıtım için Developer ID imzası ve Hardened Runtime kullanılmalıdır (derleme ayarı hazırdır; ad-hoc imzada Xcode otomatik olarak devre dışı bırakır).
- **Gereksiz root yetkisi istenmez.** Yalnızca (1) root sahipli bir süreci sonlandırmak ve (2) Çöp'e taşınamayan dosyaları silmek için, kullanıcının açıkça seçtiği işlemde macOS'un standart yönetici parolası istemi (`osascript … with administrator privileges`) gösterilir. Parola uygulama tarafından görülmez.
- **Korumalı süreçler:** macOS sistem süreçleri, kritik süreç adları ve Nexora'nın kendi süreci sonlandırılamaz.
- **Dosya silme güvenliği (`PathGuard`):** sistem yolları, üst klasörler, izin verilen köklerin dışındaki yollar, sembolik bağlantıyla çözülen hedefler ve Nexora'nın kendi dosyaları reddedilir.
- **Geri alınabilirlik:** Silme işlemleri Çöp'e taşınır. Yönetici yetkisiyle silme kalıcıdır ve arayüzde açıkça belirtilir.
- **Onay:** Süreç sonlandırma, kaldırma ve temizleme işlemleri öncesinde onay penceresi gösterilir.
- **Paylaşımlı dosyalar:** Grup kapsayıcıları ve adla eşleşen öğeler "olası / paylaşımlı" olarak işaretlenir ve varsayılan olarak seçilmez.
- **Aktif dosyalar:** Açık dosya içeren veya çalışan uygulamaya ait öğeler "kullanımda" işaretlenir ve temizlenemez.

## Bilinen kısıtlamalar (macOS'un teknik sınırları)

1. **Sistem süreçlerinin CPU/bellek bilgisi:** Çekirdek, root olmayan uygulamaların başka kullanıcılara ait süreçlerin görev bilgilerini okumasına izin vermez. "Sistem süreçleri" anahtarı açıkken bu değerler Apple'ın setuid `top` aracından alınır (`top -l 2`, 5 saniyede bir). Araç kullanılamazsa ilgili hücrelerde "—" gösterilir.
2. **Port Manager yalnızca kullanıcının süreçlerini gösterir.** Root'a ait sistem servislerinin soketleri root olmayan uygulamalara kapalıdır (`lsof` ile aynı sınır). Uygulama bu süreçler için root istemez; arayüzde kaç sürecin okunamadığı belirtilir.
3. **Root sahipli süreçleri sonlandırmak** yönetici parolası gerektirir. Parola onaylanmazsa işlem yapılmaz ve hata gösterilir.
4. **İlişkili dosya tespiti sezgiseldir:** bundle kimliği, uygulama adı ve grup kapsayıcısı kurallarına dayanır. Geliştirici adına göre klasörlenen veriler (örn. `Application Support/Google`) bilerek eşleştirilmez.
5. **Uygulama kalıntıları:** Kurulu uygulaması olmayan bundle kimlikleri kalıntı sayılır. Yanlış pozitif riskini azaltmak için aynı geliştirici önekine sahip kurulu uygulama varsa veya başlatma ajanının programı hâlâ diskteyse öğe listelenmez.
6. **"Kullanımda" tespiti** kullanıcının süreçlerinin açık dosyalarını ve çalışan uygulamaları kapsar; root süreçlerinin açık dosyaları görülemez.
7. **SIP korumalı yollar** zaten dokunulmaz; izin verilmeyen her işlem durdurulur ve anlaşılır hata gösterilir.

## Testler

`NexoraTests` altında 60'tan fazla test bulunur:

- Saf mantık: CPU kullanım hesabı, süreç sınıflandırma ve koruma kuralları, `PathGuard`, ilişkili dosya eşleştirme kuralları, kalıntı adayı ayrıştırma, `top` çıktısı ayrıştırma, soket durumu eşleme, hızlı dizin tarayıcı.
- Bütünleşme (salt okunur, gerçek sistem): süreç listesi, kullanıcı/sistem süreç görüntüsü, port taraması, sistem izleme örneklemesi, açık dosya kaydı, uygulama kataloğu.

Testlerden biri geçici bir klasörü gerçekten Çöp'e taşır ve ardından Çöp'ten temizler.
