///|
/// RGBA color with 0..255 components, as consumed by the popup scene.
#derive(Eq, Debug)
pub(all) struct Color {
  r : Int32
  g : Int32
  b : Int32
  a : Int32
}

///|
fn clamp_byte(value : Int32) -> Int32 {
  if value < 0 {
    0
  } else if value > 255 {
    255
  } else {
    value
  }
}

///|
pub fn Color::rgb(r : Int32, g : Int32, b : Int32) -> Color {
  { r: clamp_byte(r), g: clamp_byte(g), b: clamp_byte(b), a: 255, }
}

///|
pub fn Color::rgba(r : Int32, g : Int32, b : Int32, a : Int32) -> Color {
  { r: clamp_byte(r), g: clamp_byte(g), b: clamp_byte(b), a: clamp_byte(a), }
}

///|
/// Build a color from a `0xRRGGBB` literal.
pub fn Color::from_hex(rgb : Int32) -> Color {
  Color::rgb((rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF)
}

///|
fn hex_component(value : Int32) -> String {
  let digits = value.to_string(radix=16)
  if digits.length() < 2 {
    "0" + digits
  } else {
    digits
  }
}

///|
/// `#rrggbb`, or `#rrggbbaa` when the alpha channel is not fully opaque.
pub fn Color::to_hex(self : Color) -> String {
  let base = "#" +
    hex_component(self.r) +
    hex_component(self.g) +
    hex_component(self.b)
  if self.a == 255 {
    base
  } else {
    base + hex_component(self.a)
  }
}

///|
/// Visual configuration of the candidate popup. Sizes are logical pixels.
#derive(Eq, Debug)
pub(all) struct PopupTheme {
  background_color : Color
  foreground_color : Color
  selected_background_color : Color
  selected_foreground_color : Color
  annotation_color : Color
  border_color : Color
  corner_radius : Int32
  padding : Int32
  font_size : Int32
  line_height : Int32
  max_candidates : Int32
  min_width : Int32
  border_width : Int32
}

///|
/// Default dark popup theme: 9 candidates per page, 14px font, 22px rows.
pub fn PopupTheme::default() -> PopupTheme {
  {
    background_color: Color::from_hex(0x1E1E1E),
    foreground_color: Color::from_hex(0xF2F2F2),
    selected_background_color: Color::from_hex(0x2F6FEB),
    selected_foreground_color: Color::from_hex(0xFFFFFF),
    annotation_color: Color::from_hex(0xA0A0A0),
    border_color: Color::from_hex(0x3C3C3C),
    corner_radius: 6,
    padding: 8,
    font_size: 14,
    line_height: 22,
    max_candidates: 9,
    min_width: 160,
    border_width: 1,
  }
}

///|
/// A filled rectangle, optionally rounded and bordered.
#derive(Eq, Debug)
pub(all) struct SceneRect {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
  fill : Color
  corner_radius : Int32
  border_color : Color?
  border_width : Int32
}

///|
pub fn SceneRect::new(
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
  fill : Color,
  corner_radius? : Int32,
  border_color? : Color,
  border_width? : Int32,
) -> SceneRect {
  {
    x,
    y,
    width,
    height,
    fill,
    corner_radius: corner_radius.unwrap_or(0),
    border_color,
    border_width: border_width.unwrap_or(0),
  }
}

///|
/// A single line of text positioned at its top-left corner.
#derive(Eq, Debug)
pub(all) struct SceneText {
  x : Int32
  y : Int32
  text : String
  color : Color
  font_size : Int32
  bold : Bool
}

///|
pub fn SceneText::new(
  x : Int32,
  y : Int32,
  text : String,
  color : Color,
  font_size? : Int32,
  bold? : Bool,
) -> SceneText {
  {
    x,
    y,
    text,
    color,
    font_size: font_size.unwrap_or(14),
    bold: bold.unwrap_or(false),
  }
}

///|
/// A named group of nodes. Group names are part of the scene contract:
/// `"popup"` (root), `"header"`, `"candidates"`, `"candidate"`,
/// `"candidate.selected"` and `"footer"`.
#derive(Eq, Debug)
pub(all) struct SceneGroup {
  name : String
  x : Int32
  y : Int32
  width : Int32
  height : Int32
  children : Array[SceneNode]
}

///|
pub fn SceneGroup::new(
  name : String,
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
  children? : Array[SceneNode],
) -> SceneGroup {
  { name, x, y, width, height, children: children.unwrap_or([]), }
}

///|
/// Declarative render tree consumed by `PopupRenderer` implementations.
#derive(Eq, Debug)
pub(all) enum SceneNode {
  Rect(SceneRect)
  Text(SceneText)
  Group(SceneGroup)
}

///|
pub fn SceneNode::rect(
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
  fill : Color,
  corner_radius? : Int32,
  border_color? : Color,
  border_width? : Int32,
) -> SceneNode {
  Rect({
    x,
    y,
    width,
    height,
    fill,
    corner_radius: corner_radius.unwrap_or(0),
    border_color,
    border_width: border_width.unwrap_or(0),
  })
}

///|
pub fn SceneNode::text(
  x : Int32,
  y : Int32,
  text : String,
  color : Color,
  font_size? : Int32,
  bold? : Bool,
) -> SceneNode {
  Text({
    x,
    y,
    text,
    color,
    font_size: font_size.unwrap_or(14),
    bold: bold.unwrap_or(false),
  })
}

///|
pub fn SceneNode::group(
  name : String,
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
  children? : Array[SceneNode],
) -> SceneNode {
  Group({ name, x, y, width, height, children: children.unwrap_or([]), })
}

///|
pub fn SceneNode::x(self : SceneNode) -> Int32 {
  match self {
    Rect(rect) => rect.x
    Text(text) => text.x
    Group(group) => group.x
  }
}

///|
pub fn SceneNode::y(self : SceneNode) -> Int32 {
  match self {
    Rect(rect) => rect.y
    Text(text) => text.y
    Group(group) => group.y
  }
}

///|
pub fn SceneNode::width(self : SceneNode) -> Int32 {
  match self {
    Rect(rect) => rect.width
    Text(_) => 0
    Group(group) => group.width
  }
}

///|
pub fn SceneNode::height(self : SceneNode) -> Int32 {
  match self {
    Rect(rect) => rect.height
    Text(_) => 0
    Group(group) => group.height
  }
}

///|
/// Number of spinner frames cycled by `spinner_frame`.
pub const SPINNER_FRAME_COUNT : Int32 = 4

///|
/// Spinner glyph for a frame index; negative values wrap around.
pub fn spinner_frame_glyph(frame : Int32) -> String {
  let index = (frame % SPINNER_FRAME_COUNT + SPINNER_FRAME_COUNT) %
    SPINNER_FRAME_COUNT
  match index {
    0 => "|"
    1 => "/"
    2 => "-"
    _ => "\\"
  }
}

///|
/// Approximate width of a text run in pixels. The layout has no font metrics,
/// so each Unicode scalar is assumed to be half the font size wide (at least
/// one pixel).
pub fn estimate_text_width(text : String, font_size : Int32) -> Int32 {
  let per_char = if font_size / 2 < 1 { 1 } else { font_size / 2 }
  text.char_length() * per_char
}

///|
/// Everything needed to lay out one candidate popup: the current preedit,
/// the candidate list, the theme, and whether an AI backend is still
/// inferring candidates.
#derive(Eq, Debug)
pub(all) struct CandidatePopupView {
  preedit : @ime.Preedit?
  candidates : @ime.CandidateList?
  theme : PopupTheme
  inferring : Bool
  spinner_frame : Int32
}

///|
pub fn CandidatePopupView::new(
  preedit? : @ime.Preedit,
  candidates? : @ime.CandidateList,
  theme? : PopupTheme,
  inferring? : Bool,
  spinner_frame? : Int32,
) -> CandidatePopupView {
  {
    preedit,
    candidates,
    theme: theme.unwrap_or(PopupTheme::default()),
    inferring: inferring.unwrap_or(false),
    spinner_frame: spinner_frame.unwrap_or(0),
  }
}

///|
/// Candidate list that should be drawn; hidden or empty lists are ignored.
fn CandidatePopupView::active_candidates(
  self : CandidatePopupView,
) -> @ime.CandidateList? {
  match self.candidates {
    Some(list) =>
      if list.visible && !list.is_empty() {
        Some(list)
      } else {
        None
      }
    None => None
  }
}

///|
/// Preedit text shown in the popup header (`""` when there is no preedit).
pub fn CandidatePopupView::header_text(self : CandidatePopupView) -> String {
  match self.preedit {
    Some(preedit) => preedit.plain_text()
    None => ""
  }
}

///|
/// Candidates on the current page, capped by `theme.max_candidates`.
pub fn CandidatePopupView::visible_candidates(
  self : CandidatePopupView,
) -> Array[@ime.Candidate] {
  let out : Array[@ime.Candidate] = []
  match self.active_candidates() {
    Some(list) => {
      let limit = if self.theme.max_candidates < 0 {
        0
      } else {
        self.theme.max_candidates
      }
      let items = list.page_items()
      let mut i = 0
      while i < items.length() && i < limit {
        out.push(items[i])
        i = i + 1
      }
    }
    None => ()
  }
  out
}

///|
/// Index (within the visible rows) of the selected candidate, or `None` when
/// no candidate is selected or the selection is hidden by `max_candidates`.
pub fn CandidatePopupView::selected_row(self : CandidatePopupView) -> Int32? {
  match self.active_candidates() {
    Some(list) => {
      let rows = self.visible_candidates().length()
      let row = list.selected - list.current_page() * list.page_size
      if row >= 0 && row < rows {
        Some(row)
      } else {
        None
      }
    }
    None => None
  }
}

///|
/// Page indicator shown in the footer, e.g. `"2/5"` (empty when there are no
/// candidates).
pub fn CandidatePopupView::page_text(self : CandidatePopupView) -> String {
  match self.active_candidates() {
    Some(list) => list.page_indicator()
    None => ""
  }
}

///|
/// Spinner label shown in the footer while `inferring` is true (empty
/// otherwise). The glyph is chosen deterministically from `spinner_frame`.
pub fn CandidatePopupView::spinner_text(self : CandidatePopupView) -> String {
  if self.inferring {
    "thinking " + spinner_frame_glyph(self.spinner_frame)
  } else {
    ""
  }
}

///|
/// Whether the view has anything to draw at all.
pub fn CandidatePopupView::is_visible(self : CandidatePopupView) -> Bool {
  self.header_text() != "" ||
  self.visible_candidates().length() > 0 ||
  self.page_text() != "" ||
  self.spinner_text() != ""
}

///|
/// Lay out the popup as a declarative `SceneNode` tree.
///
/// The root is a `Group("popup")` whose children are, in order: a background
/// `Rect`, an optional `Group("header")` holding the preedit plain text, an
/// optional `Group("candidates")` holding one `Group("candidate")` or
/// `Group("candidate.selected")` per visible row (label, text, annotation),
/// and an optional `Group("footer")` holding the page indicator and the
/// spinner while inferring. A view with nothing to draw lays out to a
/// zero-sized `Group("popup")` with no children.
pub fn CandidatePopupView::to_scene(self : CandidatePopupView) -> SceneNode {
  let theme = self.theme
  let padding = if theme.padding < 0 { 0 } else { theme.padding }
  let border = if theme.border_width < 0 { 0 } else { theme.border_width }
  let line_height = if theme.line_height < 1 { 1 } else { theme.line_height }
  let font_size = if theme.font_size < 1 { 1 } else { theme.font_size }
  let per_char = if font_size / 2 < 1 { 1 } else { font_size / 2 }
  let corner_radius = if theme.corner_radius < 0 {
    0
  } else {
    theme.corner_radius
  }
  let min_width = if theme.min_width < 0 { 0 } else { theme.min_width }
  let header_text = self.header_text()
  let rows = self.visible_candidates()
  let selected_row = self.selected_row()
  let page_text = self.page_text()
  let spinner_text = self.spinner_text()
  let has_header = header_text != ""
  let has_footer = page_text != "" || spinner_text != ""
  let line_count = (if has_header { 1 } else { 0 }) +
    rows.length() +
    (if has_footer { 1 } else { 0 })
  if line_count == 0 {
    return Group(SceneGroup::new("popup", 0, 0, 0, 0))
  }
  let row_padding = if padding / 2 < 1 { 1 } else { padding / 2 }
  let label_digits = rows.length().to_string().length()
  let label_width = label_digits * per_char + per_char
  // Measure the content first so the popup width fits the widest line.
  let mut content_width = 0
  if has_header {
    content_width = max_int(
      content_width,
      estimate_text_width(header_text, font_size),
    )
  }
  let mut i = 0
  while i < rows.length() {
    let candidate = rows[i]
    let mut row_width = label_width +
      estimate_text_width(candidate.text, font_size)
    match candidate.annotation {
      Some(annotation) =>
        if annotation != "" {
          row_width = row_width +
            2 * per_char +
            estimate_text_width(annotation, font_size)
        }
      None => ()
    }
    content_width = max_int(content_width, row_width)
    i = i + 1
  }
  if has_footer {
    let mut footer_width = estimate_text_width(page_text, font_size)
    if page_text != "" && spinner_text != "" {
      footer_width = footer_width +
        2 * per_char +
        estimate_text_width(spinner_text, font_size)
    } else if spinner_text != "" {
      footer_width = estimate_text_width(spinner_text, font_size)
    }
    content_width = max_int(content_width, footer_width)
  }
  content_width = max_int(content_width, min_width - 2 * (padding + border))
  let width = content_width + 2 * (padding + border)
  let height = 2 * border + 2 * padding + line_count * line_height
  let inner_x = border + padding
  let inner_y = border + padding
  let inner_width = content_width
  let children : Array[SceneNode] = []
  // Background panel.
  children.push(
    SceneNode::rect(
      0,
      0,
      width,
      height,
      theme.background_color,
      corner_radius~,
      border_color=theme.border_color,
      border_width=border,
    ),
  )
  let mut cursor_y = inner_y
  // Header: preedit plain text.
  if has_header {
    let header_children : Array[SceneNode] = []
    header_children.push(
      SceneNode::text(
        inner_x + row_padding,
        cursor_y,
        header_text,
        theme.foreground_color,
        font_size~,
      ),
    )
    children.push(
      SceneNode::group(
        "header",
        inner_x,
        cursor_y,
        inner_width,
        line_height,
        children=header_children,
      ),
    )
    cursor_y = cursor_y + line_height
  }
  // Candidates on the current page.
  if rows.length() > 0 {
    let row_nodes : Array[SceneNode] = []
    let mut r = 0
    while r < rows.length() {
      let candidate = rows[r]
      let selected = match selected_row {
        Some(row) => row == r
        None => false
      }
      let row_y = cursor_y + r * line_height
      let row_children : Array[SceneNode] = []
      let row_fill = if selected {
        theme.selected_background_color
      } else {
        theme.background_color
      }
      let row_radius = if selected { corner_radius } else { 0 }
      row_children.push(
        SceneNode::rect(
          inner_x,
          row_y,
          inner_width,
          line_height,
          row_fill,
          corner_radius=row_radius,
        ),
      )
      let text_color = if selected {
        theme.selected_foreground_color
      } else {
        theme.foreground_color
      }
      let label = (r + 1).to_string()
      let label_x = inner_x + row_padding
      row_children.push(
        SceneNode::text(
          label_x,
          row_y,
          label,
          text_color,
          font_size~,
          bold=selected,
        ),
      )
      let value_x = label_x + label_width
      row_children.push(
        SceneNode::text(
          value_x,
          row_y,
          candidate.text,
          text_color,
          font_size~,
          bold=selected,
        ),
      )
      match candidate.annotation {
        Some(annotation) =>
          if annotation != "" {
            let annotation_color = if selected {
              theme.selected_foreground_color
            } else {
              theme.annotation_color
            }
            let annotation_x = inner_x +
              inner_width -
              row_padding -
              estimate_text_width(annotation, font_size)
            row_children.push(
              SceneNode::text(
                annotation_x,
                row_y,
                annotation,
                annotation_color,
                font_size~,
              ),
            )
          }
        None => ()
      }
      let row_name = if selected { "candidate.selected" } else { "candidate" }
      row_nodes.push(
        SceneNode::group(
          row_name,
          inner_x,
          row_y,
          inner_width,
          line_height,
          children=row_children,
        ),
      )
      r = r + 1
    }
    children.push(
      SceneNode::group(
        "candidates",
        inner_x,
        cursor_y,
        inner_width,
        rows.length() * line_height,
        children=row_nodes,
      ),
    )
    cursor_y = cursor_y + rows.length() * line_height
  }
  // Footer: page indicator on the left, spinner on the right while inferring.
  if has_footer {
    let footer_children : Array[SceneNode] = []
    if page_text != "" {
      footer_children.push(
        SceneNode::text(
          inner_x + row_padding,
          cursor_y,
          page_text,
          theme.foreground_color,
          font_size~,
        ),
      )
    }
    if spinner_text != "" {
      footer_children.push(
        SceneNode::text(
          inner_x +
          inner_width -
          row_padding -
          estimate_text_width(spinner_text, font_size),
          cursor_y,
          spinner_text,
          theme.foreground_color,
          font_size~,
        ),
      )
    }
    children.push(
      SceneNode::group(
        "footer",
        inner_x,
        cursor_y,
        inner_width,
        line_height,
        children=footer_children,
      ),
    )
  }
  Group(SceneGroup::new("popup", 0, 0, width, height, children~))
}
