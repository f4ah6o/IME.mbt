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
  var preeditCursorUtf8 = 0
  var candidates: [String] = []
  var selected = 0
  var candidatesVisible = false
  var deleteBeforeUtf16 = 0
  var deleteAfterUtf16 = 0
  var asyncRequests: [ImeAsyncRequest] = []
}

/// Owns one ime.mbt engine/session pair for an input controller.
final class ImeMbtSession {
  private var engineId: Int32 = 0
  private var sessionId: Int32 = 0

  init?() {
    guard ime_mbt_host_init() != 0 else { return nil }
    engineId = ime_mbt_engine_new()
    guard engineId > 0 else { return nil }
    sessionId = ime_mbt_session_new(engineId)
    guard sessionId > 0 else {
      ime_mbt_engine_free(engineId)
      return nil
    }
  }

  deinit {
    if sessionId > 0 { ime_mbt_session_free(sessionId) }
    if engineId > 0 { ime_mbt_engine_free(engineId) }
  }

  func activate() {
    ime_mbt_session_activate(sessionId)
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

  /// Deliver an async worker result for the given ticket/generation.
  func deliverAsync(ticketId: UInt64, generation: UInt64, payload: String) {
    _ = payload.withCString { ptr in
      ime_mbt_host_deliver_async(sessionId, ticketId, generation, ptr)
    }
  }

  /// Forward a macOS virtual key code. Returns (consumed, patch).
  func processKey(keycode: UInt16, modifiers: UInt32) -> (Bool, ImePatch) {
    let consumed = ime_mbt_session_process_key(
      sessionId, IME_MBT_KEY_MACOS, UInt32(keycode), 0, 0, modifiers, IME_MBT_PHASE_PRESS) != 0
    return (consumed, takePatch())
  }

  /// Fetch and decode the latest TurnPatch JSON.
  func takePatch() -> ImePatch {
    var patch = ImePatch()
    var length: Int32 = 0
    guard let cstr = ime_mbt_host_patch_to_cstr(sessionId, &length) else { return patch }
    let text = String(cString: cstr)
    ime_mbt_host_free_cstr(cstr)
    guard let data = text.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return patch
    }
    patch.consumed = (obj["consumed"] as? Bool) ?? false
    if let commit = obj["commit_text"] as? String { patch.commitText = commit }
    if let preedit = obj["preedit"] as? [String: Any] {
      patch.preeditText = preedit["plain_text"] as? String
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
