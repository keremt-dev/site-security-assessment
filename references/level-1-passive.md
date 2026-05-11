# Seviye 1 — Pasif Reconnaissance

**Mod gereksinimi:** Mod 1 yeterli.
**İntrusivelik:** Düşük — site sadece normal bir tarayıcı kadar trafik görür.
**Süre:** ~5-10 dakika.

## Amaç

Edge layer (HTTP headers, TLS, DNS), public route discovery, hassas dosya ifşası ve client-side bilgi sızıntısı dahil **non-intrusive gözlem** yapmak. Saldırgan açısından "ilk bakışta görünen" yüzeyi haritalamak.

## Yapılacaklar Listesi (Checklist)

### 1.1 HTTP Response Header Analizi

```bash
curl -sI -L --max-time 15 https://<domain>/
```

Aranan eksik header'lar:
- `Strict-Transport-Security` (HSTS)
- `Content-Security-Policy` veya `Content-Security-Policy-Report-Only`
- `X-Frame-Options` veya CSP `frame-ancestors`
- `X-Content-Type-Options: nosniff`
- `Referrer-Policy`
- `Permissions-Policy`
- `Cross-Origin-Opener-Policy`
- `Cross-Origin-Resource-Policy`

Aranan kaldırılması önerilen header'lar:
- `X-Powered-By` (framework fingerprinting)
- `Server` (web sunucu versiyonu)
- `X-AspNet-Version`, `X-AspNetMvc-Version`
- `X-Runtime`, `X-Generator`, `X-Drupal-Cache` vb. framework-specific
- `X-Nextjs-*` (Next.js iç davranışı)

Aynı kontrol authenticated görünen rotalar için de tekrar edilmeli (`/login`, `/dashboard`, `/admin`, `/settings`, `/api/health` vb.) — bazı projelerde header'lar sadece bazı path'lerde set ediliyor.

### 1.2 TLS / Sertifika İncelemesi

```bash
echo | timeout 10 openssl s_client -connect <domain>:443 -servername <domain> 2>/dev/null \
  | openssl x509 -noout -issuer -subject -dates -ext subjectAltName
```

Kontrol et:
- Geçerlilik tarihi (notBefore, notAfter)
- Issuer (Let's Encrypt, DigiCert, sektör trust'ı)
- SAN (Subject Alternative Name) — hangi domain'ler kapsanıyor
- Yenileme yaklaştı mı (30 günden az kaldıysa not düş)

İsteğe bağlı: SSL Labs benzeri puanlama için manuel `nmap --script ssl-enum-ciphers -p 443 <domain>` çalıştırılabilir (zaman alır).

### 1.3 DNS / IP

```bash
nslookup <domain>
# veya
dig +short <domain> A AAAA MX TXT
```

Notla:
- IP nereye işaret ediyor (kurumsal range, cloud provider, CDN)
- IPv6 var mı
- `MX` kayıtları (email altyapısı tahmini için)
- `TXT` (SPF, DMARC, DKIM, security.txt, ownership tokens — başkasının)

### 1.4 HTTP/HTTPS Davranışı

```bash
# Port 80 davranışı — HTTPS redirect var mı?
curl -sI --max-time 10 http://<domain>/
```

Bekleneenler:
- 301/302 → HTTPS (iyi)
- Timeout / connection refused (de kabul edilebilir; HSTS preload'la birlikte)
- 200 plain HTTP üzerinden içerik döndürmek → **kötü** (SSL stripping riski)

### 1.5 HTTP Method Kontrolü

```bash
curl -sI -X OPTIONS --max-time 10 https://<domain>/
curl -sI -X TRACE   --max-time 10 https://<domain>/
```

`OPTIONS` → 405 ile `Allow:` header'ı bekleniyor.
`TRACE` → 405 olmalı; 200 ise XST riski; 500 ise yakalanmamış hata.

### 1.6 Hassas Dosya/Yol Kontrolü (Sadece HEAD/GET, body okumadan)

Liste (skill `scripts/passive_recon.sh` ile batch çalıştırır):

```
robots.txt
sitemap.xml
.well-known/security.txt
.env
.env.local
.env.production
.git/config
.git/HEAD
.DS_Store
package.json
package-lock.json
yarn.lock
pnpm-lock.yaml
next.config.js
nuxt.config.js
vite.config.js
webpack.config.js
config.json
config.yml
swagger
swagger.json
openapi.json
graphql
api/swagger
api/docs
server-status
admin
phpmyadmin
wp-admin
wp-login.php
.htaccess
backup.zip
backup.tar.gz
backup.sql
db.sql
dump.sql
```

Her birinin sonucunu kaydet. **404'ler iyi**; 200/403 ile döndüğünde detaya gir.

### 1.7 Route Discovery (Public Sayfalar)

Yaygın SPA rotaları:

```
/, /login, /signup, /register, /forgot-password, /reset-password
/dashboard, /profile, /settings, /account
/users, /admin, /me
/api, /api/health, /api/v1, /api/auth, /api/users
/hooks, /webhooks, /webhook
```

Her birinin HTTP status + content-type kaydet. **200 anonim sayfalar şüpheli** — gerçek veri mi yoksa SSR shell mi kontrol et.

Eğer SSR shell ise (Next.js gibi): `curl -s` ile body al, `<title>`, `<h1>`, ve `unauthorized|forbidden|sign in` benzeri uyarı metinlerini grep et. Shell ise data API tarafından korunduğu için gerçek veri sızıntısı değil; ama route enumeration kolaylaşıyor.

### 1.8 API Auth Gating Kontrolü

Public client chunk'larında veya direkt deneme ile yaygın API endpoint'leri:

```bash
for ep in api/users api/auth/login api/auth/session api/auth/me; do
  curl -s -o /dev/null -w "%{http_code} $ep\n" --max-time 8 https://<domain>/$ep
done
```

**Beklenen:** 401/403 (auth required) veya 404 (yok). **İstenmeyen:** 200 ile data dönmesi.

### 1.9 CORS Preflight Kontrolü

```bash
curl -sI -X OPTIONS \
  -H "Origin: https://evil.example" \
  -H "Access-Control-Request-Method: POST" \
  -H "Access-Control-Request-Headers: content-type,authorization" \
  --max-time 10 \
  https://<domain>/api/auth/login
```

Aranan kötü pattern'ler:
- `Access-Control-Allow-Origin: *` + `Access-Control-Allow-Credentials: true` (yasak kombo)
- `Access-Control-Allow-Origin` attacker origin'i (`https://evil.example`) reflect ediyor → kötü
- `Access-Control-Allow-Origin: null` → kötü (sandboxed iframe'lerle sömürülebilir)

İyi pattern: ACAO ya hiç dönmüyor ya da sadece allowlist'teki origin'i dönüyor.

### 1.10 Client-Side Chunk Analizi

Mod 1'de **navigation izinli**. Sayfa yüklenip view-source ile:
- `<script src="...">` linkleri tara
- İçinde sızdırılmış API key, secret, internal endpoint var mı (regex'ler):
  - `(?i)(api[_-]?key|secret|token|password)\s*[:=]\s*['"][a-z0-9]{16,}['"]`
  - `https?://[^/]*\.(internal|local|corp)\.`
  - AWS keys: `AKIA[0-9A-Z]{16}`
  - JWT: `eyJ[a-zA-Z0-9_-]+\.eyJ[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+`
- Beklenmedik domain'lere outbound çağrı (`window.location`, `fetch(`, `XMLHttpRequest`)
- `console.log` ile bilgi sızdırma (development debug kalmış mı)

### 1.11 Cookie Politikası (Pre-login)

Anasayfayı çek, `Set-Cookie` varsa flag'leri incele:
- `HttpOnly` (JS okuyamasın)
- `Secure` (sadece HTTPS)
- `SameSite=Lax` veya `Strict`
- `Path=/` ve `Max-Age` makul

**Not:** Session cookie'sini görmek için login gerekiyor → Seviye 3.

### 1.12 Certificate Transparency Lookup (Subdomain Discovery)

```bash
curl -s "https://crt.sh/?q=%25.<domain>&output=json" | \
  python -c "import json,sys; print('\n'.join(sorted(set(x['name_value'] for x in json.load(sys.stdin)))))"
```

Bilinmeyen subdomain'leri bul. Kullanıcıya "bu liste tanıdık mı?" diye sor — unutulmuş eski environment'lar (staging, dev, eski uygulamalar) sızıntı yüzeyi olabilir.

## Çıktı

Her kontrolün sonucunu Markdown tablosuna kaydet:

| Kontrol | Sonuç | Bulgu Kodu |
|---------|-------|------------|
| Security header kontrolü | HSTS, CSP, XFO eksik | H-1 |
| TRACE method | 500 dönüyor | M-1 |
| TLS sertifika | Geçerli, LE, 80 gün kaldı | OK |
| Hassas dosya `.env` | 404 | OK |
| `/api/users` | 401 AUTH_SESSION_REQUIRED | OK |
| CORS preflight evil origin | ACAO dönmedi | OK |

Bu tablo doğrudan rapor `Test Kapsamı ve Kanıt Özeti` bölümüne gider.

## False Positive Guard — Bunları Finding Sayma

Tecrübeyle netleşmiş anti-pattern'ler. Aşağıdaki durumlar **güvenlik bulgusu değildir**; raporda **Bulgular** bölümüne yazılmaz. Eğer yine de not düşmek gerekiyorsa **Bilgi / Operasyonel** seviyesinde rapor edilir.

| Gözlem | Niye finding değil |
|--------|---------------------|
| **Port 80 timeout / connection refused / drop** | Bu **iyi** sonuç — sunucu HTTP plain'i hiç dinlemediği için SSL stripping yüzeyi yok. HSTS yokluğu ayrı bir bulgudur (H-1 kapsamında); port 80 drop'u tek başına H-2 olarak çıkarma. |
| **`robots.txt` veya `sitemap.xml` 404** | Operasyonel / SEO eksikliği. Güvenlik açığı değil. Olmaması route enumeration kolaylığı sağlamaz çünkü zaten path discovery başka yollarla yapılır. |
| **Sertifika 30+ gün geçerli** | Monitoring konusu. Caddy/cert-manager otomatik yenileme bekleniyor. Bulgu değil. |
| **TLS SAN tek domain (`CN=example.com`, no wildcard)** | Envanter/planlama notu. Tek-domain sertifika tek başına bir açık değildir; multi-SAN sadece subdomain genişlemesi planlanıyorsa gereklidir. |
| **`_next/static/chunks/*.js` content-hash isimleri** | Bunlar content-hash; Next.js iç versiyon imzası değil. Framework varlığı zaten `X-Powered-By` header'ından sızar (L-1 ile kapsanır). Chunk isimleri bağımsız bir info-leak değildir. |
| **SSR shell route (`/users`, `/settings`) anonim 200** | Veri korumalıysa (`/api/users` 401 dönüyorsa), bu doğrudan veri sızıntısı değildir. Sadece UI shell render ediliyor. M-2 olarak çıkarılabilir ama "veri sızdırıyor" iddiası kanıtsızdır — shell HTML'de tenant adı/rol/preload data **yoksa** risk düşüktür. |
| **`/.well-known/security.txt` 404** | RFC 9116 önerisi, ancak yokluğu bir açık değildir. L-1 düşük risk seviyesinde, operasyonel notla geçer. |
| **HTTP/3 (`h3=":443"`) advertise edilmiş** | Modern pattern, açık değil. |
| **`Cache-Control: public, max-age=31536000, immutable` static asset'lerde** | Modern doğru pattern. Cache poisoning riski hash'li URL'lerle minimum. |

**Önemli kural:** Bir bulguyu **Yüksek** veya **Kritik** sınıflandıracaksan elinde **somut exploit-path** kanıtı olmalı. "Header eksik → XSS olabilir" zinciri Yüksek değil Orta'dır (etki spekülatif). Sadece doğrudan sömürülen veya kitlesel etki kanıtı olan bulgular Yüksek/Kritik'tir.

## Yapma Listesi

- ❌ Aktif XSS/SQLi payload denemesi (Seviye 2)
- ❌ Login form'a credential gönderme (Seviye 3)
- ❌ Webhook endpoint'lerine payload (Seviye 4)
- ❌ Rate-limit testi (Seviye 2/3)
- ❌ Brute-force directory enumeration (whole gobuster wordlist) — kısa, yaygın liste OK
- ❌ Otomatik scanner (Nikto, Nuclei aktif template'leri, sqlmap) — bunlar ayrı sprint
