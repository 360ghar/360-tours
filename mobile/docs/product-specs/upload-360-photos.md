# Upload 360 photos

## Entry and consent

Choose **Upload 360 photos** on the asset list to open `/upload` while
signed in. Choosing photos requires permission to use and share them. Explain upfront
that uploading originals can make GPS and EXIF location public, that
processing blurs faces and number plates by default, and that generating a
tour costs 10 credits per assembly attempt. Anyone with the resulting
unlisted link can view the tour. The local check is free. Declining
returns to the list without opening a picker. Upload is enabled only
when a complete private copy is ready.

## Selection

Photos and Files both support multiple items through the system picker.
The app requests the current representation without recompression. It does
not ask for photo-library or storage access. Files accepts JPEG, PNG, WebP,
HEIC, HEIF and the Insta360 source extensions so the app can explain how
to export an equirectangular photo first.

Each row shows the original filename, a thumbnail or icon, a verdict and
an action to remove the item. Upload counts only complete private copies.
A cancelled picker changes nothing. If one file fails, other selected
photos remain. All controls and messages support English and Hindi.

## Local check

Read up to 256 KiB per file. Use stored dimensions before EXIF rotation.
HEIC, HEIF and unreadable headers of supported formats need a server check.
A JPEG or PNG with an incomplete metadata segment and a WebP with XMP
beyond the prefix also need the original for classification.
A header test cannot detect dual fisheye or guarantee valid pixels.

| Evidence | Result |
| --- | --- |
| Filename ends in `.insp` or `.insv` | Ask for a 360 photo export from the Insta360 app |
| File exceeds 200 MiB or image exceeds 16384 × 8192 pixels in area | Too large |
| Unsupported format or non-equirectangular GPano projection | Reject |
| Valid GPano crop under 99% of the full width or height | Partial panorama |
| No crop and aspect wider than 2.02 | Partial panorama |
| Aspect within 1.98 to 2.02 inclusive and width at most 16384 px | Full photo |
| Other readable dimensions | Reject |

GPano crop dimensions must be positive. The canvas must be 2:1 within
0.02. The export and crop aspects must agree within 1%. A crop may
cross the horizontal seam. Its top and bottom must fit the canvas.

## Starting and following an upload

Tap **Upload** to save the accepted photos as one tour. The title starts
as the localized “360° photo tour”. The screen returns to the asset list.
Open the asset to see uploaded and ready counts, rejected photo numbers
and reasons, assembly progress and publication. Unsupported originals
can fail individually. A tour with no ready scene stays unpublished.

While files are transferring, **Stop upload** cancels further work. Delete
the scan to remove its local copies. **Retry upload** resumes eligible
failures with saved receipts. A lack of assembly credits or a failed
assembly job leaves the verified scenes available to share. Before
publication, the app checks each processed image and the current tour
visibility. The first verified scene opens in the viewer.

## Privacy

The app streams accepted originals into an account-owned draft. Before
upload, exiting or switching accounts discards the route’s local copies. After a kill,
a new selection by the same account or account deletion can clear only
folders with the expected private marker and files. See
[reliability](../RELIABILITY.md). An approved upload moves the selected
copies to protected capture storage, where they survive restart and
sign-out. Private originals are never used as public fallback images.

## Verification

`intake_entry_test.dart` checks entry and consent. `intake_manifest_test.dart`
checks interruption and cleanup. `intake_queue_test.dart` covers resumable
transfers, partial rejection, assembly, publication and cancellation.
`cloud_cards_test.dart` covers progress and actions in English and Hindi.
Real device pickers, live R2 transfers and credits remain NOT-RUN.
