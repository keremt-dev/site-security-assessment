# Güvenlik Değerlendirme Raporu — `<DOMAIN>`

**Hedef:** <FULL-URL>
**Tarih:** <YYYY-MM-DD>
**Test Seviyesi:** <L1 / L1+L2 / L1+L2+L3 / hepsi>
**Yöntem:** <kısa açıklama: non-intrusive header gözlemi / aktif probing / authenticated DAST / webhook tehdit modeli>
**Kapsam dışı:** <yapılmayanlar>

---

## Yönetici Özeti

| Risk | Sayı |
|------|------|
| Kritik | <N> |
| Yüksek | <N> |
| Orta | <N> |
| Düşük | <N> |
| Bilgi / Operasyonel | <N> |

**Genel değerlendirme:** <1 paragraf — uygulamanın savunma durumu, ana boşluk, hızlı kazanım önerisi>

---

## Test Kapsamı ve Kanıt Özeti

| Kontrol | Sonuç |
|---------|-------|
| <Çalıştırılan kontrol> | <Sonuç + bulgu kodu varsa> |
| ... | ... |

---

## Stack ve Altyapı Tespiti

- **Framework:** <örn. Next.js, Django, Rails>
- **Reverse proxy:** <örn. Caddy, Nginx, ALB>
- **TLS:** <örn. Let's Encrypt, geçerli, X gün kaldı>
- **IP:** <IP / cloud provider>
- **İfşa edilen response header'ları:** <X-Powered-By: ..., Server: ...>

---

## Bulgular

### H-1. <Kısa Başlık>

**Risk:** Yüksek
**Durum:** Doğrulandı

<Bulgu açıklaması — kanıtla. Örn. "Yanıt header'larında şu header'lar görülmedi:">

- `<Header-A>`
- `<Header-B>`

**Etki:** <Saldırgan açısından ne mümkün — somut, abartısız>

**Öneri:**

```caddy
<çalıştırılabilir konfigürasyon snippet'i>
```

<Ek not — varsa>

---

### M-1. <Kısa Başlık>

**Risk:** Orta
**Durum:** Doğrulandı

<...>

---

### L-1. <Kısa Başlık>

**Risk:** Düşük
**Durum:** Doğrulandı

<...>

---

## İyi Bulunan Noktalar

- <Savunma katmanı 1 — kanıtla>
- <Savunma katmanı 2 — kanıtla>
- ...

---

## Tamamlanamayan veya Erişim Gerektiren Kontroller

Bu kontroller üretim hesabı, test kullanıcısı, staging ortamı veya kaynak kod erişimi olmadan güvenilir şekilde tamamlanamaz:

| Kontrol | Gereken erişim | Neden tamamlanamadı |
|---------|----------------|---------------------|
| <Kontrol adı> | <Gereken erişim> | <Sebep> |
| ... | ... | ... |

---

## Ek Tehdit Modeli: Webhook Yüzeyi
<!-- Bu bölüm sadece L4 yapıldıysa veya hooks./webhook. subdomain'i varsa eklenir -->

<Webhook yüzeyinin kısa açıklaması — varsayım veya doğrulama>

| Kontrol | Doğrulanacak davranış |
|---------|----------------------|
| HMAC imza zorunluluğu | İmzasız veya geçersiz imzalı POST → 401/403 |
| Timing-safe comparison | `crypto.timingSafeEqual` veya muadili |
| Replay window | Aşırı eski event reddedilmeli (±5 dakika) |
| Replay nonce | Aynı event-id ikinci kez işlenmemeli |
| IP allowlist | Sağlayıcı statik IP veriyorsa edge'de allowlist |
| SSRF / blind SSRF | Internal IP/metadata endpoint'lerine erişim engellenmeli |
| Body size limit | Aşırı büyük payload reddedilmeli |
| Content-Type whitelist | Sadece beklenen content-type'lar |
| Error response sızıntısı | Stack trace, internal path leak etmemeli |
| Rate-limit per source | Sağlayıcı/IP başına makul rate-limit |

---

## False Positive veya Risk Düzeltmeleri
<!-- Sadece şüpheli görünen ama kanıt zayıf bulguları aşağıya çekerken kullan -->

| İlk gözlem | Düzeltme |
|------------|----------|
| <Yüksek sınıflanmış ama kanıt zayıf> | <Düşürülen risk + gerekçe> |

---

## Öncelikli Aksiyon Planı

1. **Bugün:** <Tek konfig değişikliğiyle çözülen kazanımlar>
2. **Bu hafta:** <Orta vadeli iyileştirmeler>
3. **Bu ay:** <Daha derin testler, staging'de doğrulama>
4. **Sürekli:** <Dependency audit, monitoring>

---

## Önerilen Security Header Konfigürasyonu (Konsolide)

```caddy
<domain> {
    @badmethods method TRACE CONNECT TRACK
    respond @badmethods 405

    header {
        Strict-Transport-Security "max-age=31536000; includeSubDomains"
        # connect-src: ayrı API/webhook host'u eklenirse buraya açıkça yazılmalı; wildcard kullanılmamalı.
        Content-Security-Policy-Report-Only "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: https:; font-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'"
        X-Content-Type-Options "nosniff"
        Referrer-Policy "strict-origin-when-cross-origin"
        Permissions-Policy "camera=(), microphone=(), geolocation=()"
        Cross-Origin-Opener-Policy "same-origin"
        Cross-Origin-Resource-Policy "same-origin"
        -X-Powered-By
    }

    reverse_proxy localhost:3000
}
```

Sonraki aşamada CSP için nonce/hash tabanlı `script-src` tasarlanıp `Content-Security-Policy` enforce moduna geçilmeli.

---

## Sonuç

<1 paragraf — öncelik sırası ve genel mesaj>
