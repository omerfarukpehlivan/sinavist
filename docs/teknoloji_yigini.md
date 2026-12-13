# Sınavist (`kadro` & `kadro-web`) — Teknoloji Yığını ve Kullanım Amaçları

> **Son güncelleme:** 2026-12-08  
> Bu doküman; Sınavist ekosisteminin **Mobil & Tablet (`kadro`)**, **Web (`kadro-web`)** ve **Ortak Bulut / Gelir / Yayın Altyapısı** katmanlarında kullanılan teknolojileri ve her birinin **neden / ne için** seçildiğini özetler.

---

## 1. Genel Mimari Yaklaşım

Sınavist iki ayrı istemci deposundan oluşur ancak **tek bir bulut veritabanını ve tek bir iş kuralı sözleşmesini** paylaşır:

- **Mobil & Tablet (`kadro`):** Flutter (Dart) ile tek kod tabanından Android telefon, Android tablet, iPhone ve iPad desteği.
- **Web (`kadro-web`):** Next.js (TypeScript / React) ile SEO uyumlu, hızlı açılan, masaüstü ve tarayıcı odaklı çalışma deneyimi (`sinavist.com.tr`).
- **Backend (BaaS — Backend as a Service):** Ayrı bir özel backend sunucusu (.NET / Express vb.) yazıp yönetmek yerine doğrudan **Supabase** (PostgreSQL + Auth + RLS + RPC + Edge Functions) kullanılarak geliştirme hızı, güvenlik ve maliyet verimliliği sağlanmıştır.

---

## 2. Ortak Bulut, Güvenlik, Gelir ve Yayın Servisleri

| Teknoloji / Servis | Ne İçin Kullanılıyor? | Neden Seçildi? |
|---|---|---|
| **Supabase (PostgreSQL)** | Sorular, konu anlatımları, denemeler, kullanıcı profilleri, test oturumları, yanlış defteri, çalışma planı, konu ustalık matrisi ve reklam sayaçları | İlişkisel veri bütünlüğü, güçlü SQL sorguları ve tek veritabanından hem mobil hem web'in eşzamanlı beslenmesi için. |
| **Supabase Auth** | E-posta/şifre, Google OAuth, Apple ile Giriş ve Misafir modundan hesaba veri aktarma | JWT tabanlı güvenli oturum yönetimi ve platformlar arası tek hesap deneyimi için. |
| **PostgreSQL RLS & RPC** | Satır düzeyinde güvenlik (Row Level Security), kayan pencereli rate-limit tetikleyicileri, haftalık liderlik tablosu ve toplu veri senkronu (`sync_bundle`) | İstemci doğrudan veritabanına bağlandığı için kullanıcıların yalnızca kendi verilerine erişebilmesi ve XP/PRO hilelerinin sunucu tarafında engellenmesi için. |
| **Supabase Edge Functions** | `revoke-apple-token` gibi gizli anahtar (`APPLE_*`) gerektiren sunucu taraflı işlemler | Gizli anahtarların istemci koduna gömülmeden güvenli şekilde çalıştırılması için. |
| **RevenueCat** | Sınavist PRO aboneliklerinin (`kadro_pro_monthly`, `kadro_pro_six_month`, `kadro_pro_yearly`) yönetimi, `kadro_pro` yetki kontrolü ve makbuz doğrulaması | Google Play Billing ve Apple StoreKit farklarını tek SDK/API arkasında soyutlamak, abonelik yenileme/iptal durumlarını güvenilir takip etmek için. |
| **Google Cloud Console & Play Android Developer API** | `revenuecat-play` servis hesabı ve JSON anahtarı ile RevenueCat ↔ Google Play bağlantısı | RevenueCat'in Google Play abonelik kataloğunu okuyup satın alma makbuzlarını sunucuda doğrulayabilmesi için zorunlu köprü. |
| **Google AdMob (+ UMP)** | Günlük 30 soru kotası dolunca +20 soru kazandıran ödüllü reklamlar ve rıza (UMP) yönetimi | Hibrit freemium gelir modelinde ücretsiz kullanıcılara sürdürülebilir şekilde ek soru hakkı sunmak için. |
| **Sentry** | Mobil uygulamada gerçek zamanlı çökme (crash) ve hata raporlaması | Canlı kullanıcı cihazlarında oluşan hataları kullanıcı bildirmeden tespit edip çözmek için. |
| **Google Play Console & App Store Connect** | Android (`.aab`) ve iOS (`.ipa`) dağıtımı, kapalı test (12 testçi × 14 gün), veri güvenliği ve abonelik fiyat yönetimi | Resmî uygulama mağazalarına politika uyumlu yayın çıkabilmek için. |

---

## 3. Mobil & Tablet İstemcisi (`kadro` — Flutter / Dart)

- **Çekirdek:** `Flutter` + `Dart SDK ^3.13.7` — Tek kod tabanıyla hem Android hem iOS telefon/tabletlerde 60–120 FPS yerel performanslı arayüz üretmek için.

| Paket / Teknoloji | Sürüm | Ne İçin Kullanılıyor? | Neden Seçildi? |
|---|---|---|---|
| `flutter_riverpod` | `^3.4.3` | Uygulama geneli state yönetimi (kota, XP, seri, çalışma planı, yanlış defteri, abonelik durumu) | Derleme zamanı güvenliği, test edilebilirlik (`ProviderScope` override) ve temiz reaktif mimari için. |
| `go_router` | `^18.1.2` | Ekranlar arası deklaratif rota yönetimi ve alt menü (`StatefulShellRoute`) | Derin bağlantılar (deep link), alt sekme durumunun korunması ve tutarlı geri tuşu davranışı için. |
| `supabase_flutter` | `^2.18.3` | Supabase Auth, PostgreSQL sorguları ve RPC çağrıları | Mobil istemcinin bulut veritabanı ve oturum sistemiyle doğrudan haberleşmesi için. |
| `google_sign_in` | `^7.2.0` | Yerel Google hesabı ile tek tıkla giriş | WebView yerine cihazın yerel Google hesap seçicisiyle hızlı ve güvenli giriş sağlamak için. |
| `shared_preferences` | `^2.5.6` | Cihaz içi kalıcı yerel depolama | Misafir modunda dahi günlük hedef, seri, yanlış defteri, tema ve çevrimdışı durumun kaybolmaması için. |
| `purchases_flutter` | `^11.0.0` | RevenueCat Flutter SDK — Sınavist PRO satın alma, fiyat çekme ve geri yükleme | Google Play ve App Store satın alma akışlarını tek API ile yönetmek için. |
| `google_mobile_ads` | `^9.2.0` | Ödüllü video reklam (Rewarded Ad) ve UMP rıza akışı | Günlük ücretsiz limit bitince +20 soru ödülü sunmak ve KVKK/GDPR reklam rızasına uymak için. |
| `flutter_local_notifications` | `^22.3.3` | İnternetsiz çalışan günlük çalışma ve seri koruma hatırlatıcıları | Kullanıcı alışkanlığını ve günlük çalışma ritmini (retention) sunucu maliyeti olmadan desteklemek için. |
| `sentry_flutter` | `^10.3.0` | Çökme ve istisna takibi | Yayın sonrası üretim ortamındaki hataları izlemek için. |
| `flex_color_scheme` | `^8.4.0` | Açık / Koyu tema ve WCAG kontrast uyumlu renk şeması | Tutarlı Material 3 renk rolleri ve göz yormayan akademik tema oluşturmak için. |
| `google_fonts` | `^8.2.1` | Marka tipografisi (`Plus Jakarta Sans`, `Inter`) | Uzun soru ve konu anlatımı metinlerinde yüksek okunaklılık sağlamak için. |
| `phosphor_flutter` | `git` | Duotone, Fill ve Bold ağırlıklı özel ikon seti | Sıradan sistem ikonları yerine uygulamaya özgün, tutarlı ve net görsel dil kazandırmak için. |
| `flutter_animate` | `^4.5.2` | Kart geçişleri ve mikro etkileşim animasyonları | Karmaşık `AnimationController` kodu yazmadan akıcı ve hafif kullanıcı geri bildirimi vermek için. |
| `fl_chart` | `^1.3.0` | İstatistik ekranındaki ders başarı ve net grafikleri | Adayın güçlü/zayıf derslerini tek bakışta görselleştirmek için. |
| `flutter_math_fork` | `^0.7.4` | Matematik & Geometri sorularında ve konu anlatımlarında LaTeX formül gösterimi | Kesir, üs, kök ve denklem ifadelerini gerçek sınav kitapçığı kalitesinde çizmek için. |
| `flutter_svg` | `^2.5.0` | İnteraktif 81 il Türkiye haritası ve geometri şekilleri | Farklı ekran çözünürlüklerinde (telefon/tablet) bozulmadan ölçeklenen vektör çizimler için. |
| `pdf` & `printing` | `^3.13.1` / `^5.15.1` | Test ve denemelerin PDF olarak dışa aktarılması ve paylaşılması/yazdırılması | Adayların çözdükleri veya çözecekleri testleri çıktı alıp kâğıt üzerinde çalışabilmesi için. |
| `url_launcher` | `^6.3.3` | Gizlilik politikası, hesap silme, mağaza ve destek bağlantılarının açılması | Mağaza uyumluluğu ve dış bağlantılar için standart Flutter çözümü. |
| `flutter_launcher_icons` & `flutter_native_splash` | `dev` | Android/iOS uygulama ikonu ve açılış ekranı üretimi | Tüm ekran yoğunlukları için ikon ve açılış ekranını tek yapılandırmadan otomatik üretmek için. |

---

## 4. Web İstemcisi (`kadro-web` — Next.js / TypeScript)

- **Çekirdek:** `Next.js 16.4.6` (App Router) + `React 19.3.0` + `TypeScript 5` — Sunucu taraflı oluşturma (SSR), hızlı sayfa geçişleri, SEO (tanıtım/yasal sayfalar) ve güçlü tip güvenliği için.

| Paket / Teknoloji | Sürüm | Ne İçin Kullanılıyor? | Neden Seçildi? |
|---|---|---|---|
| `@supabase/supabase-js` & `@supabase/ssr` | `^2.119.0` / `^0.12.7` | Supabase istemci ve Next.js SSR çerez/oturum yönetimi | Hem sunucu bileşenlerinde hem tarayıcıda mobil ile aynı Supabase hesabını ve verilerini senkronize etmek için. |
| `tailwindcss` & `@tailwindcss/turbopack` | `4.3.3` | Utility-first CSS ve hızlı derleme (Turbopack) | Mobil tasarım sistemiyle birebir uyumlu responsive arayüzü hızlı ve tutarlı geliştirmek için. |
| `shadcn` + `radix-ui` + `class-variance-authority` | `^4.23.0` / `^1.8.1` | Erişilebilir (ARIA/klavye uyumlu) diyalog, sekme, açılır menü ve kart bileşenleri | Özellikle E-KPSS erişilebilirliği (ekran okuyucu ve klavye gezintisi) ile özelleştirilebilir modern UI için. |
| `next-themes` | `^0.4.6` | Açık / Koyu tema yönetimi | Tarayıcıda titreşimsiz (hydration-safe) tema geçişi sağlamak için. |
| `@phosphor-icons/react` & `lucide-react` | `^2.1.10` / `^1.74.0` | Arayüz ikonları | Mobil uygulamadaki `phosphor_flutter` ikon diliyle görsel eşleniklik sağlamak için. |
| `katex` | `^0.16.22` | Web'de Matematik & Geometri LaTeX formüllerinin gösterimi | Tarayıcıda çok hızlı ve keskin matematiksel dizgi için (mobildeki `flutter_math_fork`'un web karşılığı). |
| `recharts` | `^3.11.0` | İstatistik ve net analizi grafikleri | React ekosisteminde responsive ve etkileşimli grafikler üretmek için. |
| `pdf-lib` & `@pdf-lib/fontkit` | `^1.17.1` / `^1.1.1` | Türkçe karakter destekli test/deneme PDF dışa aktarma | Sunucu yükü olmadan tarayıcıda/Node'da özel fontlu PDF oluşturmak için. |
| `cmdk` | `^1.1.1` | `Ctrl+K` / `Cmd+K` hızlı komut ve arama paleti | Masaüstü web kullanıcılarının ders, konu ve araçlara klavyeden anında ulaşabilmesi için. |
| `gsap` & `tw-animate-css` | `^3.15.1` / `^1.4.0` | Akıcı arayüz geçişleri ve tanıtım animasyonları | Yüksek performanslı web animasyonları için. |
| `sonner` | `^2.0.8` | Bildirim (toast) mesajları | Kullanıcıya temiz, erişilebilir anlık geri bildirimler göstermek için. |

---

## 5. Eşleniklik, Kalite ve Yasal Otomasyon Araçları

| Araç / Yöntem | Ne İçin Kullanılıyor? | Neden Seçildi? |
|---|---|---|
| **Ortak Parity Fixtures (`docs/parity_fixtures/`)** | Net hesabı, KPSS/E-KPSS puan formülleri, kota ve müfredat kurallarının JSON test örnekleri | Mobil (`flutter test`) ve Web (`npm run test:parity`) aynı kuralları uyguladığı için iki platform arasında hesap farkı oluşmasını önlemek amacıyla. |
| **Yasal Metin Üretici (`tools/legal/build_legal_texts.mjs`)** | `docs/legal/legal-config.json` tek kaynağından hem Flutter (`legal_texts.g.dart`) hem Web (`legal-texts.generated.ts`) gizlilik/KVKK/kullanım metinlerini üretir | Veri sorumlusu, iletişim veya KVKK maddesi değiştiğinde mobil ve web metinlerinin birebir aynı kalması için. |
| **Flutter Widget/Unit Test + `flutter analyze`** | Responsive/tablet kırılımları, mağaza uyumluluğu, paywall, reklam politikası ve KVKK rıza testleri | Her kod değişikliğinde taşma (overflow), kural ihlali veya gerileme (regression) olmamasını garanti etmek için. |
| **Node Test Runner + `tsc --noEmit` + ESLint** | Web tarafında tip kontrolü, eşleniklik (`361` test) ve PDF testleri | Ek ağır test framework'ü kurmadan hızlı CI/yerel doğrulama sağlamak için. |
