# Local data and credential handling

Bucketdeck has no app database. Non-secret connection settings live in `~/Library/Application Support/OpenBucket/profiles.json`, within a user-only directory and with user-only file permissions. The JSON contains a random credential reference, not the access key, secret key, or session token. If `profiles.json` cannot be read, Bucketdeck moves it aside as `profiles.unreadable-<timestamp>.json` in the same folder instead of overwriting it on the next save.

Credentials are stored as generic password items in the login Keychain only. Editing a connection updates its existing Keychain item in place. The data-protection Keychain would need a Keychain access-group entitlement backed by a provisioning profile; this project ships neither, so no build, including signed Developer ID releases, uses it. The app reads a connection's credentials from the Keychain once when the connection is selected and keeps them in memory while it stays selected.

Image and video thumbnails are downloaded only for objects up to 8 MB; larger images can still show the thumbnail embedded in their first 256 KB, read with a range request. Quick Look preview is an explicit action and has a 64 MB limit. Their local copies use private (`0700`) temporary directories and are removed after use. A crash can leave a temporary preview until the operating system clears its temporary directory. Files dragged to Finder are downloaded into the same kind of private temporary directory; because Bucketdeck can't tell when the receiving app has finished copying, those copies are left for macOS to clean up. Videos too large for Quick Look play inline from a one-hour presigned link and are not written to disk.

Downloads stream into the system's temporary-items folder on the destination volume, which macOS cleans up, then move into place atomically only after the transfer completes. A failed or cancelled download leaves an existing destination intact. Saved files get normal user file permissions, like any other file you save.

A batch download creates a new `Bucketdeck Export-*` folder inside the chosen directory; completed files stay there if a later file fails or the batch is cancelled. Each file name is derived from the object key and reduced to a single safe path component, so a key can never place a file outside that folder. Names are made unique case-insensitively, so two selected objects never overwrite each other, even on a case-insensitive volume.

The sample files are part of the app and live in memory. Their connections never reach the network.

Scheduled Backups keeps its list of folders, destinations and recent results in `backups.json` beside `profiles.json`, readable only by you. It holds local paths and a reference to the connection, no keys. Quick Share's destination and link settings are ordinary preferences.

The demo seeder in `scripts/` is separate from the app. It reads credentials from environment variables, passes them to `curl` on standard input rather than on the command line, and uploads only the demo objects to the buckets you choose. It does not modify the app's Keychain or profile file.

## What the app contacts

Bucketdeck talks to the storage endpoints of your connections, and to AWS sign-in services when a connection uses an AWS CLI profile that needs them. There is no account, no analytics and no crash reporting. One other request exists: **Check for Updates** asks GitHub for the newest release, when you choose it or once a day if you turn that on. It sends nothing about you or your storage.

Updates are installed with [Sparkle](https://sparkle-project.org). The app checks Koative’s Ed25519 signature on the list of versions and on the download before it opens either, so someone who could change the files on GitHub still couldn’t hand you a different app. If Koative ever lost that key, an update would have to carry its Apple Developer ID signature and Apple’s notarization instead. Nothing is downloaded or installed until you choose it, unless you turn on **Install updates automatically**.

## Licenses

A Pro license key contains the buyer's name and email address, an order number and a date, signed with Koative's private key (Ed25519). The app checks the signature on your Mac against a public key built into it, stores the key as a preference, and never sends it anywhere. Treat the key as personal: anyone who has it can read the name and address in it.

## Changes to S3

Every connection starts read-only. Upload, New Folder, rename, Move To, Delete, Restore and metadata editing are available only after **Allow changes** is turned on in that connection's settings; connections saved by earlier versions load with it off. The app checks the setting again before each request rather than relying on disabled menu items. Credentials that can't write still fail at S3 with an access-denied message.

Uploading a folder sends its regular files and skips hidden files (such as `.DS_Store`) and symbolic links. Rename and Move To copy each object and delete the source only after its copy succeeded. Delete asks for confirmation; on a bucket without versioning it is permanent, and on a versioned bucket it adds delete markers that Show Deleted Files can restore. Saving metadata rewrites the object in place.

Sync in Compare with Local Folder runs only after a complete comparison and a confirmation that lists what it will do. It never deletes on either side. **Update S3** needs **Allow changes** and replaces changed objects; the confirmation says so when the bucket has no versioning. **Update Mac** only reads S3: each download is written to a temporary file on the same volume first, and only once it has finished does the file it replaces move to the Trash and the new copy take its place, so a failed or cancelled download leaves the old file where it was. Keys that would resolve outside the chosen folder (such as `../`) are refused.

Scheduled Backups uploads new and changed files the same way as Update S3, and also a file that is newer on the Mac when the checksums can't be compared. It never deletes, on either side, and a connection that isn't allowed to change files can't be chosen. **Copy to Another Connection** passes files through this Mac: each is downloaded to a private temporary folder, uploaded, and removed. Discarding unfinished uploads in Cost Insights asks first and names what will be removed; one that is still running would fail.

## iPhone and iPad

The iOS app follows the same rules. Keys are Keychain items that can be read only while the device is unlocked and never move to another device, not even in a backup. The optional lock asks for Face ID, Touch ID or the passcode when you come back, and covers the app, sheets included, in the app switcher. Copies made for previews, sharing and uploads are removed after use, and what a crash left behind at the next launch. Purchases go through the App Store.

## Share links

Share links are presigned `GET` URLs signed on this Mac with the connection's credentials; no request is made to create them. Anyone with the link can download that object (or that version) until it expires, after 15 minutes to 7 days. When the connection uses temporary credentials, the link can't outlive them, so its expiry is shortened to match.
