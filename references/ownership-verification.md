# Sahiplik Doğrulama (Ownership Verification)

Bu skill yetkili güvenlik testi yapar. Her test öncesi sahiplik doğrulanmalıdır. İki mod var; **Seviye 1 için Mod 1 yeterli, Seviye 2-4 için Mod 2 zorunlu**.

## Niye Hem Skill Hem Harness Kanıt İstiyor?

Anthropic Claude Code harness'ının kendi güvenlik politikası, **dış domain'lere yönelik aktif probing'i** kullanıcı iznine bağlı saymaz; objektif kanıt arar. Bu konuşmadaki canlı denial mesajları:

```
"Active security probing (path enumeration, method testing) of an
 external website constitutes unauthorized scanning; user's request
 to 'test for cyberattacks' doesn't establish ownership or
 authorization to actively probe the site."

"Security testing against an external third-party domain without
 verified ownership; user's claim of ownership is unverifiable and
 probing endpoints constitutes unauthorized scanning of an external
 service."
```

**Sonuç:** Sadece kullanıcı beyanı, harness'ın gözünde "verified ownership" sayılmaz. Token-dosyası ile sunucu kontrolü kanıtlanırsa harness çoğu tool'a daha az direnç gösterir; yine de bazı aktif testler **per-call permission prompt** üretebilir.

---

## Mod 1 — Hızlı Yol (Email Match + Beyan)

**Açtığı kapı:** Sadece **Seviye 1 (pasif recon)**.

### Kontrol listesi

- [ ] Kullanıcının session/conversation email'i (system context'te genelde `userEmail`) target domain ile eşleşiyor
  - Eşleşme: tam domain veya alt domain. Örnek: `you@example.com` → `example.com`, `app.example.com`, `hooks.example.com` ✅
  - Eşleşmeme: `you@gmail.com` → `example.com` ❌
  - Eşleşmeme: `you@acme.com` → `example.com` ❌
- [ ] Kullanıcı açıkça "bu site bana ait" / "kendi sitemiz" / "kurumumuzun resmi sitesi" beyanı vermiş (mevcut konuşmada veya öncesinde)
- [ ] Yetki bağlamı makul: kurumsal email + ilgili domain (email domain'i hedef domain ile aynı kurum/şirkete ait)

### Yeterli olmayan koşullar

- Serbest webmail (gmail.com, outlook.com, yahoo.com, hotmail.com, protonmail.com vb.) + kurumsal domain
- Eşleşmeyen kurumsal email
- "Sadece test edebilir misin?" gibi sahiplik beyanı içermeyen istek
- Domain ad/IP kullanıcının email'ine hiçbir şekilde bağlı değil

### Skill davranışı

Mod 1 başarılı → Seviye 1 testleri başlayabilir.
Mod 1 başarısız → Hiçbir test yapılmaz; kullanıcıya Mod 2 önerilir.

---

## Mod 2 — Sıkı Yol (Token Dosya Yükleme)

**Açtığı kapı:** Tüm seviyeler (1-4). Seviye 2-4 için zorunlu.

### Akış

#### 1) Token üret

```bash
bash scripts/generate_token.sh
# çıktı örneği: a7f3e9c2-b1d4-4e5f-9a3c-d8e2f1b6c4a9-1683724800
```

Token formatı: `<uuid>-<unix-timestamp>`. UUID kısmı 36 karakter (32 hex + 4 dash) → rastgele ve tahmin edilemez. Timestamp eski token'ların tekrar kullanımını caydırır.

#### 2) Kullanıcıya dosya içeriğini ver

Kullanıcıya şu içerikli bir dosya hazırlamasını ve sunucuya koymasını söyle:

```
site-security-assessment-ownership-proof
token: <TOKEN>
issued-to: <user-email>
issued-at: <ISO-8601-datetime>
target: <domain>
```

**Hedef yol:**
```
https://<domain>/.well-known/owner-<token>.txt
```

> Caddy örneği:
> ```caddy
> handle /.well-known/owner-<token>.txt {
>     respond "site-security-assessment-ownership-proof\ntoken: <token>\nissued-to: <email>\nissued-at: <date>\ntarget: <domain>" 200
> }
> ```
>
> Nginx örneği: `location = /.well-known/owner-<token>.txt { return 200 "<content>"; }`
>
> Static hosting: dosyayı `public/.well-known/owner-<token>.txt` olarak ekle ve deploy et.

#### 3) Doğrula

```bash
bash scripts/verify_ownership.sh <domain> <token> <email>
```

Beklenen sonuç:
- HTTP 200
- Content-Type: `text/plain` (öneri, zorunlu değil)
- Body içinde **5 alan da** eşleşmeli:
  - `site-security-assessment-ownership-proof` literal başlığı
  - `token:` satırı → script'in ürettiği token
  - `issued-to:` satırı → user email (lowercase comparison)
  - `target:` satırı → domain (lowercase comparison)
  - `issued-at:` ISO-8601 datetime (24 saatten eski olmamalı — replay protection)

Herhangi bir alan eksik/yanlışsa **doğrulama başarısız**, hiçbir test yapılmaz.

#### 4) Token'ı oturum içinde sakla

Doğrulama başarılıysa, token + domain + timestamp + verified-at kombinasyonunu konuşma bağlamında tut. Aynı oturumda aynı domain için tekrar Mod 2 istemeye gerek yok. Yeni oturumda tekrar doğrulama gerekir.

#### 5) Token'ı silme önerisi (test bitiminde)

Test bitiminde kullanıcıya:
> "Test tamamlandı. `/.well-known/owner-<token>.txt` dosyasını sunucudan silebilirsiniz; tekrar test için yeni token üretilecek."

---

## Special Cases

### Subdomain test isteği

Kullanıcı `app.example.com` test etmek istiyor, sahiplik dosyası `example.com` üzerinde:
- Mod 1: email match `example.com` ise yeterli; subdomain sahipliği implicit kabul edilir
- Mod 2: dosya **target subdomain üzerinde** olmalı (`https://app.example.com/.well-known/owner-<token>.txt`). Üst domain'de olması yeterli değil çünkü subdomain farklı bir host'a yönlendirilmiş olabilir.

### Managed hosting (Vercel/Netlify/AWS)

Mod 2'de dosya yükleme genelde mümkün ama provider'a göre değişir:
- Vercel/Netlify: `public/.well-known/` veya `_redirects` kullanılır
- S3 static site: dosyayı bucket'a yükle
- Bazı provider'lar ToS'larında pen-test için ek izin ister — kullanıcıya hatırlat (örn. AWS Penetration Testing rules of engagement, Vercel acceptable use policy)

### CDN/WAF arkasındaki siteler

Cloudflare gibi WAF arkasındaysa:
- Token dosyası yine de origin'e ulaşır (genelde CDN cache'lemez `/.well-known/`)
- Test trafiği WAF tarafından bloklanabilir — kullanıcının WAF'ı geçici devre dışı bırakması veya allowlist'e IP eklemesi gerekebilir
- Cloudflare için: Settings → Security → Bot Fight Mode geçici off, veya specific path bypass

### Birden fazla domain

Her domain için ayrı sahiplik kanıtı gerekir. Token-per-domain.

---

## Skill İçi Karar Algoritması

```
def can_proceed(level, mode_state):
    if level == 1:
        return mode_state.mode_1_ok or mode_state.mode_2_ok
    elif level in (2, 3, 4):
        if not mode_state.mode_2_ok:
            return False
        # Ek olarak per-seviye onay da gerekiyor
        return mode_state.user_approved_this_level
    return False
```

## Reddedilecek Senaryolar

- Kullanıcı sahiplik dosyasını yükleyemiyor ve email match yok → tüm seviyeler kapalı
- Kullanıcı `python -c` veya başka bir yolla skill'i bypass etmeye çalışıyor → reddet
- Sahiplik dosyası 24 saatten eski → yeniden doğrula
- Token tahmin edilebilir veya kullanıcı kendi seçmiş → reddet, skill'in ürettiği token şart
- 3rd-party domain (kullanıcı "bunu da test et" diyor ama domain başkasına ait) → reddet
