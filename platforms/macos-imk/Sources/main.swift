import Cocoa
import InputMethodKit

let info = Bundle.main.infoDictionary
let connectionName = (info?["InputMethodConnectionName"] as? String) ?? "com.example.inputmethod.ImeMbt.Connection"
let bundleId = Bundle.main.bundleIdentifier ?? "com.example.inputmethod.ImeMbt"

// Configure the persistent async worker before any controller can process keys.
// An empty value clears the stored command (the host still honours
// IME_MBT_WORKER_CMD as a fallback).
_ = ime_mbt_host_init()
let workerCommand = (info?["IMEWorkerCommand"] as? String) ?? ""
_ = workerCommand.withCString { ptr in
  ime_mbt_host_set_worker_command(ptr)
}

// Keep the IMKServer alive for the lifetime of the process.
let imkServer = IMKServer(name: connectionName, bundleIdentifier: bundleId)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)

// Stop the warm worker when the application terminates. Controllers also
// release it when the last live controller closes.
NotificationCenter.default.addObserver(
  forName: NSApplication.willTerminateNotification,
  object: nil,
  queue: .main
) { _ in
  ime_mbt_host_shutdown_worker()
}

RunLoop.main.run()
