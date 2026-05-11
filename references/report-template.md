# Rapor Yazım Rehberi

Bu dosya raporun **nasıl yazılacağını** anlatır. Boilerplate şablon `assets/report-template.md` içindedir.

## Genel İlkeler

### Evidence-Driven
Her "doğrulandı" bulgu için elinde **kanıt** olmalı:
- HTTP response header satırı
- HTTP status code + body snippet
- Konfigürasyon dosyası satırı
- TLS handshake çıktısı

Kanıt yoksa bulguyu "doğrulandı" işaretleme. Şu seçenekler var:
- **Doğrulandı** — direkt gözlem
- **Kısmen doğrulandı** — kısmi kanıt; ek erişim gerekli
- **Şüpheli** — gözlem var ama yorum spekülasyona yaklaşıyor
- **Tamamlanamadı** — erişim/yetki nedeniyle yapılamadı

### Risk Gradeleme

Standart endüstri sınıflandırması:

| Seviye | Anlam | Örnek |
|--------|-------|-------|
| **Kritik** | RCE, auth bypass, kitlesel veri sızıntısı | SSRF + cloud metadata erişimi, SQLi → admin login bypass |
| **Yüksek** | Stored XSS, SQLi (parametrik), session hijack, sensitive data leak | Authenticated endpoint anon erişiliyor, JWT `alg: none` |
| **Orta** | Reflected XSS (limited), CSRF, security header eksik, info disclosure, business logic flaw | HSTS yok, X-Frame-Options yok, TRACE method 500 |
| **Düşük** | Best-practice eksikliği, framework fingerprinting | `X-Powered-By: Next.js`, security.txt yok |
| **Bilgi/Operasyonel** | Security olmayan ama not düşülecek | robots.txt yok, sertifika 30 günde bitiyor |

**Aşırı uyarı verme.** "Critical" sayısı 0-1 olmalı çoğu sağlam projede; her bulguyu yüksek riskli sınıflandırmak raporun güvenilirliğini düşürür.

### False Positive Kontrolü

Raporu yazmadan önce her bulguya bir kez daha bak:
- Bu gerçekten exploitable mı, yoksa konfig "best-practice eksikliği" mi?
- Kanıt yeterli mi? Aynı sonuç başka bir nedenle de oluşabilir mi (örn. CDN cache, WAF, geo-restriction)?
- Risk seviyesi kanıtla uyumlu mu?

Yanlış sınıflanmış bulgu varsa **False Positive veya Risk Düzeltmeleri** bölümü ekle ve düzeltmeyi açıkça yaz.

#### Sık Yapılan Over-Call Hataları (Bunları Bulgu Sayma)

Detayları için `references/level-1-passive.md` ve `references/level-3-authenticated.md` "False Positive Guard" bölümlerini oku. Kısa hatırlatma:

- Port 80 timeout/drop → iyi sonuç, **finding değil**
- `robots.txt` / `sitemap.xml` 404 → operasyonel, **finding değil**
- Sertifika 30+ gün geçerli → monitoring, **finding değil**
- TLS SAN tek domain → inventory, **finding değil**
- `_next/static/chunks/*` content-hash isimleri → version leak **değil**
- Login HTML'inde hidden CSRF input yok → SPA pattern, **tek başına finding değil**
- SSR shell route anon 200 ama API 401 → veri sızıntısı **değil** (en fazla M-route-enumeration)
- `Cache-Control: immutable` static asset → modern pattern, **finding değil**

**Risk seviyesi kuralı:** **Yüksek/Kritik** seviye için somut exploit-path kanıtı gerekir. "X olabilir → Y mümkün" zinciri **Orta** seviye için yeterlidir, Yüksek için değil.

## Rapor Yapısı (Zorunlu)

Çıktı dosyası: `security-report-<domain>-<YYYY-MM-DD>.md`

### Başlık ve Metadata
```
# Güvenlik Değerlendirme Raporu — `<domain>`

**Hedef:** <full-url>
**Tarih:** YYYY-MM-DD
**Test Seviyesi:** L1 / L1+L2 / L1+L2+L3 / hepsi
**Yöntem:** <kısa açıklama>
**Kapsam dışı:** <yapılmayanlar>
```

> **Hazırlayan satırı kullanma** — rapor tarafsız sunulmalı. Kullanıcı isterse manuel olarak ekler.

### Yönetici Özeti
- Risk seviyesi sayıları (tablo)
- 1 paragraf genel değerlendirme — uygulamanın savunma durumu, ana boşluk, hızlı kazanım

### Test Kapsamı ve Kanıt Özeti
Çalıştırılan kontrol + sonuç tablosu (Seviye 1/2/3/4 playbook'larından gelen tablolar birleşik).

### Stack ve Altyapı Tespiti
- Framework, reverse proxy, TLS issuer, IP, ifşa edilen header'lar.

### Bulgular
Her bulgu **ayrı alt başlık** olarak:
```
### H-1. <Kısa Başlık>

**Risk:** Yüksek
**Durum:** Doğrulandı

<Bulgu açıklaması — kanıtla>

**Etki:** <Ne oluyor saldırgan için>

**Öneri:**
\`\`\`<config|code>
<çalıştırılabilir öneri>
\`\`\`

<Ek not — varsa>
```

ID'leme: H-1, H-2, M-1, M-2, L-1, ... (her risk seviyesi içinde 1'den başla).

### İyi Bulunan Noktalar
Savunma katmanlarının kanıtları. Önemli — sadece "ne kötü" değil "ne iyi" de yazılmalı.

### Tamamlanamayan veya Erişim Gerektiren Kontroller
Tablo:
| Kontrol | Gereken erişim | Neden tamamlanamadı |

### Webhook Tehdit Modeli (L4 yapıldıysa veya `hooks.` subdomain'i varsa)
- Webhook yüzeyinin tehdit modeli matrisi
- Yapılan testler ve sonuçları

### False Positive veya Risk Düzeltmeleri (varsa)
İlk çalıştırmada şüpheli görünen ama kanıt zayıf olduğu için aşağıya çekilen bulgular.

### Öncelikli Aksiyon Planı
Numaralı liste, zaman-tabanlı (Bugün / Bu hafta / Bu ay / Sürekli).

### Önerilen Security Header Konfigürasyonu (Konsolide)
Caddy/nginx için copy-paste hazır blok. Bulgulardaki snippet'leri tek konfigürasyona topla.

### Sonuç
Öncelik sırası ve genel mesaj. 1 paragraf yeterli.

## Önemli — Stil

- **Türkçe**, teknik terimler İngilizce
- Aşırı emoji yok (sadece risk tablo başlığı için 🔴🟠🟡🟢 OK)
- Code block'lar dil-tagged (`bash`, `caddy`, `nginx`, `json`, `yaml`)
- Markdown links: yol + line number (`[file.ts:42](path/to/file.ts:42)`) — kullanıcı dosyaya işaret edilebilen şeyler için
- Aşırı uzun değil — 300-500 satır arası ideal

## Önemli — Yazma DEĞİL

- **"Claude" veya başka bir AI ismi raporda geçmez** — rapor tarafsız bir teknik döküman
- "İlk rapor / V2 / bu sefer" gibi sürüm referansı yok
- Spekülasyon ("muhtemelen", "olabilir") sadece "Kısmen doğrulandı" veya "Şüpheli" bulgularda; doğrulanmış bulgularda kesin dil
- Genel güvenlik felsefesi yok — somut bulgular ve somut öneriler
