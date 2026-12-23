<!-- On release: rename to vVERSION.md, add the "# Bucketdeck vVERSION" heading and the install section of earlier notes. -->

A new look, sample files to try everything on, and Bucketdeck Pro.

## New

- **Your buckets as a deck.** Every connection opens on a card per bucket, each in its own color, with its size and what it is made of once you have measured it.
- **Explore Sample Files.** Two made-up buckets that live in memory. Try uploads, versions, restore and Compare without an account.
- **⌘K** goes to any connection, bucket, folder or command by part of its name.
- **New Bucket**, with versioning if you want it.
- Paste an AWS config, `.env` lines or an access key into the connection form and the fields fill themselves in.
- Optional daily check for a newer version. It is off until you turn it on.

## Bucketdeck Pro

Everything you could do before stays free. Pro adds four things, with a 14-day trial that starts inside the app and asks for nothing:

- **Cost Insights:** what each folder costs a month, and what unfinished uploads and earlier versions add without showing up in any folder.
- **Quick Share:** drop a file on the menu bar and paste its link.
- **Copy Between Providers:** copy a folder to another connection, checked file by file, and continue where it stopped.
- **Scheduled Backups:** keep folders on your Mac backed up to your own bucket. Nothing there is ever deleted.

## Changed

- A new app icon: a glass bucket holding a photo, a video and an audio card. The app uses the same colors for those files.
- The browser, Info panel, Storage Overview and Compare were redesigned. Previews come first, and actions for the selected files float above them.
- A starting folder typed without its final slash now means the folder. Before, uploads there could end up next to it, under a name like `photosIMG_1.jpg`.

## Fixed

- A file that changes while it is being uploaded is reported instead of being stored half old, half new.
- With several connections, an `s3://` link opens in the one that has the bucket, not in whichever was selected.
- Compare notices a large changed file even when its size stayed the same, if Bucketdeck uploaded it.
