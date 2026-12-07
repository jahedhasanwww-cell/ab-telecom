# AB Telecom v7 — Bank-Grade Security Hardened & Fraud-Protected Edition

## Security & Finance Upgrades in v7
1. **Zero Hardcoded JWT Secrets:** Eliminated default fallback strings; uses `JWT_ACCESS_SECRET` / `JWT_REFRESH_SECRET` env vars with cryptographically random 48-byte database-persisted runtime keys as safe fallback.
2. **Real-Time Session Revocation (`token_version`):** Suspending a user, changing passwords, or tapping **Logout All Devices** invalidates all active tokens across every device immediately.
3. **PIN Brute-Force Protection (User & Admin):** 5 wrong PIN attempts trigger a 30-minute lockout plus an instant Telegram Security Alert.
4. **API Rate Limiting & Split Payload Limits:** Sliding-window rate limiter on auth & API routes + strict 1MB JSON limit on normal routes.
5. **Real Two-Step Login Enforcement:** Users with Two-Step enabled must enter their secret PIN during login.
6. **Idempotency-Key Deduplication:** Unique `X-Idempotency-Key` header prevents millisecond-level double charges.
7. **Native Android Keystore AES-256-GCM Token Vault:** Auth tokens are encrypted at rest inside Android's hardware-backed Keystore.
8. **Native Fingerprint / Biometric Unlock & `FLAG_SECURE`:** Biometric unlock on Admin PIN screen + Screenshot/Screen-Recording blocking.
9. **Maintenance Mode Kill-Switch & Per-Order / Daily User Limits:** 1-tap emergency pause and customizable spend ceilings.
10. **Auto Daily Telegram Backup File + Manual Send + Suspicious Activity Alerts + Profit & Loss (P&L) Dashboard.**
