# Supabase saved search design

Use an owner-scoped saved-search table and cap each account at five searches in a database transaction. Persist canonical area IDs, price bounds, bedroom count, furnishing and tenant type. Normalize open price ranges so they do not require scanning unrelated areas.

On listing activation, enqueue one deduplicated match job. Use an area and price-bucket index to select at most 100 candidates per batch. Apply exact min/max and other filters before writing notifications. Deduplicate on listing ID and account ID and honor the account's recommendations setting. Commit the batch cursor with its notifications for safe retries.

For a launch budget of at most three batches per listing, each listing examines up to 300 candidate rows plus preference and deduplication lookups for matches. These are design bounds, not measured production costs. Popular buckets can hit the cap. Track skipped candidates and revisit the budget before large-scale rollout. A cancelled or unpublished listing should not generate a match.
