# Claude deployment mode switcher: design

**Intent:** switch Claude Desktop between the Claude subscription (`1p`) and third-party inference (`3p`) from the menu bar. No Dock icon.

**Config file:** `~/Library/Application Support/Claude-3p/claude_desktop_config.json`, key `deploymentMode`. Claude Desktop reads the key from this folder in both modes; the same key in `Claude/` is ignored. (Found by reading the installed app's bundle on 2026-12-31.)

**Behavior**
- Menu: Use Claude Subscription, Use 3P Inference (checkmark on the saved mode), Quit.
- Choosing a mode changes only `deploymentMode`; all other settings are kept. Key order may change. A file that isn't a JSON object is reported and left untouched. A missing file is created.
- Then ask whether to restart Claude Desktop, defaulting to Yes. If it isn't running, offer to open it, defaulting to No. Escape always means No.
- Restart: quit normally, wait for exit, write the mode again, reopen. The second write is needed because a running Claude keeps settings in memory and may save over ours. Never force quit; on timeout, tell the user.

**Non-goals:** launch at login, configuring the 3P provider.

**Approaches:** a native AppKit app in an Xcode project (chosen: easy to open, sign and change); a Swift package plus bundling script (more manual); a shell script (no menu bar UI).
