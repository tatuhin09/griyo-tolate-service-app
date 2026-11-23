# Supabase contact protection design

The public or authenticated listing feed should read listing metadata without phone numbers. Keep contact numbers in private rows keyed by listing type and ID. Owners can read and edit their own records, and existing records must be backfilled before revoking direct reads of contact columns from app roles.

Expose a single authenticated reveal operation. Check caller identity, verification status, mutual blocks, and listing visibility before returning a number. Reject owner self-reveals. Increment a daily counter in the same transaction and allow at most 30 reveals per user per Bangladesh calendar day. Use a unique per-listing/per-user audit row and show only the aggregate to owners. Keep an audit retention policy and omit raw numbers from logs.

Release the client reveal action before switching off the old read path for supported versions. Older builds need a minimum-version policy at cutover or a chat-only fallback. A UI feature flag by itself does not protect numbers. Verification should cover both API grants and RLS for guest, unverified, verified, blocked, owner and moderator roles. Phone-based protection depends on a tested verification setup.

## Live access review

A read-only review verified that the authenticated role can select `property_listings.contact` and `looking_for_requests.contact_phone` on rows the listing policies let it read. The anonymous role has no select grant on either field. The review inspected grants and policy metadata only.

The Flutter search, details, and edit paths still rely on the existing row shapes. Before revoking the grants, migrate those readers to a safe public projection, then validate the reveal operation and older-client behavior in a test project.
