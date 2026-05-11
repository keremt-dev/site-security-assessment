# Seviye 4 — Webhook Tehdit Modeli

**Mod gereksinimi:** Mod 2 ZORUNLU + **webhook secret + endpoint listesi**.
**İntrusivelik:** Yüksek — gerçek webhook payload'larıyla deneme.
**Süre:** ~30-45 dakika.

## Önce Oku

Webhook receiver'lar standart kullanıcı session'ı yerine **paylaşılan secret + HMAC imza** ile çalıştığı için **ayrı bir tehdit modeli** gerektirir. Bu playbook sadece kullanıcının kontrol ettiği webhook endpoint'ler için.

`hooks.<domain>` veya `webhook.<domain>` gibi subdomain'ler güçlü ipuçlarıdır. Endpoint listesi yoksa skill kullanıcıya:

> "Webhook endpoint URL'leri nelerdir? (örn. `/api/webhooks/stripe`, `/hooks/github`). Her endpoint için sağlayıcı (Stripe/GitHub/Slack/...) ve test secret'ı gerekir."

## Sahiplik + Onay Tekrarı

- Mod 2 token-file doğrulanmış
- Kullanıcı Seviye 4 için onay vermiş
- Webhook secret'ı **test/staging secret'ı** olmalı, üretim secret'ı değil

## Test Matrisi

### 4.1 HMAC İmza Zorunluluğu

#### İmzasız POST

```bash
curl -sI -X POST -H "Content-Type: application/json" \
  -d '{"event":"test","data":{}}' \
  --max-time 10 \
  https://<domain>/api/webhooks/<provider>
```

**Beklenen:** 401/403 (imzasız reddedildi).
**Endişe:** 200 → imza zorunlu değil; herkes webhook tetikleyebilir.

#### Geçersiz imza

```bash
curl -sI -X POST \
  -H "Content-Type: application/json" \
  -H "X-Webhook-Signature: sha256=0000000000000000000000000000000000000000000000000000000000000000" \
  -d '{"event":"test"}' \
  --max-time 10 \
  https://<domain>/api/webhooks/<provider>
```

**Beklenen:** 401/403.

#### Geçerli imza

```bash
PAYLOAD='{"event":"test","data":{"id":"123"}}'
SECRET="<test-secret>"
SIG=$(echo -n "$PAYLOAD" | openssl dgst -sha256 -hmac "$SECRET" | awk '{print $2}')

curl -sI -X POST \
  -H "Content-Type: application/json" \
  -H "X-Webhook-Signature: sha256=$SIG" \
  -d "$PAYLOAD" \
  --max-time 10 \
  https://<domain>/api/webhooks/<provider>
```

**Beklenen:** 200 (geçerli imza kabul).

### 4.2 Timing-Safe Comparison

İmza karşılaştırması string `===` ile yapılırsa timing-side-channel ile karakter-karakter brute-force mümkündür. Direkt test zor; kod review'la doğrulanır. Skill kullanıcıya:

> "Webhook handler kodunda imza karşılaştırması `crypto.timingSafeEqual` (Node.js), `hmac.compare_digest` (Python), `subtle.ConstantTimeCompare` (Go) gibi sabit-zamanlı bir fonksiyonla yapılıyor mu? Eğer `===` veya `==` ile yapılıyorsa düzeltilmeli."

Eğer staging'de test izni varsa:
```bash
# Aynı payload için farklı imzalarla 100 istek; response time'ı analiz et
for prefix in "00" "01" "02" ... "ff"; do
  SIG="${prefix}$(printf '0%.0s' {1..62})"
  curl -s -o /dev/null -w "$prefix %{time_total}\n" -X POST \
    -H "X-Webhook-Signature: sha256=$SIG" \
    -d "$PAYLOAD" --max-time 5 \
    https://<domain>/api/webhooks/<provider>
done
```

İlk byte doğru olduğunda time fark >5ms ise timing-side-channel kanıtı.

### 4.3 Replay Window

İmzalı eski bir event'i tekrar gönder:

```bash
# T=0 anında valid imzalı request hazırla, sakla
# T=10 dakika sonra aynı isteği tekrar gönder
sleep 600
curl -sI -X POST \
  -H "Content-Type: application/json" \
  -H "X-Webhook-Signature: sha256=$SIG" \
  -H "X-Webhook-Timestamp: $OLD_TIMESTAMP" \
  -d "$PAYLOAD" \
  --max-time 10 \
  https://<domain>/api/webhooks/<provider>
```

**Beklenen:** 400/401 — timestamp tolerans aşımı (genelde ±5 dakika).
**Endişe:** 200 → eski event tekrar işleniyor. Saldırgan eski webhook'u capture edip sonsuza kadar tekrar oynatabilir.

### 4.4 Replay Nonce / Idempotency

Aynı event-id ile iki kez gönder:

```bash
EVENT_ID="evt_test_12345"
# 1. istek
curl -sI -X POST -H "X-Webhook-Signature: sha256=$SIG" -H "X-Event-Id: $EVENT_ID" \
  -d "$PAYLOAD" https://<domain>/api/webhooks/<provider>
# 2. istek (aynı event-id)
curl -sI -X POST -H "X-Webhook-Signature: sha256=$SIG" -H "X-Event-Id: $EVENT_ID" \
  -d "$PAYLOAD" https://<domain>/api/webhooks/<provider>
```

**Beklenen:** 2. istekte handler içinde idempotency check (örn. "bu event-id zaten işlendi, skip"). Database state aynı kalmalı (ör. 2 fatura değil 1 fatura).
**Endişe:** 2. istek de yeni state üretiyor → double-charge, duplicate-action.

### 4.5 SSRF / Blind SSRF

Webhook payload içinde URL/host alanı varsa (örn. `callback_url`, `image_url`, `redirect_url`), sunucu bu URL'ye dış istek atıyor mu?

```bash
PAYLOAD='{"event":"test","data":{"callback_url":"http://169.254.169.254/latest/meta-data/"}}'
# imzala ve gönder
```

**Bak:**
- Sunucu cloud metadata endpoint'ine erişebiliyor mu?
- Internal IP'leri (`127.0.0.1`, `10.0.0.0/8`, `192.168.0.0/16`, `169.254.0.0/16`) reddetmek için allowlist/blocklist var mı?
- DNS rebinding'e karşı koruma var mı (resolved IP de kontrol ediliyor mu)?

Blind SSRF için Burp Collaborator veya kendi DNS canary domain'ini kullan:
```
"callback_url": "https://<random-token>.canary.example.com"
```
DNS query gelirse → blind SSRF kanıtı.

### 4.6 Body Size Limit

Çok büyük payload gönder:

```bash
python -c "print('{\"data\":\"' + 'A'*10000000 + '\"}')" > /tmp/big.json
curl -sI -X POST \
  -H "Content-Type: application/json" \
  --data-binary @/tmp/big.json \
  --max-time 30 \
  https://<domain>/api/webhooks/<provider>
```

**Beklenen:** 413 Payload Too Large (genelde 1-10MB üzerinde).
**Endişe:** Server zorlanıp 500 dönüyor veya timeout → DoS yüzeyi.

### 4.7 Content-Type Whitelist

```bash
curl -sI -X POST \
  -H "Content-Type: application/xml" \
  -d "<?xml version='1.0'?><evt>test</evt>" \
  --max-time 10 \
  https://<domain>/api/webhooks/<provider>

curl -sI -X POST \
  -H "Content-Type: text/html" \
  -d '<script>alert(1)</script>' \
  --max-time 10 \
  https://<domain>/api/webhooks/<provider>
```

**Beklenen:** 415 Unsupported Media Type veya 400 (sadece `application/json` kabul).
**Endişe:** 200 → XXE veya HTML injection riski.

### 4.8 Error Response Sızıntısı

Bozuk JSON, eksik alan, geçersiz field type gönder:

```bash
curl -s -X POST \
  -H "Content-Type: application/json" \
  -H "X-Webhook-Signature: sha256=$VALID_SIG" \
  -d '{"event":"test","data":' \
  --max-time 10 \
  https://<domain>/api/webhooks/<provider>
```

**Bak yanıtta:** Stack trace, internal path (`/var/www/app/handlers/webhook.js:42`), database hata mesajı, secret env var ismi sızıyor mu?

### 4.9 Per-Source Rate Limit

Aynı IP'den hızlı ardışık webhook gönder. Rate-limit var mı? Sağlayıcı statik IP veriyorsa o IP'den allowlist yapılıyor mu?

### 4.10 IP Allowlist (Sağlayıcı Statik IP'liyse)

Stripe, GitHub gibi sağlayıcılar webhook'u sabit IP range'lerinden gönderir. Skill kullanıcıya:

> "Bu webhook sağlayıcısının (örn. Stripe) IP range'i biliniyor mu? Webhook receiver sadece bu IP'lerden gelen istekleri kabul ediyor mu?"

Test (üçüncü taraf IP'sinden değil, sadece kullanıcının kendi IP'sinden) için sağlayıcı'nın IP'sini taklit etmek zor — bu kontrol kod review veya WAF config inceleme ile yapılır.

## Çıktı

| Kontrol | Sonuç | Risk |
|---------|-------|------|
| HMAC imza zorunluluğu | İmzasız 401 | OK |
| Timing-safe compare | Kod review gerekli | ? |
| Replay window (eski timestamp) | 400 timestamp tolerans aşımı | OK |
| Idempotency / event-id | 2. istekte skip | OK |
| SSRF — `169.254.169.254` callback | 400 internal IP blocked | OK |
| Body size limit | 413 at 10MB | OK |
| Content-Type whitelist | XML reddedildi | OK |
| Error response sızıntısı | Generic 400, stack yok | OK |

## Yapma Listesi

- ❌ Üretim webhook secret'ı ile test (sadece staging/test secret)
- ❌ Sağlayıcı IP spoofing denemesi (yetki dışı)
- ❌ Üretim DB'sinde tetiklenecek payload'lar (gerçek müşteri kaydı, ödeme vb.)
- ❌ Sürekli replay (5-10 deneme yeterli, daha fazlası gürültü)
