# Sınavist — Yayın Öncesi Kalan İşler Takip Listesi

> **Son güncelleme:** 2026-12-08  
> **Durum özeti:** Google Play Console 11/11 kurulumu, `TASK-213` tablet responsive düzeni, yeni `app-release.aab` (`92.5 MB`), **Kapalı test - Alpha (`1 (1.0.0)`)** inceleme gönderimi (0 hata / 0 uyarı), 3'lü Sınavist PRO abonelikleri (**55 / 250 / 400 ₺**) ve RevenueCat + Google Cloud Service Account bağlantısı tamamlandı. Aşağıdaki maddeler kalan son kalemlerdir.

---

## 🔴 1. Yayın Öncesi Zorunlu İşler (Sırayla Bitirilecekler)

| Sıra | Görev | Başlık | Kim Yapacak? | Somut Adım / Beklenen Çıktı | İlgili Dosya | Durum |
|---:|---|---|---|---|---|---|
| 1 | **TASK-164** | **Mağaza Uyumluluk Kapısı (`app-store-audit`)** | Ajan ✅ → Kullanıcı | **Yapılan (✅):** Play 11/11 kurulumu, `app-release.aab` (92.5 MB), Kapalı test - Alpha (`1 (1.0.0)`) inceleme gönderimi, satıcı ödeme profili, 3 PRO aboneliği (55/250/400 ₺), Google Cloud Service Account + Play izinleri + RevenueCat JSON & Offering. **Kalan:** Kapalı test onayı → 12+ testçi × 14 gün test → Üretime başvur; gerçek Android cihaz testi; yeni fiyatlı `1.0.1` AAB güncellemesi | `docs/task-board.md` | 🔄 İncelemede (Play & RevenueCat ✅, 12 testçi × 14 gün bekliyor) |
| 2 | **TASK-212** | **Mağaza Vitrini (Metinler, Ekran Görüntüleri & Özellik Grafiği)** | Ajan + Kullanıcı | **Yapılan (✅):** Play Store metinleri, `512×512` ikon, `1024×500` özellik grafiği, 8 telefon (`1080×2160`) ve 4 `TASK-213` tablet (`1920×1080`) görseli Play Console'a yüklendi ve incelemede; metinler 55/250/400 ₺ olarak güncellendi. **Kalan:** App Store Connect yüklemesi ve yeni fiyatlarla `05_pro.png` yenileme | `docs/store/gorseller.md` | 🔄 Play tamam ✅, App Store bekliyor |
| 3 | **TASK-208** | **KVKK m.6 Veri Sorumlusu & Hukukçu Onayı** | Kullanıcı ✅ | `legal-config.json` veri sorumlusu (`Sınavist Geliştirme Ekibi`, `Başakşehir, İstanbul, Türkiye`, `destek@sinavist.com.tr`) ile doldurulup mobil + web metinleri üretildi ve yayınlandı (`[DOLDURULACAK]` yok; şirketleşme sonrası güncellenebilir) | `docs/legal/legal-config.json` | ✅ Tamamlandı |
| 4 | **TASK-213** | **Tablet (7" & 10") Responsive Düzen Cilası** | Ajan ✅ | `ResponsiveBreakpoints`, `ResponsivePageFrame` ve 5 ana ekranın 7"/10" dikey/yatay tablet düzenleri tamamlandı (`73/73` test yeşil) ve yeni `1920×1080` tablet ekran görüntüleri üretildi | `docs/task-board.md` | ✅ Tamamlandı |
| 5 | **TASK-188 / TASK-192** | **Apple ile Giriş Panel Ayarları & `revoke-apple-token` Secrets** | Kullanıcı | `20_apple_oauth_tokens.sql` canlıda kurulu (✅) ve `revoke-apple-token` Edge Function deploy edildi (`ACTIVE` v1 ✅). Apple Developer destek yanıtı (`Case ID: 103035463542`) sonrası üyelik tamamlanıp App ID + Services ID + `.p8` + Secrets (`APPLE_*`) girilecek | `docs/apple_sign_in_setup.md` | 🔄 Fonksiyon deploy ✅, Apple destek yanıtı bekleniyor |
| 6 | **TASK-203** | **E-KPSS Uçtan Uca Elle Doğrulama** | Kullanıcı ✅ | İki platformda uçtan uca denendi (2026-12-08) | `docs/task-board.md` | ✅ Tamamlandı |
| 7 | **TASK-201** | **E-KPSS Ekran Okuyucu Cihaz Denemesi** | Kullanıcı | Fiziksel iOS (VoiceOver) / Android (TalkBack) cihazında ders, test, deneme akışı ve LaTeX Türkçe okunuşu sesli dinlenip doğrulanır; web erişilebilirlik turu tamamlanır | `docs/soru_havuzu/ekpss/ERISILEBILIRLIK.md` | 🔄 Kod & otomatik test hazır, cihaz denemesi bekliyor |
| 8 | **TASK-210** | **Kişi Eseri Notlarla Telif Benzerlik Taraması** | Kullanıcı (PDF) → Ajan | `docs/soru_kaynaklari/README.md` içindeki "Kişi eseri" işaretli PDF'ler sağlandığında soru havuzuyla metin benzerliği taranır, kopya görünen sorular yenilenir | `docs/soru_kaynaklari/README.md` | ⏳ PDF bekleniyor |

---

## 🟡 2. Yayın Sonrası / Ertelenen İşler

| Görev | Başlık | Kapsam / Not | Durum |
|---|---|---|---|
| **TASK-193 (Web ADIM 3)** | **Web Reklam Adaptörü & Çerez Onayı** | Google Ad Manager hesabı açılınca web tarafında reklam adaptörü ve çerez onayı bağlanır (karar motoru & mobil hazır) | ⏸️ Hesap bekleniyor |
| **TASK-40 / 99 / 152** | **Web Ödeme (`iyzico`) & Vercel Billing** | `06_web_subscriptions.sql` uygulandı; web kredi kartı ödeme akışı kullanıcı kararıyla ertelendi | ⏸️ Ertelendi |
| **TASK-139, 142–144** | **Diğer Sınav Aileleri (DHBT, MEB-AGS + ÖABT, KPSS A)** | "Çok yakında" kilidinde; v1 yayını sonrası açılacak | ⏸️ İleri Faz |
| **İleri Faz** | **Pazar 20:00 Türkiye Geneli Canlı KPSS Denemesi** | Eş zamanlı canlı deneme ve Türkiye sıralaması | ⏸️ Kullanıcı onayı bekliyor |
| **İçerik İyileştirme** | **Yayın Sonrası İçerik Bakımı** | Türkçe / Matematik / Coğrafya tam okuması (örneklemler temizdi), konu anlatımı şekillerinin sözlü açıklaması, Güncel sorularının dönemsel yenilenmesi | ⏸️ Yayın Sonrası |

---

## ✅ Canlı Veritabanı Hızlı Kontrol Özeti (2026-12-06)

| Bileşen | Canlı Durum |
|---|---|
| `17_task187_resume_and_quiz_rpc.sql` (`user_active_attempts`) | ✅ Kurulu |
| `18_task190_mock_exams.sql` (`mock_exams`) | ✅ Kurulu |
| `19_task189_sync_bundle_mistakes_guest_import.sql` (`user_mistakes`) | ✅ Kurulu |
| `20_task192_apple_oauth_tokens.sql` (`apple_oauth_tokens`) | ✅ Kurulu |
| `21_task193_ad_policy.sql` (`user_ad_state`) | ✅ Kurulu |
| `33_task209_vatandaslik_guncel_fixes.sql` (57 düzeltme) | ✅ Kurulu & Doğrulandı |
| `34_task204_ekpss_sade_activate_and_tarih.sql` (360 aktif sade) | ✅ Kurulu & Doğrulandı |
| `revoke-apple-token` Supabase Edge Function | ✅ Deploy edildi (`ACTIVE` v1, Apple secrets bekliyor) |

---

## 🧭 Kritik Yol ve Yeni Maddeler (2026-12-06 akşam)

| Madde | Kim | Not |
|---|---|---|
| Play kapalı test (14 gün) | Kullanıcı | En uzun kalem; Play Console onayı gelir gelmez başlatılmalı. Testçi sayısı (12/20) Play'den teyit edilmeli |
| Gerçek cihazda giriş, senkron, satın alma, reklam denemesi | Kullanıcı | `7031356` (Supabase başlatma düzeltmesi) sonrası bir kez doğrulanmalı |
| PRO fiyatlarını mağaza fiyatıyla karşılaştır | Kullanıcı | Ekran görüntüsünde 89/499/349 ₺ simülatör değeri |
| Eski `docs/store_listing.md` sil | Ajan ✅ | Silindi (`docs/store/` tek kaynak) |
| "Konu Anlatımı" kartı ilk girişte görünmeyebiliyor | Ajan ✅ | `SupabaseConfig.readyNotifier` + `TopicLessonRepository` boş önbellek korumasıyla düzeltildi |

**Bugün bitenler:** mağaza metinleri, ikon ve özellik grafiği, App Store boyutunda ekran görüntüleri, Supabase başlatma düzeltmesi (`7031356`), bölüm özetlerinde ham LaTeX düzeltmesi (`3b8a5de`).
