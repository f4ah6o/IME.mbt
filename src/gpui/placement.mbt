///|
/// A rectangle in screen coordinates (logical pixels): `x`/`y` is the
/// top-left corner and `width`/`height` are the sizes of the screen.
#derive(Eq, Debug)
pub(all) struct ScreenBounds {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
}

///|
pub fn ScreenBounds::new(
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
) -> ScreenBounds {
  { x, y, width, height, }
}

///|
/// Bounds of a screen whose origin is `(0, 0)`.
pub fn ScreenBounds::from_size(width : Int32, height : Int32) -> ScreenBounds {
  { x: 0, y: 0, width, height, }
}

///|
pub fn ScreenBounds::right(self : ScreenBounds) -> Int32 {
  self.x + self.width
}

///|
pub fn ScreenBounds::bottom(self : ScreenBounds) -> Int32 {
  self.y + self.height
}

///|
/// Which side of the cursor the popup was placed on.
#derive(Eq, Debug)
pub(all) enum PopupPlacement {
  BelowCursor
  AboveCursor
}

///|
/// Result of `compute_popup_placement`. Coordinates and dimensions are in the
/// same (scaled) pixel space as the input screen.
#derive(Eq, Debug)
pub(all) struct PopupPlacementResult {
  x : Int32
  y : Int32
  placement : PopupPlacement
  width : Int32
  height : Int32
}

///|
pub fn PopupPlacementResult::right(self : PopupPlacementResult) -> Int32 {
  self.x + self.width
}

///|
pub fn PopupPlacementResult::bottom(self : PopupPlacementResult) -> Int32 {
  self.y + self.height
}

///|
fn max_int(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn clamp_range(value : Int32, low : Int32, high : Int32) -> Int32 {
  if high < low {
    low
  } else if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
/// Compute where a candidate popup of `popup_width` x `popup_height` (logical
/// pixels) should be placed for a cursor rectangle.
///
/// * The default placement is directly below the cursor, `gap` pixels away
///   (`gap` defaults to 4).
/// * When the popup would extend past the bottom edge of the screen it flips
///   above the cursor.
/// * Horizontally the popup starts at the cursor's left edge and is clamped
///   into the screen.
/// * When the screen is too small for either side, the side with more free
///   space is chosen (below on a tie) and the popup is clamped into the screen.
/// * `scale` is the DPI scale factor; values below 1 are treated as 1. It is
///   applied to the cursor rectangle, the screen bounds, the popup size and
///   the gap, so all inputs are logical pixels and the result is in physical
///   pixels.
pub fn compute_popup_placement(
  cursor : @ime.CursorRect,
  screen : ScreenBounds,
  popup_width : Int32,
  popup_height : Int32,
  gap? : Int32,
  scale? : Int32,
) -> PopupPlacementResult {
  let s = max_int(scale.unwrap_or(1), 1)
  let gap_px = max_int(gap.unwrap_or(4), 0) * s
  let cursor_x = cursor.x * s
  let cursor_y = cursor.y * s
  let cursor_h = max_int(cursor.height, 0) * s
  let screen_x = screen.x * s
  let screen_y = screen.y * s
  let screen_w = max_int(screen.width, 0) * s
  let screen_h = max_int(screen.height, 0) * s
  let width = max_int(popup_width, 0) * s
  let height = max_int(popup_height, 0) * s
  let screen_right = screen_x + screen_w
  let screen_bottom = screen_y + screen_h
  let below_y = cursor_y + cursor_h + gap_px
  let above_y = cursor_y - gap_px - height
  let fits_below = below_y + height <= screen_bottom
  let fits_above = above_y >= screen_y
  let placement = if fits_below {
    BelowCursor
  } else if fits_above {
    AboveCursor
  } else {
    // Neither side fits: pick the side with more free space, preferring
    // below when both sides are equally cramped.
    let space_below = screen_bottom - below_y
    let space_above = cursor_y - gap_px - screen_y
    if space_below >= space_above {
      BelowCursor
    } else {
      AboveCursor
    }
  }
  let raw_y = match placement {
    BelowCursor => below_y
    AboveCursor => above_y
  }
  // Clamp into the screen. When the popup is larger than the screen the
  // low edge wins, so the popup stays anchored to the top/left of the screen.
  let y = clamp_range(raw_y, screen_y, screen_bottom - height)
  let x = clamp_range(cursor_x, screen_x, screen_right - width)
  { x, y, placement, width, height, }
}
