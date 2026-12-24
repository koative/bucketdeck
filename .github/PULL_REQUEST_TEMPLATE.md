## What changed and why

<!-- Link the issue this addresses, if any. -->

## Checks

App changes (see [CONTRIBUTING.md](https://github.com/koative/bucketdeck/blob/main/CONTRIBUTING.md)):

- [ ] The format check and the package, Mac and iPhone tests listed there pass
- [ ] After changing `project.yml`: ran `xcodegen generate --spec project.yml` and committed `Bucketdeck.xcodeproj`
- [ ] After a dependency change: committed the updated `Packages/Bucketdeck/Package.resolved`
- [ ] New write actions: name the S3 operation, progress, cancellation, partial failure and versioned-bucket behavior, and extend `writeRoundTrip`

Website changes in `site/`:

- [ ] `bun run test`, `bun run check` and `bun run build` pass in `site/`

Every change:

- [ ] No access keys, secrets, session tokens, profile files, presigned links or authorization headers are committed
