# Release script implementation plan

**Goal:** build `scripts/release.sh` from `../specs/2026-12-31-release-script-design.md`.
**Tech:** bash 3.2 (the macOS system bash), `xcodebuild`, `gh`. No dependencies.

**Decisions**
- Build from a `git archive` export of `HEAD`, so the published app is exactly the tagged commit even if files change meanwhile.
- Run the tests and the archive at the same time, with separate derived data. Both must pass.
- Notarize with `-exportArchive` (`developer-id`, `upload`), then retry `-exportNotarizedApp` until it succeeds or 30 minutes pass.
- Run all checks on a copy unpacked from the final zip, so what is checked is what people download.
- Dry-run zips end in `-dry-run.zip`: they are development-signed and not for distribution.

**Tasks**
- [x] `scripts/release.sh`. Check with stand-in `gh` and `xcodebuild`: bad version, dirty tree, wrong branch, unpushed commit, used tag, existing draft, no write access, failing tests, failing upload and a declined confirmation all stop before `gh release create`.
- [x] "Cutting a release" in `README.md`.
- [x] Real dry run: tests pass, version and build number are right, both architectures are present, `build/` is unchanged.
- [x] With the owner's go-ahead: sign and notarize through Apple, then decline to publish.
