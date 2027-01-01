///|
/// Abstraction for anything that can present a `CandidatePopupView`.
/// `AsciiPopupRenderer` and `MockPopupRenderer` implement it for tests, and a
/// future GPUI host window can implement it to push the laid-out scene to the
/// renderer.
pub(open) trait PopupRenderer {
  /// Render `view` and return a textual snapshot or status string. An empty
  /// string means there was nothing to draw.
  fn render(Self, CandidatePopupView) -> String
}

///|
/// Render a laid-out scene tree as an ASCII box.
///
/// * `Group("header")` text becomes the first content line.
/// * Every `Group("candidate")` / `Group("candidate.selected")` row becomes
///   `  1 text` or `> 2 text` (with `  annotation` appended when present).
/// * `Group("footer")` texts are joined with two spaces.
/// * An empty scene renders to the empty string.
pub fn ascii_render_scene(scene : SceneNode) -> String {
  let lines = ascii_lines(scene)
  if lines.length() == 0 {
    return ""
  }
  let mut width = 0
  for line in lines {
    width = max_int(width, line.char_length())
  }
  let border = "+" + String::make(width + 2, '-') + "+"
  let mut out = border
  for line in lines {
    let pad = width - line.char_length()
    out = out + "\n| " + line + String::make(pad, ' ') + " |"
  }
  out = out + "\n" + border
  out
}

///|
fn collect_texts_into(node : SceneNode, out : Array[String]) -> Unit {
  match node {
    Text(text) => out.push(text.text)
    Group(group) =>
      for child in group.children {
        collect_texts_into(child, out)
      }
    Rect(_) => ()
  }
}

///|
fn collect_texts(node : SceneNode) -> Array[String] {
  let out : Array[String] = []
  collect_texts_into(node, out)
  out
}

///|
fn join_texts(parts : Array[String], separator : String) -> String {
  let mut out = ""
  let mut i = 0
  while i < parts.length() {
    if i > 0 {
      out = out + separator
    }
    out = out + parts[i]
    i = i + 1
  }
  out
}

///|
fn ascii_lines(scene : SceneNode) -> Array[String] {
  let lines : Array[String] = []
  match scene {
    Group(root) =>
      for child in root.children {
        match child {
          Group(section) =>
            if section.name == "header" {
              let header = join_texts(collect_texts(Group(section)), "")
              if header != "" {
                lines.push("  " + header)
              }
            } else if section.name == "candidates" {
              for row_node in section.children {
                match row_node {
                  Group(row) => {
                    let selected = row.name == "candidate.selected"
                    let texts = collect_texts(Group(row))
                    let mut line = if selected { "> " } else { "  " }
                    let mut j = 0
                    while j < texts.length() {
                      if j == 0 {
                        line = line + texts[j]
                      } else if j == 1 {
                        line = line + " " + texts[j]
                      } else {
                        line = line + "  " + texts[j]
                      }
                      j = j + 1
                    }
                    lines.push(line)
                  }
                  _ => ()
                }
              }
            } else if section.name == "footer" {
              let footer = join_texts(collect_texts(Group(section)), "  ")
              if footer != "" {
                lines.push("  " + footer)
              }
            }
          _ => ()
        }
      }
    _ => ()
  }
  lines
}

///|
/// Deterministic ASCII snapshot renderer. Useful for tests, logs and CI.
pub struct AsciiPopupRenderer {
  mut render_count : Int32
}

///|
pub fn AsciiPopupRenderer::new() -> AsciiPopupRenderer {
  { render_count: 0, }
}

///|
/// Number of times `render` has been called on this renderer.
pub fn AsciiPopupRenderer::render_count(self : AsciiPopupRenderer) -> Int32 {
  self.render_count
}

///|
pub impl PopupRenderer for AsciiPopupRenderer with fn render(self, view) {
  self.render_count = self.render_count + 1
  ascii_render_scene(view.to_scene())
}

///|
/// Promote the trait method so callers can write `renderer.render(view)`.
pub extend AsciiPopupRenderer with PopupRenderer::{render}

///|
/// Renderer that records every scene it is asked to render, so tests can
/// assert on the laid-out tree without a real window.
pub struct MockPopupRenderer {
  mut render_count : Int32
  mut last_scene : SceneNode?
  mut last_view : CandidatePopupView?
  scenes : Array[SceneNode]
}

///|
pub fn MockPopupRenderer::new() -> MockPopupRenderer {
  { render_count: 0, last_scene: None, last_view: None, scenes: [], }
}

///|
/// Number of recorded `render` calls.
pub fn MockPopupRenderer::render_count(self : MockPopupRenderer) -> Int32 {
  self.render_count
}

///|
/// The scene produced by the most recent `render` call.
pub fn MockPopupRenderer::last_scene(self : MockPopupRenderer) -> SceneNode? {
  self.last_scene
}

///|
/// The view passed to the most recent `render` call.
pub fn MockPopupRenderer::last_view(
  self : MockPopupRenderer,
) -> CandidatePopupView? {
  self.last_view
}

///|
/// Every scene produced so far, in call order.
pub fn MockPopupRenderer::scenes(self : MockPopupRenderer) -> Array[SceneNode] {
  self.scenes.copy()
}

///|
/// Clear the recorded history and reset the render counter.
pub fn MockPopupRenderer::reset(self : MockPopupRenderer) -> Unit {
  self.render_count = 0
  self.last_scene = None
  self.last_view = None
  self.scenes.clear()
}

///|
pub impl PopupRenderer for MockPopupRenderer with fn render(self, view) {
  let scene = view.to_scene()
  self.render_count = self.render_count + 1
  self.last_scene = Some(scene)
  self.last_view = Some(view)
  self.scenes.push(scene)
  "mock:#" + self.render_count.to_string()
}

///|
/// Promote the trait method so callers can write `renderer.render(view)`.
pub extend MockPopupRenderer with PopupRenderer::{render}
