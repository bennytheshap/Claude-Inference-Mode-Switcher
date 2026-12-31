# Claude Inference Mode Switcher

<img width="246" height="131" alt="Screenshot of dropdown menu" src="https://github.com/user-attachments/assets/5e4935c6-4a09-4b61-bbf7-f2e2c3ea67c4" />


This small macOS menu bar app switches Claude Desktop between using a Claude Subscription plan and using a third-party inference provider, restarting Claude Desktop when the setting is changed. 

To configure one or more third-party inference providers using Claude Desktop, see the [In-app configuration guide](https://claude.com/docs/third-party/claude-desktop/in-app-configuration).


## Cutting a release

Releases are built, signed and notarized on a Mac, then published to GitHub by one script. You need:

- Xcode, signed in (Settings > Accounts) to the Apple Developer team set in the project, with permission to sign with Developer ID
- The [GitHub CLI](https://cli.github.com), logged in with `gh auth login`
- A clean `main` branch that has been pushed

Rehearse first. This runs the tests, builds the app and packages it, but uploads and publishes nothing:

```sh
scripts/release.sh 1.0 --dry-run
```

Then run it for real:

```sh
scripts/release.sh 1.0
```

This also notarizes the app with Apple, which usually takes a few minutes, and asks before it creates the `v1.0` tag and release. You can type the version as `1.0` or `v1.0`; the tag is `v1.0` either way. That is the only place to set it; the build number is the number of commits.
