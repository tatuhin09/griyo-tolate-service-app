# Improvement-pack audit

This pass checked the ZIP's highest-impact claims against the active Supabase flows and the corresponding legacy Firebase code. The requested exhaustive review of every file and policy is unfinished. Findings below distinguish source evidence from checks requiring a live test account.

| File | Reference | Severity | Problem or current behavior | Proposed fix or status |
| --- | --- | --- | --- | --- |
| `lib/services/cloudinary_service.dart` | `uploadMultipleImagesDetailed` | M | The old upload did not report failures or optimize delivery URLs. | Adapted the supplied batch upload and URL code. Added bounds, transient retries and ordered outcomes. |
| `lib/screens/add_post_screen.dart` | `_save` | M | A failed photo previously stopped the batch with a generic error. | Keep successful uploads, show a bilingual retry, and preserve the chosen cover order. |
| `lib/services/supabase_chat.dart` | `messages`, `olderMessages` | L | The active chat already pages 60 messages by sequence. | Retain the current paging and read-through logic. Live two-account chat verification outstanding. |
| `lib/screens/supabase_chat_screen.dart` | `_canSend` | M | Supabase chat already checks server block access before sending. | Retain it. Live sender/recipient block tests outstanding. |
| `lib/services/supabase_services.dart` | `bookings` | M | Active bookings loaded an unbounded live list. | Added a 30-row window with a Load more control. Existing customer/provider timestamp indexes cover the list. |
| `lib/core/backend/native_supabase_auth.dart` | `requestOtp`, `verifyOtp` | M | Active Supabase app had email login only. | Added a feature-gated phone OTP flow and a signed SMS hook. Hosted provider and account linking outstanding. |
| `supabase/migrations/20261122092623_looking_for_and_rental_matches.sql` | grant around line 129, `contact_phone` | H | Source grants authenticated reads and includes direct contact data. Whether production exposes it under every active role is UNVERIFIED. | Design a private contact reveal API and test server-side grants and RLS separately. A UI-only Hide button would leave the API exposure. |
| `lib/core/property/rental_search.dart` | `matchingListings` | M | The default rental feed already filters unavailable and nonsearchable listings. There is no timed Supabase freshness policy in this change. | Determine reminder and expiry data ownership, then implement in a separately tested migration. |
| `functions/src/rental_matches.ts` | matching page loop and token query | M | Legacy code pages matches by document ID and caps tokens per user, but traverses all matching pages. | Retain the legacy behavior. For an active saved-search feature, design indexed area and price buckets with a hard per-listing job limit. |
| `firestore.rules` | current view-count clauses | M | Legacy counter rules still allow direct single-step increments. | Retire with the legacy Firestore pathway, or use create-once viewer entries and emulator coverage if Firebase is reactivated. |
| `supabase/functions/android-push/index.ts` | Android transport | M | Active server code supports service events, but the test APK keeps the FCM client off. | Treat in-app delivery and background device push as separate. A replacement transport or an explicit decision to retain FCM is still required. |
| `functions/package-lock.json` | npm ci output | H | npm reported existing dependency advisories including high and critical severity. Runtime reachability is UNVERIFIED. | Run a targeted audit and upgrade compatible dependencies with evidence. |

Other unfinished pack items include listing freshness automation, rate-limited contact reveal, account linking, visit scheduling, saved searches, coverage expansion and crash reporting. No Firebase rules, triggers or indexes from the ZIP were installed on the live project.
