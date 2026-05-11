---
name: site-security-assessment
description: Kullanıcının kendi sahip olduğu web sitelerine yetkili güvenlik testi yapar. **Sahiplik ispatı zorunludur** — önce iki modlu kapı (email-match beyan VEYA token dosya yükleme) geçilir, sonra seviye 1-4 testler aşamalı onayla yürütülür. Tetikleyiciler — "sitemi pen-test et", "güvenlik testi yap", "OWASP audit", "security headers kontrolü", "kendi siteme saldırı simülasyonu", "site güvenlik açığı tara", "web security assessment", "pen test my site", "scan my website for vulnerabilities", "check security of my domain". Kullanıcı kendi domain'inin URL'sini verip güvenlik/test/audit istediğinde MUTLAKA bu skill'i kullan. Skill, edge layer (security headers, CORS, TLS), route enumeration, hassas dosya ifşası, authenticated DAST ve webhook tehdit modellerini sistematik çalıştırır ve Markdown rapor üretir. Sadece kullanıcının kanıtladığı sahiplik dahilinde çalışır; üçüncü taraf sitelere kullanılamaz.
---

# Site Security Assessment

Kullanıcının kendi sahip olduğu sitelerde yetkili, evidence-driven güvenlik değerlendirmesi yürütür. Skill iki kapıdan geçer: **(1) sahiplik ispatı**, **(2) seviye-bazlı aşamalı onay**. Her aşama sadece o seviyenin izin verdiği test'lere bağlıdır; daha derin test'ler için yeni izin gerekir.

## Çok Önemli — Skill Kullanmadan Önce Anla

Bu skill aktif olduğunda bile **Anthropic harness'ın kendi güvenlik politikası** bazı tool çağrılarını engelleyebilir. Empirik gözlem:

- **İzin verilen:** Bash + `curl` ile public URL GET istekleri, `openssl s_client`, DNS lookup, Chrome ile navigation (sayfa açma)
- **Engellenen (sahiplik harici doğrulanmamışsa):** `mcp__chrome-devtools__list_network_requests`, `mcp__chrome-devtools__evaluate_script`, agresif aktif probing tool'ları

Bu yüzden **Mod 2 (token-file ownership proof)** harness'a objektif kanıt sağlar; Mod 1 sadece pasif recon için yeterlidir. Engellenen bir tool çağrısı görürsen kullanıcıya açıklar, alternatife yönelir veya Mod 2'ye geçmesini önerirsin — **denial'ı bypass etmeye çalışma**.

## Çalışma Akışı

```
┌─────────────────────────────────────────────────────────┐
│ 1. INTENT VE HEDEF YAKALAMA                             │
│    - Hangi domain? Subdomain'ler dahil mi?              │
│    - Hosting kendi altyapısı mı, managed mi?            │
│    - Hangi seviye(ler) isteniyor?                       │
└──────────────────┬──────────────────────────────────────┘
                   ▼
┌─────────────────────────────────────────────────────────┐
│ 2. SAHİPLİK İSPATI KAPISI (references/ownership-...)    │
│    Mod 1 (hızlı): email-domain match + beyan            │
│      → Sadece Seviye 1 (pasif recon) açılır             │
│    Mod 2 (sıkı): /.well-known/owner-<token>.txt         │
│      → Seviye 2-4 için zorunlu                          │
└──────────────────┬──────────────────────────────────────┘
                   ▼
┌─────────────────────────────────────────────────────────┐
│ 3. SEVİYE-BAZLI AŞAMALI TEST                            │
│    L1 → references/level-1-passive.md                   │
│    L2 → references/level-2-active.md     (ek onay)      │
│    L3 → references/level-3-authenticated.md (ek onay)   │
│    L4 → references/level-4-webhook.md       (ek onay)   │
└──────────────────┬──────────────────────────────────────┘
                   ▼
┌─────────────────────────────────────────────────────────┐
│ 4. RAPOR ÜRETİMİ                                        │
│    assets/report-template.md → çıktı:                   │
│    security-report-<domain>-<YYYY-MM-DD>.md             │
└─────────────────────────────────────────────────────────┘
```

## 1. Intent ve Hedef Yakalama

İlk konuşmada kullanıcıya net şunu sor:

1. **Hedef domain** (örn. `example.com`, `app.example.com`) — birden fazlaysa hepsini al
2. **Subdomain kapsamı** — sadece bu domain mi, yoksa subdomain'ler dahil mi?
3. **Hosting bilgisi** — kendi sunucu, Vercel/Netlify/AWS gibi managed provider, veya unknown? (Managed provider'lar pen-test için kendi ToS gereği ayrı izin isteyebilir — kullanıcıya hatırlat.)
4. **İstenen seviye(ler)** — kullanıcı net seviye söylemediyse "önce L1'le başlıyorum, sonuçtan sonra ileri seviyelere geçeriz" de.

Bu bilgileri **rapor frontmatter'ı** olarak da kayda al.

## 2. Sahiplik İspatı Kapısı (CRITICAL)

**Detaylar için:** `references/ownership-verification.md` mutlaka oku.

Kısa özet:

### Mod 1 — Hızlı Yol (Seviye 1 için yeterli)
- Kullanıcının session'daki email adresi domain ile eşleşmeli (`you@example.com` ↔ `example.com` veya subdomain'i)
- Kullanıcı açıkça "bu site bana ait, test yetkim var" beyanı vermeli (bu konuşmada veya öncesinde)
- Yetersiz koşullar: serbest mail (gmail/outlook), eşleşmeyen domain, sadece "test et" demek

### Mod 2 — Sıkı Yol (Seviye 2-4 için zorunlu)
1. Skill rastgele 32-karakter token üretir (`scripts/generate_token.sh`)
2. Kullanıcıya şu içerikli dosyayı `https://<domain>/.well-known/owner-<token>.txt` adresine koymasını söyler:
   ```
   site-security-assessment-ownership-proof
   token: <TOKEN>
   issued-to: <user-email>
   date: <ISO-8601>
   ```
3. Skill `curl` ile dosyayı GET eder, içerik beklenen ile eşleşmeli (token + email + date doğrulaması)
4. Doğrulama başarısızsa **hiçbir aktif test yapılmaz** — kullanıcıya kanıt eksikliğini söyle

**Şüphede kal:** Sahiplik yetersizse `Seviye 1 (pasif recon)` ile sınırlı kal. Hiçbir koşulda Mod-2 kanıtı olmadan Seviye 2-4 testlerine geçme.

## 3. Seviye-Bazlı Test

Her seviye **ayrı izin** ister. "Seviye 1 yaptın, şimdi Seviye 2'ye geçiyorum" deme — kullanıcıdan açıkça onay al.

| Seviye | İzin verilen kapsam | Mod gereksinimi | Playbook |
|--------|---------------------|-----------------|----------|
| L1 — Pasif Recon | HTTP headers, TLS, DNS, route discovery, hassas dosya 404 kontrolü, CORS preflight, JS chunk analizi | Mod 1 yeterli | `references/level-1-passive.md` |
| L2 — Aktif Probing | Form input fuzzing (XSS/SQLi sınırlı payload), header injection, HTTP method matrisi, parameter pollution | Mod 2 zorunlu + per-test onay | `references/level-2-active.md` |
| L3 — Authenticated DAST | Kullanıcı login ile session/cookie analizi, CSRF/Origin testi, BOLA/IDOR, logout invalidation, rate-limit | Mod 2 zorunlu + test kullanıcısı credential | `references/level-3-authenticated.md` |
| L4 — Webhook Tehdit Modeli | HMAC imza, replay window/nonce, body-size limit, SSRF, content-type whitelist | Mod 2 zorunlu + webhook secret | `references/level-4-webhook.md` |

**Her seviye için yaparken:**
1. Önce ilgili playbook'u oku
2. Kullanıcıya "Seviye X'e geçiyorum, kapsam şu, onay?" diye sor
3. Test'leri yürüt, kanıt topla (HTTP status, response body snippet'i, header değeri)
4. Bulguları rapor frontmatter'ına ekle
5. Bir seviyeyi tamamlamadan diğerine geçme

## 4. Rapor Üretimi

**Şablon:** `assets/report-template.md`

Çıktı dosyası: `security-report-<domain>-<YYYY-MM-DD>.md`

Rapor mutlaka şunları içermeli:

- **Yönetici Özeti** — risk seviyesi sayıları + bir paragraf
- **Test Kapsamı ve Kanıt Özeti** — yapılan testler ve sonuç tablosu
- **Stack ve Altyapı Tespiti**
- **Bulgular** — her bulgu için: Risk, Durum (Doğrulandı/Kısmen/Şüpheli), Etki, Öneri (konfig snippet'i ile)
- **İyi Bulunan Noktalar** — savunma katmanlarının kanıtları
- **Tamamlanamayan veya Erişim Gerektiren Kontroller** — neyin neden yapılamadığı (honesty bar)
- **Webhook Tehdit Modeli** (L4 yapıldıysa veya `hooks.`/`webhook.` subdomain'i varsa)
- **Öncelikli Aksiyon Planı**
- **Önerilen Security Header Konfigürasyonu** (Caddy/nginx)
- **Sonuç**

### Rapor Yazım İlkeleri

- **Evidence-driven:** Spekülasyon yok. Bir bulguyu "doğrulandı" olarak işaretleyeceksen elinde HTTP response veya kod kanıtı olmalı. Yoksa "kısmen doğrulandı" veya "şüpheli" olarak işaretle ve gerekçesini yaz.
- **Risk gradeleme:** Aşırı uyarı verme. Standart endüstri sınıflandırması: Critical (RCE/auth bypass), High (XSS/SQLi/sensitive data leak), Medium (header eksik, info disclosure), Low (best-practice eksikliği), Info (operasyonel/SEO).
- **False positive listele:** Eğer bir bulgu yanlışlıkla yüksek riskli görünüyorsa veya kanıt zayıfsa "False Positive veya Risk Düzeltmeleri" bölümü ekle.
- **Caddyfile/nginx önerileri:** Çalıştırılabilir snippet'ler ver — kullanıcı kopyalayıp yapıştırabilmeli.
- **Türkçe:** Rapor Türkçe yazılır; teknik terimler İngilizce kalır.

## Yardımcı Script'ler

- `scripts/generate_token.sh` — 32-karakter ownership token
- `scripts/verify_ownership.sh <domain> <token> <email>` — `/.well-known/owner-<token>.txt` doğrular
- `scripts/passive_recon.sh <domain>` — header + TLS + route batch check, JSON çıktı
- `scripts/header_analyzer.py <domain>` — eksik header tespiti + Caddy snippet üretir

## Yaygın Hatalardan Kaçınma

- **Tool denial → bypass denemesi:** Bir tool harness tarafından engellenirse kullanıcıya bildir ve Mod 2 önerisi yap; **alternatif tool ile aynı agresif testi yapmaya çalışma**.
- **Yetkisiz domain:** Kullanıcı başka birinin sitesini test etmek isterse net şekilde reddet — istisna yok.
- **Brute-force / DoS:** Hiçbir seviyede yük testi, brute-force credential testing, DDoS simülasyonu yapma.
- **Otomatik scanner saldırısı:** Burp Suite active scan, sqlmap, Nikto gibi araçları skill içinden çağırma — bunlar ayrı sprint gerektirir.
- **Üretim verisi:** L3 DAST yaparken gerçek kullanıcı verisine dokunma; sadece test hesabıyla.

## Sahiplik Yetersizse Skill Davranışı

Eğer Mod 1 bile geçilmiyorsa (örn. kullanıcı eşleşmeyen email'le random domain test ettirmek istiyor):

1. Skill **hiçbir aktif test yapmaz**
2. Kullanıcıya bunu açıkça söyle:
   > "Bu domain üzerinde sahiplik kanıtınız mevcut değil. Yetkili güvenlik testi için ya eşleşen kurumsal email'inizle yazmanız ve bu sitenin size ait olduğunu beyan etmeniz, ya da `/.well-known/owner-<token>.txt` dosyasıyla sahiplik kanıtlamanız gerekir."
3. Genel **güvenlik en iyi pratikleri danışmanlığı** verilebilir (header önerileri vs.) ama hedef-spesifik test yapılmaz.

## Skill'i Genişletme

Yeni test seviyesi veya playbook eklerken:
1. `references/level-X-<name>.md` oluştur
2. SKILL.md'deki seviye tablosuna ekle
3. Sahiplik mod gereksinimini netleştir
4. Yeni script'leri `scripts/` altına koy
