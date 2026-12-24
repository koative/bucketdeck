# Demo objects

Fictional sample objects for the app's sample bucket, screenshots and local S3 testing. They contain no user data or credentials.

`studio/` holds twelve product shots and two short films from the autumn 2026 campaign of Kestrel, a design brand that doesn't exist. They are renders, drawn entirely by [`studio.py`](studio.py): no stock photos, no image model, no third-party rights. Change a scene there and render it again:

```sh
blender -b -P docs/demo-assets/studio.py -- docs/demo-assets/studio aw26-lamp   # one picture; all of them without a name
```

The website shows the same things without their sets, standing in the bucket. `--objects` renders those cut out, as PNG:

```sh
blender -b -P docs/demo-assets/studio.py -- <folder> aw26-radio --objects
```

## The website's sets

[`stage.py`](stage.py) builds what the home page stands on from the same things: the glass bucket with every file of the sample in it (`lit`, `dark`, `empty`, and `alone` without its paper), the price of Pro as a lamp (`pro-on`, `pro-off`; the number comes from `site/src/data/pro.ts`), the things turning (`things`) and the keycaps (`keys`). [`pack.ts`](pack.ts) fits them to the page's colors and writes them to `site/src/assets/set/`:

```sh
blender -b -P docs/demo-assets/stage.py -- <folder> lit dark empty alone pro-on pro-off
blender -b -P docs/demo-assets/stage.py -- <folder> things > <folder>/places.txt
blender -b -P docs/demo-assets/stage.py -- <folder> keys
blender -b -P docs/demo-assets/studio.py -- <folder>/objects coins chain van clock --objects
bun docs/demo-assets/pack.ts <folder>
```

It takes about four minutes. Name a set or a key to do only that one.

## Smaller things

Each picture needs one more cut-out, trimmed and set on the bottom edge of a 480-pixel square WebP in `site/src/assets/story/things/` under the picture’s name, and a place in both stands in `site/src/story/layouts.ts`.

Add `--draft` for a small, fast version while you work on a scene. The films need `ffmpeg`. The colors are the app's own: cobalt, coral, amber, violet and mint.

Run [`scripts/seed-demo.sh`](../../scripts/seed-demo.sh) against two disposable buckets (`kestrel-studio` and `kestrel-platform` by default) to upload them, together with generated placeholder backups, logs, releases, exports and customer uploads (about 3,300 objects).

## Capturing screenshots

README and website show real windows with the sample files (**Explore Sample Files** on the welcome screen), so no server is needed. To keep them sharp and their corners clean:

1. Run the app in US English so sizes and dates read `2.1 MB` and `Oct 28, 2026`: launch it with `-AppleLocale en_US -AppleLanguages '(en-US)'`. A debug build with `BUCKETDECK_DATA_DIRECTORY` set to an empty folder leaves your own connections alone. If the Mac's accent color is Graphite, add `-AppleAccentColor 4 -AppleAquaColorVariant 1`, or the traffic lights and selections turn grey.
2. Size the main window to 1440×880 points, keep it the active window (colored traffic lights), and capture it on a Retina display with `screencapture -o -l <window-id> shot.png`. `-o` drops the system shadow; the PNG keeps the window's transparent corners.
3. Save the full windows as PNG in `docs/media/`. **Never convert them to JPEG**: JPEG fills the transparent corners with white, and no CSS radius matches the macOS corner curve. The website turns them into 1x and 2x WebP at build time and keeps the alpha.
4. For iPhone, set the simulator's status bar with `xcrun simctl status_bar <device> override --time 9:41 --batteryState charged --batteryLevel 100`, capture with `xcrun simctl io <device> screenshot`, and save in `docs/media/ios/`.
