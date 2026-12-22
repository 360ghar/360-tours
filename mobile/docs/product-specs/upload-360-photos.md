# Choose 360 photos

## Entry and consent

The signed-in `/upload` route is local-only in T4. It has no launcher yet.
Choosing photos requires permission to use and share them. Explain upfront
that uploading originals can make GPS and EXIF location public, that
processing blurs faces and number plates by default, and that generating a
tour costs 10 credits per attempt. The local check is free. Declining goes
back without opening a picker. Upload stays disabled.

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

## Privacy

The app streams accepted originals into an account-owned draft. Exiting
or switching accounts discards that route's local copies. After a kill,
a new selection by the same account or account deletion can clear only
folders with the expected private marker and files. See
[reliability](../RELIABILITY.md). There is no network transfer, queue
handoff or publication from this screen in T4.
