///|
#derive(Debug, Eq)
pub(all) enum SegmentStyle {
  Raw
  Underline
  Selected
  Converted
}

///|
#derive(Debug, Eq)
pub(all) struct PreeditSegment {
  start_utf16 : Int
  end_utf16 : Int
  style : SegmentStyle
}

///|
#derive(Debug, Eq)
pub(all) struct Preedit {
  text : String
  cursor_utf16 : Int
  segments : Array[PreeditSegment]
}

///|
pub fn Preedit::empty() -> Preedit {
  { text: "", cursor_utf16: 0, segments: [] }
}

///|
pub fn Preedit::plain(text : String) -> Preedit {
  let len = @encoding.utf16_len(text)
  let segs = if len > 0 {
    [{ start_utf16: 0, end_utf16: len, style: SegmentStyle::Underline }]
  } else {
    []
  }
  { text, cursor_utf16: len, segments: segs }
}

///|
pub fn Preedit::with_cursor(
  text : String,
  cursor_utf16 : Int,
  segments? : Array[PreeditSegment] = [],
) -> Preedit {
  let safe_cursor = @encoding.clamp_utf16_to_scalar_boundary(text, cursor_utf16)
  { text, cursor_utf16: safe_cursor, segments }
}

///|
#derive(Debug, Eq)
pub(all) struct Candidate {
  id : String
  text : String
  label : String
  annotation : String?
  comment : String?
}

///|
pub fn Candidate::new(
  text : String,
  label? : String = "",
  annotation? : String? = None,
  comment? : String? = None,
  id? : String = "",
) -> Candidate {
  let resolved_id = if id.length() > 0 { id } else { text }
  { id: resolved_id, text, label, annotation, comment }
}

///|
#derive(Debug, Eq)
pub(all) struct CandidateList {
  items : Array[Candidate]
  selected_index : Int
  page_size : Int
  cursor_visible : Bool
}

///|
pub fn CandidateList::empty() -> CandidateList {
  { items: [], selected_index: 0, page_size: 9, cursor_visible: false }
}

///|
pub fn CandidateList::new(
  items : Array[Candidate],
  selected_index? : Int = 0,
  page_size? : Int = 9,
) -> CandidateList {
  let clamped_idx = if items.length() == 0 {
    0
  } else if selected_index < 0 {
    0
  } else if selected_index >= items.length() {
    items.length() - 1
  } else {
    selected_index
  }
  {
    items,
    selected_index: clamped_idx,
    page_size: if page_size > 0 { page_size } else { 9 },
    cursor_visible: items.length() > 0,
  }
}

///|
pub fn CandidateList::selected(self : CandidateList) -> Candidate? {
  if self.items.length() == 0 ||
    self.selected_index < 0 ||
    self.selected_index >= self.items.length() {
    None
  } else {
    Some(self.items[self.selected_index])
  }
}
