# AB Telecom v5 — Final Flagship Production Suite

## What's New in v5
1. **Direct In-App APK Auto-Update (No ZIP, No Manual Links):**
   - GitHub Actions automatically publishes raw `.apk` files (`ab-telecom-user.apk` & `ab-telecom-admin.apk`) to GitHub Releases with auto-incremented version (`5.0.<run_number>`).
   - Tapping **Check for Update** in either User or Admin App downloads the `.apk` directly inside the app with a live progress bar and launches Android's native installer seamlessly.
2. **Complete Flagship UI/UX Redesign (Both Apps):**
   - Curved multi-stop gradient top headers, floating pill bottom navigation docks with animated glowing pills, radiant gradient folder icons, metallic Balance Card, crisp Dark & Light themes, and unified Material 3 styling.
3. **Complete Data Safety — Permanent DB Indicator + Full Backup & Restore:**
   - Live **Neon.tech Permanent DB** vs **Render Temp DB** status indicator right on the Admin Dashboard and `/health/readiness`.
   - Full **Export Backup** (saves `.json` directly to phone **Downloads** + copies to clipboard) AND full atomic **Restore Backup** (pick `.json` file from Downloads or paste from clipboard + Admin PIN verification).
   - Admin account self-protection: Admin never appears in the user list and cannot be accidentally suspended.
