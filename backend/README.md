# Publishing Checklist

## 1. Deploy the Leaderboard Backend
- **Cloudflare Worker + D1**: Deploy `cloudflare_worker.js` with a D1 binding named `DB` using the columns from `supabase_schema.sql` (adapted for SQLite types).
- **Supabase**: Run `supabase_schema.sql` and expose an Edge Function or RPC matching `POST /` and `GET /`.
- Bake the deployed URL into `boringNotch/models/Constants.swift` (`leaderboardEndpointURL`).

## 2. Sign with Developer ID & Notarize (for external Macs)
Currently only an `Apple Development` certificate is installed locally. For public distribution outside the Mac App Store:
1. Create a **Developer ID Application** certificate in Apple Developer Portal and install it in Keychain.
2. Archive & export with Hardened Runtime (`--options runtime`).
3. Notarize and staple:
   ```bash
   ditto -c -k --keepParent boringNotch.app boringNotch.zip
   xcrun notarytool submit boringNotch.zip --keychain-profile "AC_PASSWORD" --wait
   xcrun stapler staple boringNotch.app
   ```
