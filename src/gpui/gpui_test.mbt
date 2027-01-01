///|
test "gpui: compute_popup_placement places below, flips above, and clamps edges" {
  let vp : @gpui.ViewportRect = { x: 0, y: 0, width: 800, height: 600 }
  let popup : @gpui.PopupSize = { width: 200, height: 120 }

  let p_below = @gpui.compute_popup_placement(
    { x: 100, y: 100, width: 2, height: 20 },
    popup,
    vp,
    margin=4,
  )
  assert_false(p_below.flipped_above)
  assert_false(p_below.clamped_x)
  assert_false(p_below.clamped_y)
  assert_eq(p_below.x, 100)
  assert_eq(p_below.y, 124)

  let p_above = @gpui.compute_popup_placement(
    { x: 100, y: 520, width: 2, height: 20 },
    popup,
    vp,
    margin=4,
  )
  assert_true(p_above.flipped_above)
  assert_false(p_above.clamped_y)
  assert_eq(p_above.y, 396)

  let p_right = @gpui.compute_popup_placement(
    { x: 750, y: 100, width: 2, height: 20 },
    popup,
    vp,
    margin=4,
  )
  assert_true(p_right.clamped_x)
  assert_eq(p_right.x, 600)

  let tiny_vp : @gpui.ViewportRect = { x: 0, y: 0, width: 150, height: 80 }
  let p_tiny = @gpui.compute_popup_placement(
    { x: 10, y: 40, width: 2, height: 20 },
    popup,
    tiny_vp,
    margin=4,
  )
  assert_true(p_tiny.clamped_y)
  assert_eq(p_tiny.y, 0)
}

///|
test "gpui: AsciiPopupRenderer and MockPopupRenderer render candidates" {
  let cands = @ime.CandidateList::new(
    [@ime.Candidate::new("漢字", label="1"), @ime.Candidate::new("感じ", label="2")],
    selected_index=1,
  )
  let placement : @gpui.PopupPlacement = {
    x: 10,
    y: 20,
    width: 180,
    height: 60,
    flipped_above: false,
    clamped_x: false,
    clamped_y: false,
  }
  let theme = @gpui.PopupTheme::default()
  let ascii = @gpui.PopupRenderer::render(
    @gpui.AsciiPopupRenderer::new(),
    cands,
    placement,
    theme,
  )
  assert_true(ascii.contains("|   1. 漢字 |"))
  assert_true(ascii.contains("| > 2. 感じ |"))

  let mock = @gpui.MockPopupRenderer::new()
  let res = @gpui.PopupRenderer::render(mock, cands, placement, theme)
  assert_eq(res, "mock-rendered:1")
  assert_eq(mock.render_count, 1)
  assert_eq(mock.last_placement, Some(placement))
}
