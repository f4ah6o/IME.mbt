///|
/// Wayland `zwp_input_method_v2` protocol outbound requests emitted from a `TurnPatch`.
#derive(Debug, Eq)
pub(all) enum WaylandImRequest {
  CommitString(String)
  SetPreeditString(String, Int, Int)
  DeleteSurroundingText(Int, Int)
  Commit(UInt)
}

///|
/// Wayland `zwp_input_method_v2` host bridge (stateful serial & pending-state tracker).
pub struct WaylandImBridge {
  mut active : Bool
  mut serial : UInt
  mut pending_surrounding : @ime.SurroundingText
  outbox : Array[WaylandImRequest]
}

///|
pub fn WaylandImBridge::new() -> WaylandImBridge {
  {
    active: false,
    serial: 0U,
    pending_surrounding: @ime.SurroundingText::empty(),
    outbox: [],
  }
}

///|
pub fn WaylandImBridge::on_activate(self : WaylandImBridge) -> Unit {
  self.active = true
}

///|
pub fn WaylandImBridge::on_deactivate(self : WaylandImBridge) -> Unit {
  self.active = false
}

///|
pub fn WaylandImBridge::on_surrounding_text(
  self : WaylandImBridge,
  text : String,
  cursor_utf8 : Int,
  anchor_utf8 : Int,
) -> Unit {
  let cursor_utf16 = @encoding.utf8_to_utf16_offset(text, cursor_utf8)
  let anchor_utf16 = @encoding.utf8_to_utf16_offset(text, anchor_utf8)
  self.pending_surrounding = { text, cursor_utf16, anchor_utf16 }
}

///|
pub fn WaylandImBridge::on_done(self : WaylandImBridge) -> UInt {
  self.serial = self.serial + 1U
  self.serial
}

///|
/// Encodes a `TurnPatch` into ordered `zwp_input_method_v2` requests ending with `commit(serial)`.
pub fn WaylandImBridge::apply_patch(
  self : WaylandImBridge,
  patch : @ime.TurnPatch,
) -> Array[WaylandImRequest] {
  let reqs : Array[WaylandImRequest] = []
  if !self.active {
    return reqs
  }
  match patch.delete_surrounding {
    Some(d) => {
      let text = self.pending_surrounding.text
      let cur = self.pending_surrounding.cursor_utf16
      let safe_before = if d.before_utf16 < 0 { 0 } else { d.before_utf16 }
      let safe_after = if d.after_utf16 < 0 { 0 } else { d.after_utf16 }
      let before_u16 = @encoding.clamp_utf16_to_scalar_boundary(
        text,
        cur - safe_before,
      )
      let after_u16 = @encoding.clamp_utf16_to_scalar_boundary(
        text,
        cur + safe_after,
      )
      let cur_u8 = @encoding.utf16_to_utf8_offset(text, cur)
      let before_u8 = cur_u8 - @encoding.utf16_to_utf8_offset(text, before_u16)
      let after_u8 = @encoding.utf16_to_utf8_offset(text, after_u16) - cur_u8
      reqs.push(WaylandImRequest::DeleteSurroundingText(before_u8, after_u8))
    }
    None => ()
  }
  match patch.commit_text {
    Some(t) => reqs.push(WaylandImRequest::CommitString(t))
    None => ()
  }
  if patch.clear_preedit && patch.preedit is None {
    reqs.push(WaylandImRequest::SetPreeditString("", 0, 0))
  }
  match patch.preedit {
    Some(p) => {
      let cursor_u8 = @encoding.utf16_to_utf8_offset(p.text, p.cursor_utf16)
      reqs.push(WaylandImRequest::SetPreeditString(p.text, cursor_u8, cursor_u8))
    }
    None => ()
  }
  if reqs.length() > 0 {
    reqs.push(WaylandImRequest::Commit(self.serial))
    for r in reqs {
      self.outbox.push(r)
    }
  }
  reqs
}
