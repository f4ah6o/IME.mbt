import Cocoa
import InputMethodKit

@objc(ImeMbtController)
public class ImeMbtController: IMKInputController {
  private let session = ImeMbtSession()
  private var candidateWindow: IMKCandidates?
  private var currentCandidates: [String] = []
  private var currentPreedit: String = ""
  /// Async queries dispatched to the host but not yet delivered on the main thread.
  private var outstandingAsync = 0

  public override func activateServer(_ sender: Any!) {
    super.activateServer(sender)
    let client = sender as? IMKTextInput
    if let client = client {
      updateCursorRect(client: client)
      // Snapshot the focused text before on_activate so the engine sees the
      // surrounding context immediately. Surrounding-text updates advance the
      // session generation, so this happens before any activation async request
      // is issued.
      syncSurroundingText(client)
    }
    session?.activate()
    let patch = session?.takePatch() ?? ImePatch()
    if let client = client {
      updateCursorRect(client: client)
      apply(patch, client: client, allowSurroundingSync: false)
    }
  }

  public override func deactivateServer(_ sender: Any!) {
    session?.deactivate()
    if let client = sender as? IMKTextInput {
      clearMarkedText(client)
    }
    candidateWindow?.hide()
    currentPreedit = ""
    currentCandidates = []
    super.deactivateServer(sender)
  }

  public override func commitComposition(_ sender: Any!) {
    session?.reset()
    currentPreedit = ""
    currentCandidates = []
    candidateWindow?.hide()
    if let client = sender as? IMKTextInput {
      clearMarkedText(client)
      updateCursorRect(client: client)
      syncSurroundingText(client)
    }
  }

  public override func inputControllerWillClose() {
    candidateWindow?.hide()
    // Stops the warm async worker only if this was the last live controller.
    session?.close()
    super.inputControllerWillClose()
  }

  public override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
    guard let event = event, let session = session else { return false }
    guard event.type == .keyDown else { return false }
    // Leave Command shortcuts to the focused application. Control chords are
    // offered to the engine first (Ctrl+j / Ctrl+k etc.); if the engine returns
    // consumed == 0 the application still receives the key.
    if event.modifierFlags.contains(.command) {
      return false
    }
    let client = sender as? IMKTextInput
    if let client = client {
      updateCursorRect(client: client)
      // Refresh left context before the key is evaluated. Surrounding-text
      // updates advance the generation, so syncing before processKey (instead
      // of after it) keeps async tickets created by this key valid until the
      // next user input.
      syncSurroundingText(client)
    }
    let mods = imeMbtModifiers(event.modifierFlags)
    let phase: Int32 = event.isARepeat ? IME_MBT_PHASE_REPEAT : IME_MBT_PHASE_PRESS
    let (consumed, patch) = session.processKey(
      keycode: event.keyCode, modifiers: mods, phase: phase)
    if let client = client {
      updateCursorRect(client: client)
      apply(patch, client: client)
    }
    return consumed
  }

  public override func candidates(_ sender: Any!) -> [Any]! {
    _ = sender
    return currentCandidates.map { NSAttributedString(string: $0) }
  }

  public override func candidateSelected(_ candidateString: NSAttributedString!) {
    guard let candidateString = candidateString, let client = client() else { return }
    let text = candidateString.string
    if let session = session, let index = currentCandidates.firstIndex(of: text) {
      // Route mouse clicks through the engine so on_candidate_select runs.
      session.selectCandidate(index)
      let patch = session.takePatch()
      apply(patch, client: client)
    } else {
      currentPreedit = ""
      currentCandidates = []
      session?.reset()
      client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
      clearMarkedText(client)
      candidateWindow?.hide()
      updateCursorRect(client: client)
      syncSurroundingText(client)
    }
  }

  private func updateCursorRect(client: IMKTextInput) {
    let range = client.selectedRange()
    let rect = client.firstRect(forCharacterRange: range, actualRange: nil)
    session?.setCursorRect(
      x: Int(rect.origin.x), y: Int(rect.origin.y),
      width: Int(rect.width), height: Int(rect.height))
  }

  private func clearMarkedText(_ client: IMKTextInput) {
    client.setMarkedText(
      "",
      selectionRange: NSRange(location: 0, length: 0),
      replacementRange: NSRange(location: NSNotFound, length: 0))
  }

  /// Read up to 64 UTF-16 code units immediately before the cursor and hand
  /// them to the session so engines (Zenzai) can use the left context.
  private func syncSurroundingText(_ client: IMKTextInput) {
    guard let session = session else { return }
    let rawLength = client.length()
    let docLength = (rawLength == NSNotFound || rawLength < 0) ? 0 : rawLength
    let selected = client.selectedRange()
    var text = ""
    var cursorUtf16 = 0
    if selected.location != NSNotFound {
      let cursor = max(0, min(selected.location, docLength))
      let windowSize = 64
      let start = max(0, cursor - windowSize)
      let requestedLength = cursor - start
      if requestedLength > 0 {
        let requestedRange = NSRange(location: start, length: requestedLength)
        if let attributed = client.attributedSubstring(from: requestedRange) {
          // Bounds-safe: clamp the returned string to the requested window.
          let clampedUnits = max(0, min(attributed.length, requestedLength))
          let returned = attributed.string
          text = utf16Prefix(returned, clampedUnits)
          cursorUtf16 = text.utf16.count
        }
      }
    }
    session.setSurrounding(text: text, cursorUtf16: cursorUtf16, anchorUtf16: cursorUtf16)
  }

  /// Build marked text with per-clause IMK attributes. Styles active,
  /// selection, and highlight use a thick underline; every other non-none
  /// style uses a single underline; "none" leaves the segment without an
  /// underline. Segment indices are attached via markedClauseSegment.
  private func buildMarkedText(
    preedit: String,
    segments: [(text: String, style: String)]
  ) -> NSAttributedString {
    let attributed = NSMutableAttributedString(string: preedit)
    let total = attributed.length
    if segments.isEmpty {
      if total > 0 {
        attributed.addAttribute(
          .underlineStyle,
          value: NSUnderlineStyle.single.rawValue,
          range: NSRange(location: 0, length: total))
      }
      return attributed
    }
    var location = 0
    for (index, segment) in segments.enumerated() {
      let segmentUnits = segment.text.utf16.count
      let start = min(max(0, location), total)
      let end = min(max(start, location + segmentUnits), total)
      if end > start {
        let range = NSRange(location: start, length: end - start)
        if #available(macOS 10.7, *) {
          attributed.addAttribute(
            .markedClauseSegment,
            value: NSNumber(value: index),
            range: range)
        }
        switch segment.style.lowercased() {
        case "none":
          break
        case "active", "selection", "highlight":
          attributed.addAttribute(
            .underlineStyle,
            value: NSUnderlineStyle.thick.rawValue,
            range: range)
        default:
          attributed.addAttribute(
            .underlineStyle,
            value: NSUnderlineStyle.single.rawValue,
            range: range)
        }
      }
      location += segmentUnits
    }
    if location < total {
      attributed.addAttribute(
        .underlineStyle,
        value: NSUnderlineStyle.single.rawValue,
        range: NSRange(location: max(0, location), length: total - max(0, location)))
    }
    return attributed
  }

  private func resolvedPreeditText(_ patch: ImePatch) -> String {
    let plain = patch.preeditText ?? ""
    if !plain.isEmpty { return plain }
    if !patch.preeditSegments.isEmpty {
      return patch.preeditSegments.map { $0.text }.joined()
    }
    return ""
  }

  /// True when applying this patch would change visible UI or dispatch work.
  private func patchHasVisualEffect(_ patch: ImePatch) -> Bool {
    if !patch.asyncRequests.isEmpty { return true }
    if let commit = patch.commitText, !commit.isEmpty { return true }
    if patch.deleteBeforeUtf16 > 0 || patch.deleteAfterUtf16 > 0 { return true }
    if resolvedPreeditText(patch) != currentPreedit { return true }
    if patch.candidatesVisible {
      return patch.candidates != currentCandidates
    }
    return !currentCandidates.isEmpty
  }

  private func apply(
    _ patch: ImePatch,
    client: IMKTextInput,
    allowSurroundingSync: Bool = true
  ) {
    var changed = false
    if patch.deleteBeforeUtf16 > 0 || patch.deleteAfterUtf16 > 0 {
      // IMKTextInput reports NSRange offsets in UTF-16 code units, matching
      // delete_*_utf16. Delete surrounding text before inserting the commit.
      let selected = client.selectedRange()
      let docLength = client.length()
      let start = max(0, selected.location - patch.deleteBeforeUtf16)
      let end = min(docLength, selected.location + selected.length + patch.deleteAfterUtf16)
      if end > start {
        client.insertText(
          "", replacementRange: NSRange(location: start, length: end - start))
        changed = true
      }
    }
    if let commit = patch.commitText, !commit.isEmpty {
      client.insertText(commit, replacementRange: NSRange(location: NSNotFound, length: 0))
      changed = true
    }
    let preedit = resolvedPreeditText(patch)
    if !preedit.isEmpty {
      if preedit != currentPreedit { changed = true }
      currentPreedit = preedit
      let attributed = buildMarkedText(preedit: preedit, segments: patch.preeditSegments)
      let cursor = min(utf8ToUtf16Offset(preedit, patch.preeditCursorUtf8), attributed.length)
      client.setMarkedText(
        attributed,
        selectionRange: NSRange(location: cursor, length: 0),
        replacementRange: NSRange(location: NSNotFound, length: 0))
    } else if !currentPreedit.isEmpty {
      currentPreedit = ""
      clearMarkedText(client)
      changed = true
    }
    if patch.candidatesVisible && !patch.candidates.isEmpty {
      currentCandidates = patch.candidates
      if candidateWindow == nil {
        candidateWindow = IMKCandidates(server: server(), panelType: 1)
      }
      candidateWindow?.update()
      candidateWindow?.show(2)
    } else {
      currentCandidates = []
      candidateWindow?.hide()
    }
    // Persist storage_writes (history, etc.) carried by this exact TurnPatch.
    session?.persistStorage(rawJson: patch.rawJson)
    // Dispatch async queries on a background queue so the main thread never
    // blocks on the LLM/dictionary worker.
    for request in patch.asyncRequests {
      outstandingAsync += 1
      DispatchQueue.global(qos: .userInitiated).async { [weak self] in
        let result = ImeMbtSession.runAsyncQuery(tag: request.tag, payload: request.payload)
        DispatchQueue.main.async { [weak self] in
          guard let self = self else { return }
          self.outstandingAsync = max(0, self.outstandingAsync - 1)
          guard let session = self.session else { return }
          session.deliverAsync(
            ticketId: request.ticketId,
            generation: request.generation,
            payload: result ?? "")
          let next = session.takePatch()
          if let client = self.client() {
            self.apply(next, client: client)
          } else {
            session.persistStorage(rawJson: next.rawJson)
          }
        }
      }
    }
    // After commit/preedit changes, refresh the surrounding snapshot when it
    // cannot invalidate in-flight async results. Surrounding updates advance the
    // generation, so skip while any async query is outstanding or was just
    // dispatched by this patch.
    if allowSurroundingSync, outstandingAsync == 0, patch.asyncRequests.isEmpty, changed {
      syncSurroundingText(client)
      let after = session?.takePatch() ?? ImePatch()
      if after.rawJson != patch.rawJson {
        session?.persistStorage(rawJson: after.rawJson)
        if patchHasVisualEffect(after) {
          apply(after, client: client, allowSurroundingSync: false)
        }
      }
    }
  }
}
