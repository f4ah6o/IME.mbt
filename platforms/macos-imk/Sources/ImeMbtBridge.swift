import Cocoa

/// One async request decoded from TurnPatch JSON.
struct ImeAsyncRequest {
  var ticketId: UInt64 = 0
  var generation: UInt64 = 0
  var tag = ""
  var payload = ""
}

/// One TurnPatch decoded from the shared C ABI JSON output.
struct ImePatch {
  var consumed = false
  var commitText: String?
  var preeditText: String?
  /// Styled preedit clauses from preedit.segments (text + style name).
  var preeditSegments: [(text: String, style: String)] = []
  var preeditCursorUtf8 = 0
  var candidates: [String] = []
  var selected = 0
  var candidatesVisible = false
  var deleteBeforeUtf16 = 0
  var deleteAfterUtf16 = 0
  var asyncRequests: [ImeAsyncRequest] = []
  /// Exact latest TurnPatch JSON, used to persist storage_writes.
  var rawJson = ""
}

/// Process-wide session bookkeeping so the warm async worker is only shut down
/// when the last controller closes (or when the application terminates).
final class ImeMbtRuntime {
  static let shared = ImeMbtRuntime()
  private let lock = NSLock()
  private var liveSessions = 0

  func sessionCreated() {
    lock.lock()
    liveSessions += 1
    lock.unlock()
  }

  func sessionDestroyed() {
    lock.lock()
    liveSessions = max(0, liveSessions - 1)
    let isLast = liveSessions == 0
    lock.unlock()
    if isLast {
      ime_mbt_host_shutdown_worker()
    }
  }
}

/// Owns one ime.mbt engine/session pair for an input controller.
final class ImeMbtSession {
  private var engineId: Int32 = 0
  private var sessionId: Int32 = 0
  private(set) var stateDir = ""
  private var didAutoload = false
  private var closed = false

  init?() {
    guard ime_mbt_host_init() != 0 else { return nil }
    engineId = ime_mbt_engine_new()
    guard engineId > 0 else { return nil }
    sessionId = ime_mbt_session_new(engineId)
    guard sessionId > 0 else {
      ime_mbt_engine_free(engineId)
      return nil
    }
    stateDir = ImeMbtSession.resolveStateDir()
    ImeMbtRuntime.shared.sessionCreated()
  }

  deinit {
    if sessionId > 0 { ime_mbt_session_free(sessionId) }
    if engineId > 0 { ime_mbt_engine_free(engineId) }
    close()
  }

  /// Release process-wide resources owned on behalf of this controller once.
  func close() {
    guard !closed else { return }
    closed = true
    ImeMbtRuntime.shared.sessionDestroyed()
  }

  func activate() {
    ime_mbt_session_activate(sessionId)
    if !didAutoload {
      didAutoload = true
      autoloadHistory()
    }
  }

  func deactivate() {
    ime_mbt_session_deactivate(sessionId)
  }

  func reset() {
    ime_mbt_session_reset(sessionId)
  }

  func selectCandidate(_ index: Int) {
    ime_mbt_session_select_candidate(sessionId, Int32(index))
  }

  func setCursorRect(x: Int, y: Int, width: Int, height: Int) {
    ime_mbt_session_set_cursor_rect(sessionId, Int32(x), Int32(y), Int32(width), Int32(height))
  }

  /// Load the persisted state blob (for example "history") once on activation.
  private func autoloadHistory() {
    guard !stateDir.isEmpty else { return }
    "history".withCString { keyPtr in
      stateDir.withCString { dirPtr in
        _ = ime_mbt_host_autoload_session_key(sessionId, dirPtr, keyPtr)
      }
    }
  }

  /// Send the up-to-64 UTF-16-code-unit left context around the cursor.
  /// The MoonBit UTF-16 string is owned by this call and decref'd afterwards.
  func setSurrounding(text: String, cursorUtf16: Int, anchorUtf16: Int) {
    let cursor = Int32(clamping: cursorUtf16)
    let anchor = Int32(clamping: anchorUtf16)
    text.withCString { utf8Ptr in
      guard let moonString = ime_mbt_host_string_from_utf8(utf8Ptr) else { return }
      ime_mbt_session_set_surrounding_utf16(sessionId, moonString, cursor, anchor)
      moonbit_decref(UnsafeMutableRawPointer(moonString))
    }
  }

  /// Persist any storage_writes carried by this exact TurnPatch JSON.
  func persistStorage(rawJson: String) {
    guard !rawJson.isEmpty, rawJson != "{}", !stateDir.isEmpty else { return }
    rawJson.withCString { jsonPtr in
      stateDir.withCString { dirPtr in
        _ = ime_mbt_host_apply_patch_storage(sessionId, jsonPtr, dirPtr)
      }
    }
  }

  /// Deliver an async worker result for the given ticket/generation.
  func deliverAsync(ticketId: UInt64, generation: UInt64, payload: String) {
    _ = payload.withCString { ptr in
      ime_mbt_host_deliver_async(sessionId, ticketId, generation, ptr)
    }
  }

  /// Run one host async query. This blocks until the handler/worker replies, so
  /// callers must invoke it off the main thread. The malloc'ed result string is
  /// copied and freed here before returning.
  static func runAsyncQuery(tag: String, payload: String) -> String? {
    return tag.withCString { tagPtr in
      payload.withCString { payloadPtr in
        guard let cstr = ime_mbt_host_run_async_query(tagPtr, payloadPtr) else {
          return nil
        }
        defer { ime_mbt_host_free_cstr(cstr) }
        return String(cString: cstr)
      }
    }
  }

  /// Forward a macOS virtual key code. Returns (consumed, patch).
  func processKey(
    keycode: UInt16,
    modifiers: UInt32,
    phase: Int32 = IME_MBT_PHASE_PRESS
  ) -> (Bool, ImePatch) {
    let consumed = ime_mbt_host_process_key(
      sessionId, IME_MBT_KEY_MACOS, UInt32(keycode), 0, 0, modifiers, phase) != 0
    return (consumed, takePatch())
  }

  /// Fetch and decode the latest TurnPatch JSON.
  func takePatch() -> ImePatch {
    var patch = ImePatch()
    var length: Int32 = 0
    guard let cstr = ime_mbt_host_patch_to_cstr(sessionId, &length) else { return patch }
    let text = String(cString: cstr)
    ime_mbt_host_free_cstr(cstr)
    // Keep the exact JSON even when a field fails to decode, so storage_writes
    // can still be persisted.
    patch.rawJson = text
    guard !text.isEmpty,
          let data = text.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return patch
    }
    patch.consumed = (obj["consumed"] as? Bool) ?? false
    if let commit = obj["commit_text"] as? String { patch.commitText = commit }
    if let preedit = obj["preedit"] as? [String: Any] {
      patch.preeditText = preedit["plain_text"] as? String
      if let segments = preedit["segments"] as? [[String: Any]] {
        patch.preeditSegments = segments.compactMap { segment in
          guard let segText = segment["text"] as? String else { return nil }
          let style = (segment["style"] as? String) ?? "default"
          return (text: segText, style: style)
        }
      }
    }
    patch.preeditCursorUtf8 = (obj["preedit_cursor_utf8"] as? Int) ?? 0
    patch.deleteBeforeUtf16 = (obj["delete_before_utf16"] as? Int) ?? 0
    patch.deleteAfterUtf16 = (obj["delete_after_utf16"] as? Int) ?? 0
    if let candidates = obj["candidates"] as? [String: Any] {
      patch.candidatesVisible = (candidates["visible"] as? Bool) ?? false
      patch.selected = (candidates["selected"] as? Int) ?? 0
      if let items = candidates["items"] as? [[String: Any]] {
        patch.candidates = items.compactMap { $0["text"] as? String }
      }
    }
    if let asyncList = obj["async_requests"] as? [[String: Any]] {
      patch.asyncRequests = asyncList.map { item in
        var request = ImeAsyncRequest()
        if let idString = item["id"] as? String {
          request.ticketId = UInt64(idString) ?? 0
        } else if let idNumber = item["id"] as? NSNumber {
          request.ticketId = idNumber.uint64Value
        }
        if let genString = item["generation"] as? String {
          request.generation = UInt64(genString) ?? 0
        } else if let genNumber = item["generation"] as? NSNumber {
          request.generation = genNumber.uint64Value
        }
        request.tag = (item["request_tag"] as? String) ?? (item["tag"] as? String) ?? ""
        request.payload = (item["payload"] as? String) ?? ""
        return request
      }
    }
    return patch
  }

  /// Compute the per-user state directory via the host helper, falling back to
  /// the same macOS layout if the helper rejects the identifier.
  private static func resolveStateDir() -> String {
    let bundleId = Bundle.main.bundleIdentifier ?? "com.example.inputmethod.MyIME"
    var buffer = [CChar](repeating: 0, count: 4096)
    let ok: Int32 = bundleId.withCString { idPtr in
      buffer.withUnsafeMutableBufferPointer { buf in
        ime_mbt_host_default_state_dir(idPtr, buf.baseAddress, buf.count)
      }
    }
    if ok != 0 {
      let path = String(cString: buffer)
      if !path.isEmpty { return path }
    }
    let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
    let sanitized = String(bundleId.map { allowed.contains($0) ? $0 : "_" })
    guard !sanitized.isEmpty else { return "" }
    return NSHomeDirectory() + "/Library/Application Support/ime.mbt/" + sanitized
  }
}

func imeMbtModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
  var mods: UInt32 = 0
  if flags.contains(.shift) { mods |= UInt32(IME_MBT_MOD_SHIFT) }
  if flags.contains(.control) { mods |= UInt32(IME_MBT_MOD_CTRL) }
  if flags.contains(.option) { mods |= UInt32(IME_MBT_MOD_ALT) }
  if flags.contains(.command) { mods |= UInt32(IME_MBT_MOD_SUPER) }
  if flags.contains(.capsLock) { mods |= UInt32(IME_MBT_MOD_CAPS_LOCK) }
  return mods
}

/// Convert a UTF-8 byte offset into a UTF-16 code-unit offset (NSRange units).
func utf8ToUtf16Offset(_ text: String, _ utf8Offset: Int) -> Int {
  let bytes = Array(text.utf8)
  let clamped = max(0, min(utf8Offset, bytes.count))
  let prefix = String(decoding: bytes[0..<clamped], as: UTF8.self)
  return prefix.utf16.count
}

/// Return at most `maxUnits` UTF-16 code units from the start of `text`.
func utf16Prefix(_ text: String, _ maxUnits: Int) -> String {
  if maxUnits <= 0 { return "" }
  let units = Array(text.utf16)
  if units.count <= maxUnits { return text }
  return String(decoding: units.prefix(maxUnits), as: UTF16.self)
}
