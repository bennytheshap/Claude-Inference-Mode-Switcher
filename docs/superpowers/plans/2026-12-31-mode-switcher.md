# Mode switcher implementation plan

**Goal:** build the app in `../specs/2026-12-31-mode-switcher-design.md`.
**Tech:** Swift 6, AppKit, XCTest, macOS 14+. No dependencies, no sandbox, signed to run locally.

- [x] `Core/ConfigStore.swift`: `DeploymentMode`, `ConfigStore(url:)`, `currentMode()`, `setMode(_:) throws`. Tests in `Tests/ConfigStoreTests.swift`: other settings kept, permissions kept, symlink kept, invalid file untouched, missing file created.
- [x] `Core/ClaudeApp.swift`: `isRunning`, `quit(timeout:)`, `open()`. Check against a stand-in app, not the real Claude.
- [x] `App/MenuController.swift`, `App/main.swift`: menu, prompt, restart flow. Check end to end with a temporary config and the stand-in app.
- [x] Build Release, launch, confirm there is no Dock icon.
