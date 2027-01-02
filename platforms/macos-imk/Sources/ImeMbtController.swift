import Cocoa
import InputMethodKit

@objc(ImeMbtController)
public class ImeMbtController: IMKInputController {
  private let session = ImeMbtSession()
  private var candidateWindow: IMKCandidates?
  private var currentCandidates: [String] = []
  private var currentPreedit: String = ""

  public override func activateServer(_ sender: Any!) {
    super.activateServer(sender)
    session?.activate()
    let patch = session?.takePatch() ?? ImePatch()
    if let client = sender as? IMKTextInput {
      updateCursorRect(client: client)
      apply(patch, client: client)
    }
  }

  public override func deactivateServer(_ sender: Any!) {
    session?.deactivate()
    if let client = sender as? IMKTextInput {
      client.setMarkedText(
        "",
        selectionRange: NSRange(location: 0, length: 0),
        replacementRange: NSRange(location: NSNotFound, length: 0))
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
      client.setMarkedText(
        "",
        selectionRange: NSRange(location: 0, length: 0),
        replacementRange: NSRange(location: NSNotFound, length: 0))
    }
  }

  public override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
    guard let event = event, let session = session else { return false }
    guard event.type == .keyDown else { return false }
    // Leave command/control shortcuts to the focused application.
    if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control) {
      return false
    }
    let mods = imeMbtModifiers(event.modifierFlags)
    let (consumed, patch) = session.processKey(keycode: event.keyCode, modifiers: mods)
    if let client = sender as? IMKTextInput {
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
      client.setMarkedText(
        "",
        selectionRange: NSRange(location: 0, length: 0),
        replacementRange: NSRange(location: NSNotFound, length: 0))
      candidateWindow?.hide()
    }
  }

  private func updateCursorRect(client: IMKTextInput) {
    let range = client.selectedRange()
    let rect = client.firstRect(forCharacterRange: range, actualRange: nil)
    session?.setCursorRect(
      x: Int(rect.origin.x), y: Int(rect.origin.y),
      width: Int(rect.width), height: Int(rect.height))
  }

  private func apply(_ patch: ImePatch, client: IMKTextInput) {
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
      }
    }
    if let commit = patch.commitText, !commit.isEmpty {
      client.insertText(commit, replacementRange: NSRange(location: NSNotFound, length: 0))
    }
    if let preedit = patch.preeditText, !preedit.isEmpty {
      currentPreedit = preedit
      let attributed = NSMutableAttributedString(string: preedit)
      attributed.addAttribute(
        .underlineStyle,
        value: NSUnderlineStyle.single.rawValue,
        range: NSRange(location: 0, length: attributed.length))
      let cursor = utf8ToUtf16Offset(preedit, patch.preeditCursorUtf8)
      client.setMarkedText(
        attributed,
        selectionRange: NSRange(location: cursor, length: 0),
        replacementRange: NSRange(location: NSNotFound, length: 0))
    } else if !currentPreedit.isEmpty {
      currentPreedit = ""
      client.setMarkedText(
        "",
        selectionRange: NSRange(location: 0, length: 0),
        replacementRange: NSRange(location: NSNotFound, length: 0))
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
    for request in patch.asyncRequests {
      DispatchQueue.global(qos: .utility).async { [weak self] in
        let result = ImeMbtController.generateAsyncPayload(tag: request.tag, payload: request.payload)
        DispatchQueue.main.async {
          guard let self = self, let session = self.session else { return }
          session.deliverAsync(ticketId: request.ticketId, generation: request.generation, payload: result)
          let next = session.takePatch()
          if let client = self.client() {
            self.apply(next, client: client)
          }
        }
      }
    }
  }

  /// Host extension point: replace with a real LLM / dictionary worker call.
  /// An empty payload keeps the engine's synchronous candidates.
  private static func generateAsyncPayload(tag: String, payload: String) -> String {
    _ = tag
    _ = payload
    return ""
  }
}
