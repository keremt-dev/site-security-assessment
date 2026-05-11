# Seviye 2 — Aktif Probing

**Mod gereksinimi:** Mod 2 ZORUNLU (token-file ownership proof).
**Ek onay:** Her test kategorisi için ayrı kullanıcı onayı.
**İntrusivelik:** Orta — sunucu loglarında "şüpheli istek" görünebilir.
**Süre:** ~15-30 dakika.

## Önce Oku

Bu seviyenin amacı **input validation, header parsing, method handling** gibi server-side davranışları kontrol etmek. **Sömürü değil tespit** — payload'lar sınırlı, sadece davranışı gözlemlemek için.

Eğer bir testin sunucuyu yorabileceği şüphesi varsa **staging environment** öner. Üretimde çalıştırılacaksa kullanıcıyla rate konusunda anlaş (örn. saniyede 1-2 istek).

## Sahiplik Doğrulama Tekrarı

Seviye 1'den geçtiğin ve Mod 2 token'ı doğrulandığını **bu oturumda** teyit et. 24 saatten eskiyse yeniden doğrula.

## Test Kategorileri

### 2.1 HTTP Method Matrisi

Her endpoint için tüm metotları dene:

```bash
for method in GET POST PUT PATCH DELETE OPTIONS HEAD TRACE CONNECT; do
  echo -n "$method $endpoint: "
  curl -s -o /dev/null -w "%{http_code}\n" -X $method --max-time 8 https://<domain>$endpoint
done
```

**Beklenen:**
- Tanımsız metot → 405 Method Not Allowed (`Allow:` header'ı geçerli metotları listemeli)
- TRACE → 405 (XST koruması)
- CONNECT → 405

**Anomali:**
- POST/PUT/DELETE 200 dönüyor ama auth olmayan endpoint'te → broken access control
- TRACE 200 + body echo → klasik XST
- 500 → yakalanmamış hata; logda bilgi sızıntısı olabilir

### 2.2 Header Injection

Test header'ları:

```bash
# X-Forwarded-For ile IP spoofing
curl -sI -H "X-Forwarded-For: 127.0.0.1" --max-time 8 https://<domain>/admin
curl -sI -H "X-Forwarded-Host: evil.example" --max-time 8 https://<domain>/

# Host header injection (password reset URL'leri için kritik)
curl -sI -H "Host: evil.example" --max-time 8 https://<domain>/forgot-password

# Cache poisoning
curl -sI -H "X-Forwarded-Proto: http" --max-time 8 https://<domain>/
```

**Bak:**
- Response body veya redirect Location header'ında attacker host yansıyor mu?
- Cache key'e attacker header dahil ediliyor mu (`Vary:` veya `X-Cache:`)
- IP-based access control X-Forwarded-For ile bypass ediliyor mu?

### 2.3 Parameter Pollution

```bash
curl -s "https://<domain>/api/auth/login?email=a@b.com&email=evil@x.com" --max-time 8
curl -s -X POST "https://<domain>/api/auth/login" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "email=a@b.com&email=evil@x.com" --max-time 8
```

Sunucu hangi değeri kullanıyor? İkinci/farklı parser'lar bypass yaratabilir.

### 2.4 Input Validation Probing (Sınırlı Payload)

**Önemli:** Sadece davranışı görmek için **bir-iki payload** dene. Otomatik fuzzing değil.

#### Reflected XSS canary

```bash
canary='<script>__SECURITY_TEST_CANARY__</script>'
encoded=$(python -c "from urllib.parse import quote; print(quote('$canary'))")

# Search query
curl -s --max-time 8 "https://<domain>/search?q=$encoded" | grep -c "__SECURITY_TEST_CANARY__"

# Path param
curl -s --max-time 8 "https://<domain>/products/$encoded"
```

**Bak:** Canary HTML body'sinde **escape edilmeden** geri yansıyor mu? Bulursan kanıtı (curl çıktısının ilgili satırı) topla, **sömürü yapma**.

#### SQLi canary (sadece error-based)

```bash
curl -s --max-time 8 "https://<domain>/api/users?id=1'" | grep -iE "sql|syntax|mysql|postgres|sqlite|odbc"
```

500 + SQL error mesajı → potansiyel SQLi (kanıt). Daha fazla payload deneme; raporda "potansiyel, derin DAST gerekir" diye işaretle.

#### Open redirect

```bash
curl -sI --max-time 8 "https://<domain>/login?next=https://evil.example/"
curl -sI --max-time 8 "https://<domain>/redirect?url=//evil.example"
```

Location header attacker domain'e yönlendiriyor mu?

### 2.5 Rate-Limit Tespiti (Sınırlı)

**Üretimde değil — sadece staging için.**

Login endpoint'e 20-30 istek gönder ve davranışı gözle:

```bash
for i in {1..30}; do
  curl -s -o /dev/null -w "%{http_code}\n" -X POST \
    -H "Content-Type: application/json" \
    -d '{"email":"test@example.com","password":"wrong"}' \
    --max-time 5 https://<domain>/api/auth/login
  sleep 0.5
done | sort | uniq -c
```

**Beklenen:** Bir noktada 429 Too Many Requests veya account lockout (401/403 + lockout mesajı).
**Endişe:** Hep 401, hiç rate-limit yok.

> Bu test için ek kullanıcı onayı şart; üretimde **yapma**.

### 2.6 Directory/File Brute-Force (Sınırlı)

Yaygın 50-100 maddelik liste (skill `scripts/passive_recon.sh` ile zaten kapsanan dosyaların üstüne):

```
admin/
admin/login
adminer
console
debug
test
testing
staging
dev
backup/
backups/
old/
v1/
v2/
api/v1/users
api/internal
api/private
.git/HEAD
.svn/entries
WEB-INF/web.xml
```

**Yapma:** SecLists big-dirs gibi 10k+ wordlist — bu DoS sayılır.

### 2.7 Response Time Side-Channel (Login)

Aynı kullanıcıyla doğru-yanlış şifre arasında **istatistiksel olarak anlamlı** time fark var mı? Username enumeration belirtisi.

```bash
# Mevcut kullanıcı (kullanıcı sana test mailini verdi)
for i in {1..10}; do
  curl -s -o /dev/null -w "%{time_total}\n" -X POST \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"$TEST_EMAIL\",\"password\":\"wrong\"}" \
    --max-time 5 https://<domain>/api/auth/login
done

# Olmayan kullanıcı
for i in {1..10}; do
  curl -s -o /dev/null -w "%{time_total}\n" -X POST \
    -H "Content-Type: application/json" \
    -d '{"email":"definitely-not-real-9183@nowhere.example","password":"wrong"}' \
    --max-time 5 https://<domain>/api/auth/login
done
```

Mean time fark >50ms ise raporda "şüpheli username enumeration via timing" olarak işaretle.

## Çıktı

Seviye 1'in tablo formatında ek satırlar:

| Kontrol | Sonuç | Bulgu Kodu |
|---------|-------|------------|
| HTTP method matrisi `/api/users` | PUT/DELETE → 401 | OK |
| Host header injection | Reset link Host'a göre değişmiyor | OK |
| Reflected XSS canary `/search` | Canary HTML-escape ediliyor | OK |
| SQL error probing `/api/users?id=1'` | 400 generic error | OK |
| Open redirect `/login?next=` | Sadece relative path kabul | OK |
| Login rate-limit (staging) | 5 istekten sonra 429 | OK |
| Login timing diff | Fark <20ms (gürültü içinde) | OK |

## Yapma Listesi

- ❌ sqlmap, XSStrike, kxss gibi otomatik tool'lar
- ❌ Üretimde rate-limit testi (kullanıcı izni olsa bile staging tercih edilir)
- ❌ Gerçek kullanıcı hesabıyla deneme (test hesabı kullan)
- ❌ Brute-force credential testing (rockyou.txt vb.)
- ❌ Geniş wordlist directory brute-force
