<div align="center">

<img src="brand/banner/bucketdeck-banner.jpg" alt="Bucketdeck, the S3 browser for people who live in buckets: a glass bucket full of colorful things">

# Bucketdeck

**Browse, preview, share and manage the files in your buckets, natively on macOS.**

<a href="https://github.com/koative/bucketdeck/releases/latest/download/Bucketdeck-macOS.dmg"><img src="https://img.shields.io/badge/Download_for_macOS-0A84FF?style=for-the-badge&logo=apple&logoColor=white" height="40" alt="Download Bucketdeck for macOS"></a>

**Website:** [bucketdeck.com](https://bucketdeck.com)

![Latest release](https://img.shields.io/github/v/release/koative/bucketdeck?label=latest&color=18181b)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-18181b?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-f05138?logo=swift&logoColor=white)
![GPL-3.0 license](https://img.shields.io/badge/license-GPL--3.0-8b8bd4)
[![Listed on OpenMacApps](https://openmacapps.com/badge.svg)](https://openmacapps.com/apps/bucketdeck/)

</div>

Bucketdeck is a Mac app for Amazon S3 and S3-compatible object stores, formerly called OpenBucket. Every connection is read-only until you turn on **Allow changes** for it. It is written in SwiftUI with [Soto](https://github.com/soto-project/soto) behind a replaceable S3 adapter, and it stays focused on S3 rather than adding unrelated file protocols.

You don't need an account to look around: **Explore Sample Files** on the welcome screen opens two made-up buckets that live in memory. Everything works in them, and nothing leaves your Mac.

## Download

Use the **Download for macOS** button above: it always fetches the newest signed and notarized `Bucketdeck-macOS.dmg` from [GitHub Releases](https://github.com/koative/bucketdeck/releases/latest). Open the DMG, drag Bucketdeck to Applications, and launch it from there. Bucketdeck runs on Apple silicon and Intel Macs with macOS 26 or later; every release lists its changes and a SHA-256 checksum. See [how releases are prepared](docs/RELEASING.md).

Or install it with [Homebrew](https://brew.sh) from Koative's tap, which follows each new release:

```sh
brew trust koative/tap
brew install --cask koative/tap/bucketdeck
```

## See it in action

The screenshots show the app with the sample files that come with it. The brand in them doesn't exist; its pictures are drawn by [a script in this repository](scripts/artwork).

![A campaign folder as a grid of large, colorful product shots. A picture of violet headphones is selected; the Info panel shows its preview, download button and details, and a floating bar offers Share Link, Move, Delete and Download](docs/media/browser-grid.png)

![The same folder as a list with name, size, modified and kind columns, one picture selected and shown in the Info panel](docs/media/browser-list.png)

![Storage Overview of a whole bucket, 616.68 GB in 356 objects: a treemap of its folders, with masters taking 37.7%, colored by the kind of files inside](docs/media/storage-overview.png)

![Cost Insights for the same bucket: $14.07 a month, what each folder costs, what unfinished uploads and earlier versions add, and what a colder storage class would save](docs/media/cost-insights.png)

## What works

| Area | Current behavior |
| --- | --- |
| Connections | Multiple profiles; endpoint shapes for Amazon S3, Cloudflare R2, Backblaze B2, Wasabi, DigitalOcean Spaces and Hetzner Object Storage, so they need only a region or an R2 account ID; any other HTTP or HTTPS endpoint with region and addressing style; access keys with an optional session token or a named AWS CLI profile (static keys, roles, IAM Identity Center after `aws sso login`) |
| Restricted accounts | Open a known bucket without account-wide `ListBuckets` permission; start in a chosen folder |
| Getting around | A card for every bucket; ⌘K goes to any connection, bucket, folder or command by part of its name |
| Browsing | Grid and sortable native table, breadcrumb path, folder navigation, `s3://` links (also opened from other apps) and S3 console URLs in Go to Location, favorites and recent folders per connection, filter and search below the current folder, refresh, incremental `ListObjectsV2` loading |
| Selection and commands | Native multi-selection in grid and list (⌘A, ⇧-click, ⌘-click); menu commands and shortcuts for the enclosing folder (⌘↑), back and forward (⌘[ ⌘]), grid and list (⌘1 ⌘2), Find (⌘F) and the Info panel (⌥⌘I); context menus; Copy S3 URI |
| Media and details | Image and video thumbnails with a Show Previews toggle; Quick Look with Space or ⌘Y; inline video playback; HEAD details, user metadata, tags and photo EXIF in the Info panel |
| Versions | Version history per file with Quick Look, download and restore; Show Deleted Files (⇧⌘.) and Browse As Of a date on versioned buckets |
| Downloads and links | File, batch and whole-folder downloads with byte progress, cancellation and failed-key reporting; several transfers at once, each moving four files at a time; drag files out to Finder; presigned share links (15 minutes to 7 days) with QR code |
| Changes | With **Allow changes** on: upload files and folders (⌘U, toolbar or Finder drop; large files in multipart parts), New Folder (⇧⌘N), rename, Move To or drag items onto a folder, a parent in the path bar or a sidebar folder (hold ⌥ to copy instead), Delete (⌘⌫), restore versions and deleted files, edit content headers, metadata and tags. Existing names prompt Replace, Keep Both or Skip |
| Insight and sync | Storage Overview: treemap of a folder by size and kind, storage classes and largest files. Compare with Local Folder: checks a local copy against S3 by size and checksum, then optionally **Update S3** or **Update Mac** with the new and changed files; nothing is deleted on either side, and replaced local files go to the Trash |
| Buckets | New buckets, optionally with versioning turned on |
| Shortcuts | App Intents for opening a favorite or an `s3://` location and copying a share link; favorites appear in Spotlight |
| Secrets | Access keys and session tokens in macOS Keychain; non-secret connection settings in a user-only profile file |

### Bucketdeck Pro

Four features are part of Pro, a one-time purchase with a free trial: [bucketdeck.com/pro](https://bucketdeck.com/pro). Everything in the table above is free and stays free.

| Feature | What it does |
| --- | --- |
| Cost Insights | What each folder costs a month at the provider's public price or your own, what unfinished uploads and earlier versions add, and which old files a colder storage class would hold for less |
| Quick Share | Drop a file on the menu bar item: it is uploaded, and its link is on the clipboard |
| Copy Between Providers | Copies a folder to another connection, checks every file, and continues where it stopped |
| Scheduled Backups | Keeps folders on this Mac backed up to a bucket, hourly to weekly. It never deletes anything there |

License keys are checked on your Mac, without a server. Pro's code isn't in this repository: the download includes it, and a build from source is the complete free app without it.

### iPhone and iPad

`Mobile/` holds a native app for iPhone and iPad on the same S3 engine: browse, preview, search, share, upload, look back in time, and see what a bucket costs. It isn't released yet. To try it, run the `BucketdeckMobile` scheme.

<p>
<img src="docs/media/ios/home.png" width="24%" alt="Buckets as a deck of colored cards with size and monthly cost">
<img src="docs/media/ios/folder.png" width="24%" alt="A campaign folder as a gallery of product shots">
<img src="docs/media/ios/share.png" width="24%" alt="The Share as Link sheet with a QR code and a choice of how long the link works">
<img src="docs/media/ios/insights.png" width="24%" alt="What a bucket costs a month, by folder">
</p>

### Outside its scope

Two-way sync, Finder mounting, permanent deletion of individual versions and non-S3 protocols. [Compatibility details](docs/compatibility.md) document endpoint paths, the S3 operations used, and provider test status; [security details](docs/security.md) explain local storage, temporary files, and what changes S3.

## Connect to S3

After installing the app:

1. Choose **Add Connection**.
2. Pick the **Provider** and enter its region (for Cloudflare R2, the account ID instead); the endpoint fills in. For anything else, choose **Other S3-compatible** and enter the endpoint URL and region. For a custom service such as Garage, choose **Path style** if its buckets live beneath the endpoint path.
3. Enter an access key and secret. Set **Known bucket** when the key cannot list all buckets. **Starting folder** is optional and opens a folder inside that bucket.
4. Test the connection, save it, and browse. Use the toolbar's location action to jump directly to `s3://bucket/folder/`. To upload or change files, edit the connection and turn on **Allow changes**.

The endpoint URL path and the starting folder are separate. For example, endpoint `https://store.example.com/s3/`, known bucket `photos`, and starting folder `2026/travel/` address objects under the bucket without dropping `/s3/` from the signed request. A proxy must preserve the signed request path. See [endpoint behavior](docs/compatibility.md#endpoint-paths).

## Build and test

Building from source requires **macOS 26 or later** and **Xcode 27**. Open `Bucketdeck.xcodeproj`, select the `Bucketdeck` scheme, and run it on your Mac. The Xcode project is committed; [XcodeGen](https://github.com/yonaskolb/XcodeGen) is needed only after changing `project.yml`:

```sh
xcodegen generate --spec project.yml
```

The format check and the tests are in [CONTRIBUTING.md](CONTRIBUTING.md). Unit tests need no AWS account. The optional live S3 test uses an isolated bucket and environment variables documented in [compatibility testing](docs/compatibility.md#live-compatibility-test). For every change outside `site/`, GitHub Actions runs the format check, the package, Mac and iPhone tests, and a check that the committed Xcode project matches `project.yml` on an Xcode 27 runner.

### Website

The website at [bucketdeck.com](https://bucketdeck.com) lives in `site/` and is built with [Astro](https://astro.build) and [Bun](https://bun.sh) 1.4.3 or later:

```sh
cd site && bun install && bun run dev
```

[`.github/workflows/site.yml`](.github/workflows/site.yml) builds it and deploys it to GitHub Pages on pushes to `main` that touch `site/` (or the screenshots and app icon it uses), and again when a release is published so the page shows the newest version.

## How the code is organized

```mermaid
flowchart LR
    UI[Mac app] --> Core[BucketdeckCore]
    Mobile[iPhone and iPad app] --> Core
    UI --> Local[Profiles + Keychain]
    Core --> Port[S3Repository protocol]
    Port --> Adapter[BucketdeckS3 adapter]
    Adapter --> Soto[Soto]
    Soto --> Store[(S3 endpoint)]
```

`BucketdeckCore` owns S3 values and browsing state. `BucketdeckS3` adapts Soto and keeps SDK types outside the UI. `BucketdeckApp` and `MobileApp` wire them together. The adapter boundary allows the SDK implementation to change without reshaping the browser.

| Folder | What is in it |
| --- | --- |
| `App` | The Mac app's windows and commands |
| `Mobile` | The iPhone and iPad app's screens |
| `Shared` | What both apps need below their screens: connections, transfers, scans, the samples and the app icon |
| `Packages/Bucketdeck` | S3 itself: `BucketdeckCore`, `BucketdeckS3`, and `BucketdeckUpdates` for the Mac app's updates |
| `AppTests`, `MobileTests` | Tests that run inside each app; the package has its own |
| `site` | [bucketdeck.com](https://bucketdeck.com) |
| `docs`, `brand`, `scripts` | Guides, release notes and screenshots; the icon and banners; release, price and artwork scripts |

Contributions are welcome; read [CONTRIBUTING.md](CONTRIBUTING.md). Report vulnerabilities privately as described in [SECURITY.md](SECURITY.md).

## License

Copyright © 2026 Koative LLC. Bucketdeck is free software: you can redistribute and modify it under the terms of the [GNU General Public License, version 3](LICENSE). Anyone who distributes a modified version must publish its source code under the same license. Releases up to and including v0.2.3 were published under the MIT License, and those releases keep it.

The Bucketdeck name and app icon identify Koative LLC's builds and are not covered by the license; a distributed fork needs its own name and icon.

Made by [koative](https://koative.com)
