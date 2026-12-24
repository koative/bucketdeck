# Bucketdeck brand assets

| Path | What it is | Use it for |
| --- | --- | --- |
| `../Shared/AppIcon.icon` | The app icon, authored in Icon Composer: a blue glass bucket holding a fan of three cards (coral for video, violet for photos, amber for audio), with light, dark and tinted appearances | The Mac, iPhone and iPad apps. Open it with Icon Composer to edit; Xcode compiles it |
| `app-icon/bucketdeck-{32,64,128,256,512,1024}.png` | macOS's own rendering of that icon, with the system shape, margin and shadow | README, website, favicon, store listings, anywhere the app is shown |
| `mark/bucketdeck-mark.svg` | The same bucket and cards as a flat, single-colour mark, no glass and no background | Small or single-colour use: docs, print, a wordmark lockup |
| `mark/bucketdeck-mark-white.svg` | The flat mark in white | On blue or dark backgrounds |
| `banner/bucketdeck-banner.jpg` | The wide banner (2560 × 1000): the app icon, the name, the line and the glass bucket from the website | The top of the README |
| `banner/bucketdeck-social.jpg` | The same at 1280 × 640, readable at 400 pixels wide | GitHub's social preview, in the repository's settings |
| `../site/src/pages/og/` | Draws a 1200 × 630 share card for every page of the site | Link previews of bucketdeck.com |
| `https://bucketdeck.com/icon.png` | `app-icon/bucketdeck-256.png`, served at a fixed address by the site build (`site/src/pages/icon.png.ts`) | Other sites that link the product, such as koative.com's product list |

Show the app icon as it is: no extra rounding, glow or shadow, since the image already carries what macOS draws. Don't recolour the bucket or rearrange its cards. The card colours mean something: the app uses the same ones for videos, photos and audio (`Shared/Design/FileKind.swift`). The name and icon are Koative LLC's and are not covered by the code license.

## Regenerating

The banners use the website's own render of the bucket (`site/src/assets/set/bucket-lit.webp`), its blue and its typeface, and `app-icon/bucketdeck-1024.png`. After changing any of them, make both again:

```sh
cd site && bun install --frozen-lockfile && cd ..
PANGOCAIRO_BACKEND=fontconfig bun scripts/artwork/pack.ts - banner
```

Without that variable the words come out in another typeface. To render the bucket itself again, see [`scripts/artwork/README.md`](../scripts/artwork/README.md).


After editing `Shared/AppIcon.icon`, build the app and re-render the PNGs from it, so they match what macOS shows:

```sh
xcodebuild build -project Bucketdeck.xcodeproj -scheme Bucketdeck -destination 'platform=macOS' -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO
```

Then draw `NSWorkspace.shared.icon(forFile:)` of `DerivedData/Build/Products/Debug/Bucketdeck.app` (an absolute path; a relative one returns the generic document icon) into a bitmap of each size and save it as PNG. To preview every appearance of the source icon directly:

```sh
ICTOOL="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
for R in Default Dark TintedLight TintedDark ClearLight ClearDark; do
  "$ICTOOL" Shared/AppIcon.icon --export-image --output-file "/tmp/AppIcon-$R.png" \
    --platform macOS --rendition "$R" --width 512 --height 512 --scale 2
done
```
