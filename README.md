# Nexews

Android ve iOS için günlük teknoloji gazetesi: günün haberlerini tek bir baskıda toplayan, bildirim ve cihaz içi çeviri destekli Flutter uygulaması.

[![Flutter](https://img.shields.io/badge/Flutter-3.47%2B-02569B?logo=flutter&logoColor=white)](https://flutter.dev/) [![Dart](https://img.shields.io/badge/Dart-3.13%2B-0175C2?logo=dart&logoColor=white)](https://dart.dev/) [![Android](https://img.shields.io/badge/Android-supported-3DDC84?logo=android&logoColor=white)](https://developer.android.com/) [![iOS](https://img.shields.io/badge/iOS-target%2015%2B-000000?logo=apple&logoColor=white)](https://developer.apple.com/ios/) [![Python](https://img.shields.io/badge/Python-3.10%2B-3776AB?logo=python&logoColor=white)](https://www.python.org/)

[![Durum](https://img.shields.io/badge/Durum-aktif%20geliştirme-yellow)](#geliştirme-durumu-ve-yol-haritası)

> **Geliştirme aşamasında:** Nexews henüz kararlı bir üretim sürümü değildir. Detaylar için [yol haritasına](#geliştirme-durumu-ve-yol-haritası) bakın.

## İçindekiler

- [Proje hakkında](#proje-hakkında)
- [Özellikler](#özellikler)
- [Çalışma mantığı](#çalışma-mantığı)
- [Teknolojiler](#teknolojiler)
- [Kurulum ve çalıştırma](#kurulum-ve-çalıştırma)
- [Kontroller](#kontroller)
- [Geliştirme durumu ve yol haritası](#geliştirme-durumu-ve-yol-haritası)
- [Riskler ve sorumluluk reddi](#riskler-ve-sorumluluk-reddi)
- [Lisans ve katkı](#lisans-ve-katkı)

## Proje hakkında

Nexews, teknoloji haberlerini farklı kaynaklardan takip etme ihtiyacını tek bir gazete görünümünde karşılar. Varsayılan çalışma biçiminde sunucu, hesap veya ücretli API anahtarı gerekmez: haberler RSS üzerinden cihazda alınır. İsteğe bağlı Python servisi aynı veri akışını merkezi bir uç noktadan sunabilir.

## Özellikler

- Ars Technica, TechCrunch, The Verge ve Webrazzi RSS akışları.
- Yapay Zeka, Yazılım, Donanım, Girişim ve Teknoloji kategorileri; tekrar eden başlıkların filtrelenmesi ve başlık/özet anahtar sözcüklerine göre sıralama.
- Günlük baskı, önceki baskı arşivi, çevrimdışı önbellek, koyu tema ve kademeli haber yükleme.
- Kullanıcının belirlediği saatte yerel hatırlatıcı (varsayılan baskı saati 08.30); Workmanager ile ağ bağlantısı mevcutken arka plan eşitleme.
- Google ML Kit ile Türkçe/İngilizce cihaz içi çeviri; ilk kullanımda dil modeli indirilir.
- Kaynağa bağlantı: Android Custom Tabs, iOS uygulama içi tarayıcı; gerektiğinde varsayılan tarayıcı.

## Çalışma mantığı

```mermaid
flowchart TD
  A[Uygulama açılışı veya arka plan eşitleme] --> B{NEWS_API tanımlı mı?}
  B -- Hayır --> C[Dört RSS kaynağına HTTPS istekleri]
  B -- Evet --> D[Python /edition servisi]
  D --> E[RSS toplama ve önbellek]
  E --> F{OpenAI anahtarı var mı?}
  F -- Evet --> G[İsteğe bağlı özet düzenleme]
  F -- Hayır --> H[JSON baskısı]
  G --> H
  C --> I[Metin temizleme, sınıflandırma, sıralama ve tekrar filtresi]
  I --> H
  H --> J[SharedPreferences: son baskı ve tarihli arşiv]
  J --> K[Gazete arayüzü]
  K --> L[Yerel çeviri veya haber kaynağı]
  M[Kullanıcı seçimi: bildirim saati] --> N[Zaman dilimine göre yerel bildirim]
```

1. İstemci RSS girdilerini ayrıştırır, HTML kalıntılarını temizler, kategori ve puan belirler; benzer başlıkları eleyerek en fazla 80 haber seçer.
2. `NEWS_API` tanımlıysa istemci JSON baskısını Python servisinden alır. Servis en fazla sekiz haber seçer ve yalnızca sunucu tarafında anahtar bulunduğunda OpenAI özetleme işlemini dener.
3. Başarılı baskı cihazda ve tarihli arşivde saklanır; ağ hatasında mevcut önbellek gösterilir.
4. Bildirim zamanlaması ve arka plan yenilemesi ayrı çalışır; kesin zamanlama işletim sistemi tarafından garanti edilmez.

### Dizin yapısı

```text
lib/                      Flutter arayüzü, RSS işleme ve çeviri
android/                  Android uygulama yapılandırması
ios/                      iOS uygulama yapılandırması
server/serve.py           İsteğe bağlı Python haber servisi
test/widget_test.dart      Arayüz ve arşiv testi
tools/                    Uygulama simgesi oluşturma aracı
pubspec.yaml              Bağımlılıklar ve uygulama sürümü
pubspec.lock              Çözümlenmiş bağımlılık sürümleri
```

Linux, macOS, Windows ve web Flutter iskeletleri de projede bulunur; ML Kit, bildirim ve arka plan davranışları nedeniyle bu platformlar desteklenmiş veya test edilmiş sayılmaz.

## Teknolojiler

| Bileşen | Teknoloji / bağımlılık | Amaç |
| --- | --- | --- |
| İstemci | Flutter / Dart | Android ve iOS ortak arayüzü |
| Ağ ve RSS | http ^1.2.2, xml ^6.6.1 | HTTP istekleri ve XML ayrıştırma |
| Yerel depolama | shared_preferences ^2.3.3 | Baskı, arşiv ve tercihler |
| Bildirim | flutter_local_notifications ^19.0.0, timezone ^0.10.0, flutter_timezone ^4.1.0 | Yerel saat ve bildirimler |
| Zamanlanmış işler | workmanager ^0.10.11 | Arka plan eşitleme |
| Çeviri | google_mlkit_translation ^1.0.3, google_mlkit_language_id ^1.0.3 | Dil tespiti ve cihaz içi çeviri |
| Bağlantılar | url_launcher ^6.3.1 | Orijinal habere yönlendirme |
| İsteğe bağlı servis | Python 3.10+ standart kütüphane | RSS, JSON API, önbellek |
| İsteğe bağlı AI | OpenAI API | Başlık ve özet düzenleme |

Sürümler `pubspec.yaml` içindeki kısıtlardır; kesin sürümler `pubspec.lock` dosyasındadır. Kilit dosyası Dart 3.13+ ve Flutter 3.47+ ister.

## Kurulum ve çalıştırma

### 1. Gereksinimler

- Flutter stable (kilit dosyasıyla uyumlu SDK), Git ve Android SDK; Android derlemesi Java 17 hedefler.
- Android cihaz/emülatör veya iOS için macOS, Xcode ve ilgili Flutter/ML Kit yapılandırması.
- Python 3.10+ yalnızca isteğe bağlı servis için zorunludur.

```bash
git clone https://github.com/Talatberke/Nexews.git
cd Nexews
flutter doctor
flutter pub get
flutter devices
flutter run
```

### 2. Android / iOS

```bash
flutter build apk --release
```

Android sürüm derlemesi mevcut durumda debug anahtarıyla imzalanır; mağaza dağıtımından önce ayrı release keystore ve imzalama yapılandırması gerekir. iOS için Mac üzerinde `flutter build ios --no-codesign` ile derleme kontrolü, App Store dağıtımı için ise Xcode imzalama ve provisioning gerekir. iOS minimum hedefi Xcode projesinde 15.0 olarak ayarlanmıştır; SDK/eklenti gereksinimleri ayrıca doğrulanmalıdır.

### 3. İsteğe bağlı Python servisi

Bir terminalde `python server/serve.py` çalıştırın. Varsayılan adres `http://127.0.0.1:8000/edition`.

Fiziksel Android cihaz USB ile bağlıysa:

```bash
adb reverse tcp:8000 tcp:8000
flutter run --dart-define=NEWS_API=http://127.0.0.1:8000/edition
```

iOS ve diğer ağ ortamlarında erişilebilir bir HTTPS uç noktası kullanın. Sunucu varsayılan olarak yalnızca localhost üzerinde dinler.

| Değişken | Varsayılan | Açıklama |
| --- | --- | --- |
| `NEWS_API` | Boş | Flutter derleme zamanı parametresi; boşsa istemci doğrudan RSS okur |
| `HOST` | `127.0.0.1` | Python servis dinleme adresi |
| `PORT` | `8000` | Python servis portu |
| `OPENAI_API_KEY` | Tanımsız | İsteğe bağlı, yalnızca sunucuda tutulur |
| `OPENAI_MODEL` | `gpt-4o-mini` | İsteğe bağlı API modeli, erişim ve fiyat değişebilir |

`server/.env.example` örnek değişken listesidir; Python servisi `.env` dosyasını kendiliğinden okumaz. Değişkenleri işletim sistemi ortamına veya güvenli secret yöneticisine tanımlayın. Anahtarı `.dart` dosyalarına veya mobil derleme parametrelerine koymayın.

## Kontroller

```bash
flutter analyze
flutter test
flutter build apk --release
```

Widget testi, arayüzün yerel örnek baskıyla açılmasını, kategori seçimini ve arşiv ekranını kontrol eder. Gerçek RSS yanıtları, günlük bildirim ve arka plan senkronizasyonu için fiziksel Android/iOS cihaz testi ayrıca yapılmalıdır.

## Geliştirme durumu ve yol haritası

> Nexews aktif geliştirme aşamasındadır. Bu depo çalışır bir prototip sunar; henüz üretim veya uygulama mağazası yayınlarına hazır kabul edilmemelidir. Katkı ve geri bildirimler memnuniyetle karşılanır.

Öncelikli geliştirme alanları:

- [ ] Android ve iOS fiziksel cihazlarda bildirim, arka plan yenileme ve çevrimdışı kullanım senaryolarını test etmek.
- [ ] Android'de HTTP erişimini geliştirici ortamıyla sınırlamak ve yayın imzalama yapılandırmasını tamamlamak.
- [ ] iOS derlemesini, izinleri, zamanlama davranışını ve cihaz içi çeviriyi macOS/Xcode ortamında doğrulamak.
- [ ] RSS kaynak hataları, gecikmeler, eksik veriler ve haber tekrarlarını daha sağlam biçimde ele almak.
- [ ] Arşiv için depolama sınırı, temizleme ve yedekleme seçenekleri eklemek.
- [ ] Birim/entegrasyon testlerini genişletmek ve otomatik GitHub Actions kontrolleriyle derleme kalitesini izlemek.
- [ ] İsteğe bağlı sunucu için HTTPS, erişim kontrolü ve API kullanım sınırları tasarlamak.

Bu maddeler planlanan iyileştirmelerdir; tamamlanmış özellikler olarak değerlendirilmemelidir.

## Riskler ve sorumluluk reddi

- Android manifestinde HTTP geliştirme erişimi için cleartext trafiği açık. Yayın öncesinde yalnızca HTTPS'ye izin verilmesi veya geliştirme ortamıyla sınırlandırılması önerilir. Python servisi kendi başına HTTPS, kimlik doğrulama veya hız sınırı sağlamaz; internete doğrudan açmayın.
- RSS kaynaklarının erişilebilirliği, içerik biçimi ve yayın hakları değişebilir. Özetler kaynaklardan türetilir; haberlerin fikri mülkiyeti ilgili yayıncılara aittir. Kaynak bağlantıları korunmalıdır; uygulama bir yayıncının resmî ürünü değildir.
- İsteğe bağlı OpenAI özetlemesi ücret ve kullanım sınırına tabidir ve yanlış özet üretebilir. Kaynak haberle karşılaştırın; anahtarı sunucu ortamında saklayın.
- Dil modelleri ilk kullanımda veri ve depolama gerektirir; çeviri hataları mümkündür. Android/iOS arka plan kısıtları, pil optimizasyonu ve bildirim izinleri zamanlamayı geciktirebilir.
- Arşiv cihazın yerel depolamasındadır, sınırsız büyüyebilir ve uygulama verileri silindiğinde kaybolabilir. Sunucu önbelleği yeniden üretilebilir; repoya dahil edilmez.
- Bu depo kaynak kodunu içerir; mağaza imzalama sertifikaları, ücretli API anahtarları ve üretilmiş ikili dosyalar içermez.

## Lisans ve katkı

Bu sürüm için ayrı bir açık kaynak lisansı henüz tanımlanmamıştır. Kullanım ve yeniden dağıtım izni için proje sahibine danışın; üçüncü taraf bağımlılıkları kendi lisanslarına tabidir.

Katkı için bir konu açın, ayrı dalda küçük ve açıklanabilir değişiklikler hazırlayın, `flutter analyze` ve `flutter test` kontrollerini çalıştırın ve pull request oluşturun. Kişisel verileri, anahtarları veya derleme çıktılarını eklemeyin.

---

**Nexews** · Günlük teknoloji gazetesi
