///|
/// Wayland `zwp_text_input_v3` client-side double-buffered state adapter.
pub struct WaylandTextInputV3Client {
  mut enabled : Bool
  mut serial : UInt
  mut pending_preedit : @ime.Preedit?
  mut pending_commit : String?
  mut pending_delete : @ime.DeleteSurrounding?
  field : @client.VirtualTextField
}

///|
pub fn WaylandTextInputV3Client::new() -> WaylandTextInputV3Client {
  {
    enabled: false,
    serial: 0U,
    pending_preedit: None,
    pending_commit: None,
    pending_delete: None,
    field: @client.VirtualTextField::new(),
  }
}

///|
pub fn WaylandTextInputV3Client::enable(self : WaylandTextInputV3Client) -> Unit {
  self.enabled = true
}

///|
pub fn WaylandTextInputV3Client::disable(self : WaylandTextInputV3Client) -> Unit {
  self.enabled = false
  self.pending_preedit = None
  self.pending_commit = None
  self.pending_delete = None
}

///|
pub fn WaylandTextInputV3Client::on_preedit_string(
  self : WaylandTextInputV3Client,
  text : String,
  cursor_begin_utf8 : Int,
) -> Unit {
  let cursor_u16 = @encoding.utf8_to_utf16_offset(text, cursor_begin_utf8)
  self.pending_preedit = Some(@ime.Preedit::with_cursor(text, cursor_u16))
}

///|
pub fn WaylandTextInputV3Client::on_commit_string(
  self : WaylandTextInputV3Client,
  text : String,
) -> Unit {
  self.pending_commit = Some(text)
}

///|
/// Applies staged double-buffered events atomically on `zwp_text_input_v3.done(serial)`.
pub fn WaylandTextInputV3Client::on_done(
  self : WaylandTextInputV3Client,
  serial : UInt,
) -> Bool {
  if !self.enabled {
    return false
  }
  self.serial = serial
  let patch : @ime.TurnPatch = {
    consumed: true,
    commit_text: self.pending_commit,
    preedit: self.pending_preedit,
    clear_preedit: self.pending_preedit is None,
    candidates: None,
    clear_candidates: false,
    delete_surrounding: self.pending_delete,
    pending_ticket: None,
  }
  @client.apply_turn_patch(self.field, patch)
  self.pending_preedit = None
  self.pending_commit = None
  self.pending_delete = None
  true
}

///|
pub fn WaylandTextInputV3Client::text(self : WaylandTextInputV3Client) -> String {
  self.field.text()
}

///|
pub fn WaylandTextInputV3Client::preedit_text(self : WaylandTextInputV3Client) -> String {
  self.field.preedit_text()
}
