# Generating Orbit Pro License Keys

Orbit uses a **local-first, account-free** entitlement boundary (`FeatureRegistry` + `LicenseVerifying`). You do **not** need a server or database to issue Pro license keys — you can sign keys offline with **Ed25519** (`CryptoKit`, built into macOS) so nobody can forge a key without your private key.

## 1. Generate a Keypair (Run ONCE, Keep Private Key Secret)

```swift
import CryptoKit
import Foundation

let privateKey = Curve25519.Signing.PrivateKey()
let publicKey = privateKey.publicKey

print("PRIVATE (KEEP SECRET, NEVER COMMIT):", privateKey.rawRepresentation.base64EncodedString())
print("PUBLIC  (EMBED IN ORBIT APP):       ", publicKey.rawRepresentation.base64EncodedString())
```

> Save your private key in your password manager (1Password, Keychain, etc.) — **never** commit it to git (`.gitignore` already blocks `*.key`, `*.pem`, `license-private.*`, `.env`).

## 2. Issue a License Key for a Customer

After a user purchases Orbit Pro (via Gumroad, Lemon Squeezy, Paddle, Stripe, or manual invoice):

1. Build a compact JSON payload:
   ```json
   {"email":"buyer@example.com","tier":"pro","issued":"2026-12-29","expires":null}
   ```
   *(Set `"expires": null` for lifetime, or an ISO-8601 date for annual plans.)*
2. Sign the payload bytes with your Ed25519 **private key** (`privateKey.signature(for: payloadData)`).
3. Encode as: `ORBIT-<base64url(payload)>.<base64url(signature)>`.
4. Email that key to the customer.

## 3. Verify Inside Orbit (Offline, Instant)

1. Implement a `CryptoKitLicenseVerifier: LicenseVerifying` struct holding only the **public key**.
2. Split `ORBIT-<payload>.<signature>`, decode both halves, verify `publicKey.isValidSignature(sig, for: payload)`.
3. Check `expires` against `Date()` and return `.verified(.proActive(expiresAt:))` or `.verified(.proExpired(expiredAt:))`.
4. Plug it into `OrbitAppModel(licenseVerifier: CryptoKitLicenseVerifier())`.
