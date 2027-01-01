///|
/// Escapes a string as a JSON string literal (including surrounding quotes).
pub fn json_quote(s : String) -> String {
  let sb = StringBuilder::new()
  sb.write_char('"')
  for c in s {
    match c {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => {
        let cp = c.to_int()
        if cp < 0x20 {
          sb.write_string("\\u00")
          let hi = (cp >> 4) & 0xF
          let lo = cp & 0xF
          sb.write_char(hex_digit(hi))
          sb.write_char(hex_digit(lo))
        } else {
          sb.write_char(c)
        }
      }
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn hex_digit(n : Int) -> Char {
  if n < 10 {
    (48 + n).unsafe_to_char()
  } else {
    (87 + n).unsafe_to_char()
  }
}

///|
fn segment_style_str(style : @ime.SegmentStyle) -> String {
  match style {
    @ime.SegmentStyle::Raw => "raw"
    @ime.SegmentStyle::Underline => "underline"
    @ime.SegmentStyle::Selected => "selected"
    @ime.SegmentStyle::Converted => "converted"
  }
}

///|
/// Serializes a `Preedit` into a compact JSON object string.
pub fn preedit_to_json(preedit : @ime.Preedit) -> String {
  let sb = StringBuilder::new()
  sb.write_string("{\"text\":")
  sb.write_string(json_quote(preedit.text))
  sb.write_string(",\"cursor_utf16\":")
  sb.write_string(preedit.cursor_utf16.to_string())
  sb.write_string(",\"segments\":[")
  for i = 0; i < preedit.segments.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let seg = preedit.segments[i]
    sb.write_string("{\"start_utf16\":")
    sb.write_string(seg.start_utf16.to_string())
    sb.write_string(",\"end_utf16\":")
    sb.write_string(seg.end_utf16.to_string())
    sb.write_string(",\"style\":")
    sb.write_string(json_quote(segment_style_str(seg.style)))
    sb.write_char('}')
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// Serializes a `CandidateList` into a compact JSON object string.
pub fn candidate_list_to_json(list : @ime.CandidateList) -> String {
  let sb = StringBuilder::new()
  sb.write_string("{\"selected_index\":")
  sb.write_string(list.selected_index.to_string())
  sb.write_string(",\"page_size\":")
  sb.write_string(list.page_size.to_string())
  sb.write_string(",\"cursor_visible\":")
  sb.write_string(if list.cursor_visible { "true" } else { "false" })
  sb.write_string(",\"items\":[")
  for i = 0; i < list.items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let item = list.items[i]
    sb.write_string("{\"id\":")
    sb.write_string(json_quote(item.id))
    sb.write_string(",\"text\":")
    sb.write_string(json_quote(item.text))
    sb.write_string(",\"label\":")
    sb.write_string(json_quote(item.label))
    match item.annotation {
      Some(a) => {
        sb.write_string(",\"annotation\":")
        sb.write_string(json_quote(a))
      }
      None => ()
    }
    match item.comment {
      Some(c) => {
        sb.write_string(",\"comment\":")
        sb.write_string(json_quote(c))
      }
      None => ()
    }
    sb.write_char('}')
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// Serializes an `AsyncTicket` into a compact JSON object string.
pub fn async_ticket_to_json(ticket : @ime.AsyncTicket) -> String {
  let sb = StringBuilder::new()
  sb.write_string("{\"ticket_id\":")
  sb.write_string(ticket.ticket_id.to_string())
  sb.write_string(",\"session_id\":")
  sb.write_string(ticket.session_id.to_string())
  sb.write_string(",\"generation\":")
  sb.write_string(ticket.generation.to_string())
  sb.write_string(",\"payload\":")
  sb.write_string(json_quote(ticket.payload))
  sb.write_char('}')
  sb.to_string()
}

///|
/// Serializes a `TurnPatch` into a stable JSON object string for FFI and IPC hosts.
pub fn turn_patch_to_json(patch : @ime.TurnPatch) -> String {
  let sb = StringBuilder::new()
  sb.write_string("{\"consumed\":")
  sb.write_string(if patch.consumed { "true" } else { "false" })
  sb.write_string(",\"clear_preedit\":")
  sb.write_string(if patch.clear_preedit { "true" } else { "false" })
  sb.write_string(",\"clear_candidates\":")
  sb.write_string(if patch.clear_candidates { "true" } else { "false" })
  match patch.commit_text {
    Some(text) => {
      sb.write_string(",\"commit_text\":")
      sb.write_string(json_quote(text))
    }
    None => sb.write_string(",\"commit_text\":null")
  }
  match patch.preedit {
    Some(p) => {
      sb.write_string(",\"preedit\":")
      sb.write_string(preedit_to_json(p))
    }
    None => sb.write_string(",\"preedit\":null")
  }
  match patch.candidates {
    Some(c) => {
      sb.write_string(",\"candidates\":")
      sb.write_string(candidate_list_to_json(c))
    }
    None => sb.write_string(",\"candidates\":null")
  }
  match patch.delete_surrounding {
    Some(d) => {
      sb.write_string(",\"delete_surrounding\":{\"before_utf16\":")
      sb.write_string(d.before_utf16.to_string())
      sb.write_string(",\"after_utf16\":")
      sb.write_string(d.after_utf16.to_string())
      sb.write_char('}')
    }
    None => sb.write_string(",\"delete_surrounding\":null")
  }
  match patch.pending_ticket {
    Some(t) => {
      sb.write_string(",\"pending_ticket\":")
      sb.write_string(async_ticket_to_json(t))
    }
    None => sb.write_string(",\"pending_ticket\":null")
  }
  sb.write_char('}')
  sb.to_string()
}
