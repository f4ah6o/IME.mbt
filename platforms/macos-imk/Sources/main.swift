import Cocoa
import InputMethodKit

let info = Bundle.main.infoDictionary
let connectionName = (info?["InputMethodConnectionName"] as? String) ?? "com.example.inputmethod.ImeMbt.Connection"
let bundleId = Bundle.main.bundleIdentifier ?? "com.example.inputmethod.ImeMbt"

// Keep the IMKServer alive for the lifetime of the process.
let imkServer = IMKServer(name: connectionName, bundleIdentifier: bundleId)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
RunLoop.main.run()
