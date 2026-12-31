# Release script: design

**Intent:** one repeatable command that tests, builds, signs, notarizes, packages and publishes the app as a GitHub release with the right version number.

**Command:** `scripts/release.sh <version>`, for example `scripts/release.sh 1.0`. `--dry-run` rehearses it without contacting Apple's notary service or changing anything on GitHub.

**Steps**
1. Check the version is `X.Y` or `X.Y.Z`, the tools and `gh` login are present, the working tree is clean, `main` is checked out and matches `origin/main`, and neither the tag nor the release exists. In a dry run, problems with the repo's state are warnings.
2. Run the tests.
3. Archive a universal Release build. The typed version becomes `MARKETING_VERSION`; the commit count becomes `CURRENT_PROJECT_VERSION`. No project file is edited.
4. *(Dry run skips to step 6.)* Sign with Developer ID and upload for notarization through Xcode's own account, then wait for the result, with a time limit.
5. Check the signature, team, hardened runtime, stapled ticket and Gatekeeper verdict.
6. Check the version, build number and both architectures, then zip as `ClaudeDeploymentModeSwitcher-<version>.zip`.
7. *(Dry run stops here.)* Show the version, commit, repo and file, and ask for confirmation. Then create the GitHub release and its tag `v<version>` at the tested commit, with generated notes and the zip attached.

**Constraints**
- Works in a temporary folder and never touches `build/`, where a copy may be running. The folder is kept, and its path printed, so the zip and logs can be inspected.
- Any failure stops the script before publishing. Nothing is tagged until everything else has passed.
- No secrets in the repo or in the script.

**Approaches:** a script on this Mac (chosen: uses the existing Xcode signing, needs no stored credentials, can be rehearsed); GitHub Actions on a pushed tag (clean public builds, but needs Apple credentials as secrets and a matching Xcode version).

**Signing:** command-line signing and notarizing with Xcode's account was confirmed with a test build on 2026-12-31. If it ever stops working, the fallback is a `notarytool` keychain profile and a Developer ID certificate, both set up by the owner.

**Non-goals:** auto-update, DMG, Homebrew, App Store, CI.

**README:** a short "Cutting a release" section covering prerequisites, the dry run and the real command.
