# Listing photos and videos

The owner chooses a 16:9 framing for the cover. Firestore stores the frame coordinates alongside the full photo URL. The full-screen gallery uses the original photo framing. Editing a listing retains existing uploads and updates the same Firestore document.

The Android and iOS editor accepts one optional video. Owners choose a clip of at most 90 seconds from videos up to 30 minutes long. The app tries 720p, then 540p if necessary, and only uploads an encoded MP4 within the 40 MB limit. It uses the existing Cloudinary account. Upload and compression time depend on the clip, device and connection.

The video endpoint uses `tolet_app_preset` by default. If that preset is restricted to images, configure an unsigned video preset in the same Cloudinary account that accepts MP4. Set `CLOUDINARY_VIDEO_UPLOAD_PRESET` to its name in the local Dart define file, then rebuild. Test an actual upload before rollout. The app enforces its upload limit locally. Any server-side limits must be set in the Cloudinary account.

Removing video or photos from a listing removes their references from that post. Cloudinary deletion is separate because a relisted post can still reference the same media.

When running the combined Android checks, verify that a large source only uploads its prepared clip, that tapping a framed cover opens the whole photo, and that changing the rent or photos in Profile updates the same post ID.
