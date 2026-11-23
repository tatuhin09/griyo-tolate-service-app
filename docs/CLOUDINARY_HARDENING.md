# Cloudinary upload settings

Set the image preset to public listing images only. Limit allowed formats to JPEG, PNG and WebP, require a listing upload folder and review preset usage. Verify that the preset's max upload size and format settings match the app limits before enforcing them. Keep video on a separate preset with MP4 support and the app's 40 MB encoded upload target.

Use Cloudinary usage alerts and review rejected or unexpected uploads. The app's client-side checks and compression improve the upload experience. An unsigned preset can still receive requests from outside the app. For tighter control, plan a server-side signed upload endpoint that authenticates the Supabase user, verifies listing ownership for edits, restricts the permitted Cloudinary parameters, and keeps the signing secret on the server.

Store original delivery URLs. The app adds image format, quality and size transformations at display time.
