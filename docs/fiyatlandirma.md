# Sınavist PRO — Fiyatlandırma Kararı (2026-12-08)

> Kaynak: kullanıcı kararı. Mağaza ürünleri (Google Play, App Store Connect ve RevenueCat) bu 3 abonelik planına göre açılır; aşağıdaki liste ürün açılışının ve kod sabitlerinin tek referansıdır. Web ödeme akışı ertelendiği için fiyatlar web'de yalnızca bilgi amaçlıdır.

## Kararlar
| Plan | Ürün Kimliği | RevenueCat Paketi | Fiyat | Not |
|---|---|---|---|---|
| Aylık | `sinavist_pro_monthly` | `current.monthly` | **55 ₺ / ay** | Otomatik yenilenen abonelik |
| 6 Aylık | `sinavist_pro_six_month` | `current.sixMonth` | **250 ₺ / 6 ay** | Aylık eşdeğeri ~42 ₺; aylığa göre **%24 avantaj**. Otomatik yenilenen abonelik |
| Yıllık | `sinavist_pro_yearly` | `current.annual` | **400 ₺ / yıl** | Aylık eşdeğeri ~33 ₺; aylığa göre **%39 avantaj**. Önerilen / En Avantajlı plan. Otomatik yenilenen abonelik |
| Ücretsiz deneme | — | — | **Yok** | Ücretsiz kota (günde 30 soru) deneme işlevi görür |

> Eski tek seferlik `kadro_pro_lifetime` ("Sınava Kadar") / 6 dilimli sınav dönemi merdiveni modeli kaldırılmış, yerine 3 standart otomatik yenilenen abonelik (Aylık / 6 Aylık / Yıllık) seçilmiştir.

**Apple notu:** App Store fiyatları sabit basamaklardan seçilir; yukarıdaki tutarlar Apple'ın izin verdiği en yakın fiyata yuvarlanır. Google Play'de tam tutar girilebilir. Canlı fiyatlar her zaman mağazadan (RevenueCat `storeProduct.priceString`) okunur; koddaki fiyat metinleri yalnızca yedektir.

## Yapılanlar
- Mobil (`lib/core/services/purchase_service.dart`, `PaywallScreen`, `SubscriptionTermsNotice`) ve web (`src/domain/subscription.ts`, `ProWorkspace`) 3 abonelik planına (`sinavist_pro_monthly` 55 ₺, `sinavist_pro_six_month` 250 ₺, `sinavist_pro_yearly` 400 ₺) ve `%24 avantaj` / `%39 avantaj` rozetlerine güncellendi (ürün kimlikleri ve RevenueCat yetkisi `sinavist_pro` olarak yeniden adlandırıldı).
- Mağaza vitrin metinleri (`docs/store/google_play.md`, `docs/store/app_store.md`) aylık, 6 aylık ve yıllık abonelik yapısına göre güncellendi.

## Yapılacaklar (bu karardan doğan)
1. **Mağaza ürünleri (kullanıcı):** Google Play ve App Store Connect'te 3 abonelik ürünü (`sinavist_pro_monthly` 55 ₺, `sinavist_pro_six_month` 250 ₺, `sinavist_pro_yearly` 400 ₺) ve RevenueCat'te `sinavist_pro` entitlement + `monthly`, `sixMonth`, `annual` paket bağlantıları.
2. **Hukuki metin (opsiyonel kontrol):** Kullanım Koşulları içindeki abonelik maddesi 6 aylık planı kapsayacak ve eski tek seferlik "Sınav Dönemi" cümlesini kaldıracak şekilde güncellenebilir (hukuki onay ile).
3. **Mağaza vitrini ekran görüntüsü:** `docs/store/ekran_iphone_69/05_pro.png` eski fiyatları gösterir; yeni fiyatlarla yeniden alınmalı.
