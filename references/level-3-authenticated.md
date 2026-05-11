# Seviye 3 — Authenticated DAST

**Mod gereksinimi:** Mod 2 ZORUNLU + **test kullanıcısı credential'ı**.
**İntrusivelik:** Yüksek — gerçek session açar, gerçek API çağrıları yapar.
**Süre:** ~30-60 dakika.

## Önce Oku

Bu seviyede skill **gerçek bir test hesabıyla** sisteme login olur ve authenticated yüzeyi tarar. Mutlaka:

1. **Test hesabı** (üretim verisine dokunmayan, izole bir kullanıcı/tenant)
2. **Read/write kapsamının onaylanması** — sadece read mi, yoksa state-changing test'ler de mi?
3. **Üretim mi staging mi?** Staging tercihen.
4. **BOLA/IDOR testi için 2 test hesabı** önerilir (iki farklı tenant/rol)

Test hesabı bilgilerini **session-only** olarak ele al; kullanıcı şifresini hiçbir dosyaya yazma.

## Sahiplik + Onay Tekrarı

- Mod 2 token-file bu oturumda doğrulanmış olmalı
- Kullanıcı açıkça "Seviye 3 testlerini başlat" demiş olmalı
- Kullanıcı credential'ı bu konuşmada vermiş olmalı (skill saklamaz)

## Test Kategorileri

### 3.1 Login Akışı + Session Cookie Analizi

```bash
# Login at
RESP=$(curl -sD - -c /tmp/cookies.txt -X POST \
  -H "Content-Type: application/json" \
  -d "{\"email\":\"$TEST_EMAIL\",\"password\":\"$TEST_PASS\"}" \
  --max-time 10 \
  https://<domain>/api/auth/login)

echo "$RESP" | head -20
echo "--- Set-Cookie analizi ---"
grep -i "^set-cookie:" <<< "$RESP"
echo "--- Cookie store ---"
cat /tmp/cookies.txt
```

**Kontrol:**
- `HttpOnly` flag var mı?
- `Secure` flag var mı?
- `SameSite=Lax` veya `Strict` (None ise CSRF riski)
- `Path=/` ve makul `Max-Age`/`Expires`
- Cookie değeri JWT mi (`eyJ...`) yoksa opaque session ID mi?
- Multiple cookies — refresh token ayrı mı?

**JWT ise:**
```bash
# JWT payload decode (sadece header + payload, signature doğrulanmaz)
echo "$JWT" | cut -d. -f2 | base64 -d 2>/dev/null | python -m json.tool
```

Kontrol:
- `alg: none` → kritik açık
- `alg: HS256` ile kısa secret → brute-force riski (hashcat ile offline test, sadece staging)
- `exp` (expiry) makul mü? (Çok uzun → çalınmış token uzun süre geçerli)
- `iat` (issued-at) doğru mu?
- Hassas veri (email, role) açıkta mı?

### 3.2 Logout Invalidation

```bash
# Logout endpoint çağır
curl -sb /tmp/cookies.txt -X POST --max-time 10 https://<domain>/api/auth/logout

# Sonra aynı cookie ile yine korumalı endpoint'e iste
curl -sb /tmp/cookies.txt --max-time 10 https://<domain>/api/users
```

**Beklenen:** Logout sonrası cookie geçersiz, ikinci istek 401.
**Endişe:** Logout sonrası cookie hala geçerli → server-side session invalidation yok.

### 3.3 Session Rotation

Login → korumalı sayfa → tekrar login. İkinci login farklı bir session token üretiyor mu? (Üretmiyorsa session fixation riski.)

### 3.4 CSRF / Origin Doğrulama

Authenticated state-changing endpoint için cross-origin istek simüle et:

```bash
curl -sb /tmp/cookies.txt -X POST \
  -H "Origin: https://evil.example" \
  -H "Referer: https://evil.example/" \
  -H "Content-Type: application/json" \
  -d '{"name":"csrf-test"}' \
  --max-time 10 \
  https://<domain>/api/users/me
```

**Beklenen:**
- 403 (Origin reddi) veya 401 (CSRF token eksik)
- veya SameSite=Strict cookie tarayıcıyı engellerdi (curl'da görünmez — bunu raporda belirt)

**Endişe:** 200 + işlem gerçekleşiyor → CSRF açığı.

Skill'in `Origin` ve `Referer` header'larını farklı kombinasyonlarda dene:
- Sadece `Origin: evil.example`
- Sadece `Referer: evil.example`
- Hiç `Origin`/`Referer` yok
- `Origin: null`

### 3.5 BOLA / IDOR (2 test hesabı varsa)

User A ile bir kaynak oluştur (örn. proje, dosya), id'sini al. Sonra User B'nin session'ıyla User A'nın kaynağına eriş:

```bash
# A'nın token'ıyla kaynak oluştur
curl -sb /tmp/cookies_A.txt -X POST -H "Content-Type: application/json" \
  -d '{"name":"my-secret-project"}' \
  https://<domain>/api/projects
# response: {"id":"proj-12345", ...}

# B'nin token'ıyla A'nın kaynağına eriş
curl -sb /tmp/cookies_B.txt https://<domain>/api/projects/proj-12345
```

**Beklenen:** 403 veya 404 (kaynak görünmüyor).
**Endişe:** 200 + A'nın verisi → BOLA/IDOR açığı.

Aynı testi şu varyasyonlarla yap:
- GET (read)
- PATCH (update)
- DELETE
- Nested resource (`/api/projects/<A-id>/files/<A-file-id>`)

### 3.6 Mass Assignment

POST/PATCH endpoint'lere normalde göndermeyeceğin alanları gönder:

```bash
curl -sb /tmp/cookies.txt -X PATCH \
  -H "Content-Type: application/json" \
  -d '{"name":"new","role":"admin","tenant_id":"other-tenant","is_verified":true}' \
  https://<domain>/api/users/me
```

**Beklenen:** Sadece tanımlı alan güncelleniyor; `role`, `tenant_id`, `is_verified` ignore.
**Endişe:** `role` admin'e güncellenebiliyor → privilege escalation.

### 3.7 Privilege Escalation

Düşük yetkili kullanıcı admin endpoint'lerine istek atsın:

```bash
# Normal user cookie ile
curl -sb /tmp/cookies.txt https://<domain>/api/admin/users
curl -sb /tmp/cookies.txt https://<domain>/api/admin/audit-log
```

**Beklenen:** 403 Forbidden.

### 3.8 Hassas Veri Yanıtta Sızıntısı

Authenticated API response'larını dikkatle oku:
- Başka kullanıcıların email/telefon/internal id'leri görünüyor mu?
- Password hash response'a kazara dahil edilmiş mi?
- Internal flags (`is_admin`, `failed_login_count`, `verification_token`) açıkta mı?
- Database stack trace, internal path, secret env vars hata mesajında mı?

### 3.9 Logout / Şifre Değiştirme → Session Invalidation

Kullanıcı şifresini değiştirdiğinde diğer aktif session'lar invalidate ediliyor mu?

```bash
# Session 1: login → token A
# Session 2: aynı kullanıcı, başka cihazdan → token B
# Token A ile şifre değiştir
# Token B hala geçerli mi? -> geçerliyse "session invalidation on password change yok" bulgusu
```

### 3.10 Rate-Limit Authenticated

Login sonrası yüksek hızda istek atınca rate-limit devreye giriyor mu? Per-user mi yoksa per-IP mi?

```bash
for i in {1..50}; do
  curl -sb /tmp/cookies.txt -o /dev/null -w "%{http_code}\n" \
    --max-time 5 https://<domain>/api/users/me
done | sort | uniq -c
```

Hep 200 ise rate-limit yok (DoS riski).

## Çıktı

Bulguları rapor formatında:

| Kontrol | Sonuç | Risk |
|---------|-------|------|
| Cookie HttpOnly+Secure+SameSite | ✅ Hepsi set | OK |
| Logout invalidation | Server-side invalidate | OK |
| CSRF Origin check | 403 evil origin | OK |
| BOLA — User B → User A project | 403 Forbidden | OK |
| Mass assignment — role field | Ignore | OK |
| Privilege escalation — /api/admin | 403 | OK |
| Session invalidation on password change | ❌ Eski token hala geçerli | M-X |

## False Positive Guard — Bunları Finding Sayma

| Gözlem | Niye finding değil |
|--------|---------------------|
| **Login formunda görünür hidden CSRF input yok** | Modern SPA + Bearer/JWT veya `SameSite=Lax/Strict` cookie pattern'i hidden CSRF input'u **gerektirmez**. Bu tek başına bulgu değildir. CSRF açığı iddiası için authenticated test'te (3.4) `Origin: evil.example` ile state-changing endpoint çağrılır ve **işlem gerçekleşirse** o zaman finding'dir. Form HTML'inde input görmek/görmemek kanıt değildir. |
| **JWT içinde email/role görünmesi** | Kullanıcı kendi token'ında kendi bilgisini görüyor — hassas leak değil. Asıl risk başka kullanıcının token'ı eline geçtiğinde role yükseltilebiliyor mu (`alg: none`, weak secret) — onu test et. |
| **Cookie `Secure` flag eksik ama site sadece HTTPS** | Hâlâ best-practice eksikliği (Low) ama HSTS varsa pratik etki minimum. Yüksek değil. |
| **Logout sonrası cookie hâlâ tarayıcıda var** | Cookie tarayıcıdan **silinmemesi** sorun değil; **server-side session invalidate edildiyse** OK. Test: logout sonra aynı cookie'yle korumalı endpoint'e iste — 401 dönüyorsa finding yok. |
| **Rate-limit 100 istek sonrası devreye giriyor** | Düşük eşik tartışmalı ama mevcut olması başlı başına iyi. Hiç olmaması Orta risk. |
| **Generic error mesajları (`Invalid credentials`)** | Doğru pattern — username enumeration'ı zorlaştırır. Specific mesaj (`User not found` vs `Wrong password`) finding olur. |

## Yapma Listesi

- ❌ Gerçek kullanıcı verisini değiştirme (sadece test hesabı/tenant)
- ❌ Üretim DB'sine state-changing test (DELETE, DROP simulation vb.)
- ❌ Test hesabını skill dışına sızdırma (chat dışı kaydetme, log'a yazma)
- ❌ JWT secret crack denemesi üretimde (offline staging'de OK)
