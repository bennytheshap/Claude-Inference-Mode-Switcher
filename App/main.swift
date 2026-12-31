import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = MenuController(store: ConfigStore(url: ConfigStore.defaultURL), claude: ClaudeApp())
app.run()
