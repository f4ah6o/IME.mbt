///|
/// IBus D-Bus engine action emitted from a `TurnPatch`.
#derive(Debug, Eq)
pub(all) enum IBusAction {
  CommitText(String)
  UpdatePreeditText(String, Int, Bool)
  HidePreeditText
  UpdateLookupTable(Array[String], Int)
  HideLookupTable
  DeleteSurroundingText(Int, Int)
}

///|
/// Translates a core `TurnPatch` into ordered IBus engine D-Bus actions.
pub fn turn_patch_to_ibus_actions(patch : @ime.TurnPatch) -> Array[IBusAction] {
  let actions : Array[IBusAction] = []
  match patch.delete_surrounding {
    Some(d) => actions.push(IBusAction::DeleteSurroundingText(-d.before_utf16, d.before_utf16 + d.after_utf16))
    None => ()
  }
  match patch.commit_text {
    Some(t) => actions.push(IBusAction::CommitText(t))
    None => ()
  }
  if patch.clear_preedit && patch.preedit is None {
    actions.push(IBusAction::HidePreeditText)
  }
  match patch.preedit {
    Some(p) =>
      if p.text.length() == 0 {
        actions.push(IBusAction::HidePreeditText)
      } else {
        actions.push(IBusAction::UpdatePreeditText(p.text, p.cursor_utf16, true))
      }
    None => ()
  }
  if patch.clear_candidates && patch.candidates is None {
    actions.push(IBusAction::HideLookupTable)
  }
  match patch.candidates {
    Some(c) =>
      if c.items.length() == 0 {
        actions.push(IBusAction::HideLookupTable)
      } else {
        let texts : Array[String] = []
        for item in c.items {
          texts.push(item.text)
        }
        actions.push(IBusAction::UpdateLookupTable(texts, c.selected_index))
      }
    None => ()
  }
  actions
}

///|
fn xml_escape(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    match c {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&apos;")
      _ => sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Generates an IBus XML component descriptor for installation into `/usr/share/ibus/component/`.
pub fn generate_ibus_component_xml(
  name : String,
  exec_path : String,
  display_name : String,
  version : String,
) -> String {
  let safe_name = xml_escape(name)
  let safe_exec = xml_escape(exec_path)
  let safe_display = xml_escape(display_name)
  let safe_version = xml_escape(version)
  let sb = StringBuilder()
  sb.write_string("<?xml version=\"1.0\" encoding=\"utf-8\"?>\n")
  sb.write_string("<component>\n")
  sb.write_string("  <name>org.freedesktop.IBus." + safe_name + "</name>\n")
  sb.write_string("  <description>" + safe_display + " (ime.mbt)</description>\n")
  sb.write_string("  <exec>" + safe_exec + "</exec>\n")
  sb.write_string("  <version>" + safe_version + "</version>\n")
  sb.write_string("  <engines>\n")
  sb.write_string("    <engine>\n")
  sb.write_string("      <name>" + safe_name + "</name>\n")
  sb.write_string("      <language>ja</language>\n")
  sb.write_string("      <longname>" + safe_display + "</longname>\n")
  sb.write_string("    </engine>\n")
  sb.write_string("  </engines>\n")
  sb.write_string("</component>\n")
  sb.to_string()
}
