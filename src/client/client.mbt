///|
pub(open) trait TextInputClient {
  commit_text(Self, String) -> Unit
  set_preedit(Self, @ime.Preedit) -> Unit
  clear_preedit(Self) -> Unit
  delete_surrounding(Self, Int, Int) -> Unit
  set_candidates(Self, @ime.CandidateList) -> Unit
  clear_candidates(Self) -> Unit
  surrounding_text(Self) -> @ime.SurroundingText
  caret_rect(Self) -> @ime.CaretRect
}

///|
/// Applies a `TurnPatch` to any `TextInputClient`.
pub fn[C : TextInputClient] apply_turn_patch(client : C, patch : @ime.TurnPatch) -> Unit {
  match patch.delete_surrounding {
    Some(d) => client.delete_surrounding(d.before_utf16, d.after_utf16)
    None => ()
  }
  if patch.clear_preedit {
    client.clear_preedit()
  }
  match patch.commit_text {
    Some(text) => client.commit_text(text)
    None => ()
  }
  match patch.preedit {
    Some(p) => client.set_preedit(p)
    None => ()
  }
  if patch.clear_candidates {
    client.clear_candidates()
  }
  match patch.candidates {
    Some(c) => client.set_candidates(c)
    None => ()
  }
}

///|
/// Pure MoonBit in-memory text field for headless testing and verification.
pub struct VirtualTextField {
  mut committed : String
  mut cursor_utf16 : Int
  mut preedit : @ime.Preedit
  mut candidates : @ime.CandidateList
  mut caret : @ime.CaretRect
}

///|
pub fn VirtualTextField::new() -> VirtualTextField {
  {
    committed: "",
    cursor_utf16: 0,
    preedit: @ime.Preedit::empty(),
    candidates: @ime.CandidateList::empty(),
    caret: @ime.CaretRect::zero(),
  }
}

///|
pub fn VirtualTextField::text(self : VirtualTextField) -> String {
  self.committed
}

///|
pub fn VirtualTextField::preedit_text(self : VirtualTextField) -> String {
  self.preedit.text
}

///|
pub fn VirtualTextField::candidates(self : VirtualTextField) -> @ime.CandidateList {
  self.candidates
}

///|
pub fn VirtualTextField::set_caret(self : VirtualTextField, caret : @ime.CaretRect) -> Unit {
  self.caret = caret
}

///|
pub fn VirtualTextField::surrounding(self : VirtualTextField) -> @ime.SurroundingText {
  { text: self.committed, cursor_utf16: self.cursor_utf16, anchor_utf16: self.cursor_utf16 }
}

///|
pub fn VirtualTextField::caret(self : VirtualTextField) -> @ime.CaretRect {
  self.caret
}

///|
pub impl TextInputClient for VirtualTextField with commit_text(self, text) {
  let len = @encoding.utf16_len(self.committed)
  let pos = @encoding.clamp_utf16_to_scalar_boundary(self.committed, self.cursor_utf16)
  let before = @encoding.slice_utf16_safe(self.committed, 0, pos)
  let after = @encoding.slice_utf16_safe(self.committed, pos, len)
  let sb = StringBuilder()
  sb.write_string(before)
  sb.write_string(text)
  sb.write_string(after)
  self.committed = sb.to_string()
  self.cursor_utf16 = pos + @encoding.utf16_len(text)
}

///|
pub impl TextInputClient for VirtualTextField with set_preedit(self, preedit) {
  self.preedit = preedit
}

///|
pub impl TextInputClient for VirtualTextField with clear_preedit(self) {
  self.preedit = @ime.Preedit::empty()
}

///|
pub impl TextInputClient for VirtualTextField with delete_surrounding(
  self,
  before_utf16,
  after_utf16,
) {
  let len = @encoding.utf16_len(self.committed)
  let pos = @encoding.clamp_utf16_to_scalar_boundary(self.committed, self.cursor_utf16)
  let del_start = @encoding.clamp_utf16_to_scalar_boundary(
    self.committed,
    pos - (if before_utf16 > 0 { before_utf16 } else { 0 }),
  )
  let del_end = @encoding.clamp_utf16_to_scalar_boundary(
    self.committed,
    pos + (if after_utf16 > 0 { after_utf16 } else { 0 }),
  )
  let left = @encoding.slice_utf16_safe(self.committed, 0, del_start)
  let right = @encoding.slice_utf16_safe(self.committed, del_end, len)
  let sb = StringBuilder()
  sb.write_string(left)
  sb.write_string(right)
  self.committed = sb.to_string()
  self.cursor_utf16 = del_start
}

///|
pub impl TextInputClient for VirtualTextField with set_candidates(self, candidates) {
  self.candidates = candidates
}

///|
pub impl TextInputClient for VirtualTextField with clear_candidates(self) {
  self.candidates = @ime.CandidateList::empty()
}

///|
pub impl TextInputClient for VirtualTextField with surrounding_text(self) {
  { text: self.committed, cursor_utf16: self.cursor_utf16, anchor_utf16: self.cursor_utf16 }
}

///|
pub impl TextInputClient for VirtualTextField with caret_rect(self) {
  self.caret
}
