///|
#derive(Debug, Eq)
pub(all) struct ViewportRect {
  x : Int
  y : Int
  width : Int
  height : Int
}

///|
#derive(Debug, Eq)
pub(all) struct PopupSize {
  width : Int
  height : Int
}

///|
#derive(Debug, Eq)
pub(all) struct PopupPlacement {
  x : Int
  y : Int
  width : Int
  height : Int
  flipped_above : Bool
  clamped_x : Bool
  clamped_y : Bool
}

///|
/// Computes candidate popup placement relative to the caret inside `viewport`.
/// Prefers placing below the caret; flips above if bottom overflows and above fits better;
/// finally clamps both X and Y inside the viewport.
pub fn compute_popup_placement(
  caret : @ime.CaretRect,
  popup : PopupSize,
  viewport : ViewportRect,
  margin? : Int = 4,
) -> PopupPlacement {
  let m = if margin < 0 { 0 } else { margin }
  let vp_right = viewport.x + viewport.width
  let vp_bottom = viewport.y + viewport.height

  let below_y = caret.y + caret.height + m
  let above_y = caret.y - popup.height - m
  let fits_below = below_y + popup.height <= vp_bottom
  let fits_above = above_y >= viewport.y

  let (raw_y, flipped_above) = if fits_below {
    (below_y, false)
  } else if fits_above {
    (above_y, true)
  } else {
    let space_below = vp_bottom - below_y
    let space_above = caret.y - m - viewport.y
    if space_above > space_below {
      (above_y, true)
    } else {
      (below_y, false)
    }
  }

  let max_x = if vp_right - popup.width > viewport.x {
    vp_right - popup.width
  } else {
    viewport.x
  }
  let (x, clamped_x) = if caret.x < viewport.x {
    (viewport.x, true)
  } else if caret.x > max_x {
    (max_x, true)
  } else {
    (caret.x, false)
  }

  let max_y = if vp_bottom - popup.height > viewport.y {
    vp_bottom - popup.height
  } else {
    viewport.y
  }
  let (y, clamped_y) = if raw_y < viewport.y {
    (viewport.y, true)
  } else if raw_y > max_y {
    (max_y, true)
  } else {
    (raw_y, false)
  }

  { x, y, width: popup.width, height: popup.height, flipped_above, clamped_x, clamped_y }
}

///|
#derive(Debug, Eq)
pub(all) struct PopupTheme {
  background : String
  foreground : String
  selected_bg : String
  selected_fg : String
  border_color : String
  padding : Int
  item_height : Int
  font_size : Int
}

///|
pub fn PopupTheme::default() -> PopupTheme {
  {
    background: "#1e1e2e",
    foreground: "#cdd6f4",
    selected_bg: "#45475a",
    selected_fg: "#f5e0dc",
    border_color: "#585b70",
    padding: 6,
    item_height: 24,
    font_size: 14,
  }
}

///|
#derive(Debug, Eq)
pub(all) enum SceneNode {
  Box(Int, Int, Int, Int, String)
  Border(Int, Int, Int, Int, String)
  Highlight(Int, Int, Int, Int, String)
  Text(Int, Int, String, String)
  Group(Array[SceneNode])
}

///|
pub fn build_popup_scene(
  candidates : @ime.CandidateList,
  placement : PopupPlacement,
  theme : PopupTheme,
) -> SceneNode {
  let nodes : Array[SceneNode] = []
  nodes.push(
    SceneNode::Box(
      placement.x,
      placement.y,
      placement.width,
      placement.height,
      theme.background,
    ),
  )
  nodes.push(
    SceneNode::Border(
      placement.x,
      placement.y,
      placement.width,
      placement.height,
      theme.border_color,
    ),
  )
  let count = if candidates.items.length() < candidates.page_size {
    candidates.items.length()
  } else {
    candidates.page_size
  }
  for i = 0; i < count; i = i + 1 {
    let item = candidates.items[i]
    let row_y = placement.y + theme.padding + i * theme.item_height
    let is_sel = i == candidates.selected_index
    if is_sel {
      nodes.push(
        SceneNode::Highlight(
          placement.x + 2,
          row_y,
          placement.width - 4,
          theme.item_height,
          theme.selected_bg,
        ),
      )
    }
    let label_prefix = if item.label.length() > 0 {
      item.label + ". "
    } else {
      (i + 1).to_string() + ". "
    }
    let fg = if is_sel { theme.selected_fg } else { theme.foreground }
    nodes.push(
      SceneNode::Text(
        placement.x + theme.padding,
        row_y + 4,
        label_prefix + item.text,
        fg,
      ),
    )
  }
  SceneNode::Group(nodes)
}

///|
pub(open) trait PopupRenderer {
  render(Self, @ime.CandidateList, PopupPlacement, PopupTheme) -> String
}

///|
/// Pure MoonBit ASCII candidate popup renderer for terminals and snapshot tests.
pub struct AsciiPopupRenderer {}

///|
pub fn AsciiPopupRenderer::new() -> AsciiPopupRenderer {
  AsciiPopupRenderer::{}
}

///|
pub impl PopupRenderer for AsciiPopupRenderer with render(
  _self,
  candidates,
  _placement,
  _theme,
) {
  let sb = StringBuilder()
  sb.write_string("+------------------+\n")
  for i = 0; i < candidates.items.length(); i = i + 1 {
    let item = candidates.items[i]
    let marker = if i == candidates.selected_index { ">" } else { " " }
    let lbl = if item.label.length() > 0 {
      item.label
    } else {
      (i + 1).to_string()
    }
    sb.write_string("| ")
    sb.write_string(marker)
    sb.write_string(" ")
    sb.write_string(lbl)
    sb.write_string(". ")
    sb.write_string(item.text)
    sb.write_string(" |\n")
  }
  sb.write_string("+------------------+")
  sb.to_string()
}

///|
/// Mock renderer that records scene trees and placements for unit testing.
pub struct MockPopupRenderer {
  mut last_placement : PopupPlacement?
  mut last_scene : SceneNode?
  mut render_count : Int
}

///|
pub fn MockPopupRenderer::new() -> MockPopupRenderer {
  { last_placement: None, last_scene: None, render_count: 0 }
}

///|
pub impl PopupRenderer for MockPopupRenderer with render(
  self,
  candidates,
  placement,
  theme,
) {
  self.last_placement = Some(placement)
  self.last_scene = Some(build_popup_scene(candidates, placement, theme))
  self.render_count = self.render_count + 1
  "mock-rendered:" + self.render_count.to_string()
}
