///|
fn screen_1280x720() -> ScreenBounds {
  ScreenBounds::from_size(1280, 720)
}

///|
fn cursor_at(x : Int32, y : Int32) -> @ime.CursorRect {
  @ime.CursorRect::new(x, y, 2, 20)
}

///|
fn candidate_items(count : Int32) -> Array[@ime.Candidate] {
  let items : Array[@ime.Candidate] = []
  let mut i = 1
  while i <= count {
    items.push(
      @ime.Candidate::new(
        "候補" + i.to_string(),
        annotation="a" + i.to_string(),
      ),
    )
    i = i + 1
  }
  items
}

///|
test "placement defaults below the cursor" {
  let result = compute_popup_placement(
    cursor_at(100, 100),
    screen_1280x720(),
    200,
    150,
  )
  assert_eq(result.x, 100)
  assert_eq(result.y, 124)
  assert_eq(result.placement, BelowCursor)
  assert_eq(result.width, 200)
  assert_eq(result.height, 150)
  assert_eq(result.right(), 300)
  assert_eq(result.bottom(), 274)
}

///|
test "placement respects a custom gap" {
  let result = compute_popup_placement(
    cursor_at(100, 100),
    screen_1280x720(),
    200,
    150,
    gap=10,
  )
  assert_eq(result.y, 130)
  assert_eq(result.placement, BelowCursor)
}

///|
test "placement flips above when the bottom edge would overflow" {
  let flipped = compute_popup_placement(
    cursor_at(100, 650),
    screen_1280x720(),
    200,
    150,
  )
  assert_eq(flipped.placement, AboveCursor)
  assert_eq(flipped.x, 100)
  assert_eq(flipped.y, 496)
  assert_eq(flipped.bottom(), 646)
  // Exactly touching the bottom edge still fits below.
  let exact = compute_popup_placement(
    cursor_at(100, 546),
    screen_1280x720(),
    200,
    150,
  )
  assert_eq(exact.placement, BelowCursor)
  assert_eq(exact.y, 570)
  assert_eq(exact.bottom(), 720)
  // One pixel lower no longer fits below, so it flips above.
  let one_over = compute_popup_placement(
    cursor_at(100, 547),
    screen_1280x720(),
    200,
    150,
  )
  assert_eq(one_over.placement, AboveCursor)
  assert_eq(one_over.y, 393)
}

///|
test "placement clamps horizontally into the screen" {
  let right = compute_popup_placement(
    cursor_at(1200, 100),
    screen_1280x720(),
    200,
    150,
  )
  assert_eq(right.x, 1080)
  assert_eq(right.placement, BelowCursor)
  let left = compute_popup_placement(
    cursor_at(-50, 100),
    screen_1280x720(),
    200,
    150,
  )
  assert_eq(left.x, 0)
  let wider = compute_popup_placement(
    cursor_at(10, 10),
    ScreenBounds::from_size(100, 100),
    200,
    20,
  )
  assert_eq(wider.x, 0)
  assert_eq(wider.width, 200)
  assert_eq(wider.y, 34)
}

///|
test "placement honors a screen with a non-zero origin" {
  let screen = ScreenBounds::new(100, 50, 800, 600)
  assert_eq(screen.right(), 900)
  assert_eq(screen.bottom(), 650)
  let clamped_left = compute_popup_placement(
    cursor_at(50, 60),
    screen,
    200,
    100,
  )
  assert_eq(clamped_left.x, 100)
  assert_eq(clamped_left.y, 84)
  assert_eq(clamped_left.placement, BelowCursor)
  let clamped_right = compute_popup_placement(
    cursor_at(850, 600),
    screen,
    200,
    100,
  )
  assert_eq(clamped_right.x, 700)
  assert_eq(clamped_right.y, 496)
  assert_eq(clamped_right.placement, AboveCursor)
}

///|
test "placement applies the DPI scale to coordinates and dimensions" {
  let below = compute_popup_placement(
    cursor_at(100, 500),
    screen_1280x720(),
    200,
    150,
    scale=2,
  )
  assert_eq(below.placement, BelowCursor)
  assert_eq(below.x, 200)
  assert_eq(below.y, 1048)
  assert_eq(below.width, 400)
  assert_eq(below.height, 300)
  assert_eq(below.bottom(), 1348)
  // The same logical cursor overflows once scaled by 2 and flips above.
  let flipped = compute_popup_placement(
    cursor_at(100, 700),
    screen_1280x720(),
    200,
    150,
    scale=2,
  )
  assert_eq(flipped.placement, AboveCursor)
  assert_eq(flipped.x, 200)
  assert_eq(flipped.y, 1092)
  assert_eq(flipped.width, 400)
  assert_eq(flipped.height, 300)
  // The gap is scaled as well.
  let gapped = compute_popup_placement(
    cursor_at(100, 100),
    screen_1280x720(),
    200,
    150,
    gap=10,
    scale=2,
  )
  assert_eq(gapped.x, 200)
  assert_eq(gapped.y, 260)
  assert_eq(gapped.width, 400)
  assert_eq(gapped.height, 300)
  // Scales below 1 are treated as 1.
  let clamped_scale = compute_popup_placement(
    cursor_at(100, 100),
    screen_1280x720(),
    200,
    150,
    scale=0,
  )
  assert_eq(
    clamped_scale,
    compute_popup_placement(cursor_at(100, 100), screen_1280x720(), 200, 150),
  )
}

///|
test "placement clamps when neither side fits" {
  let screen = ScreenBounds::from_size(1280, 300)
  // Below has more room (146px vs 126px): stay below and clamp to the screen.
  let below_wins = compute_popup_placement(
    cursor_at(100, 130),
    screen,
    200,
    250,
  )
  assert_eq(below_wins.placement, BelowCursor)
  assert_eq(below_wins.y, 50)
  assert_eq(below_wins.x, 100)
  assert_eq(below_wins.bottom(), 300)
  // Above has more room (196px vs 76px): flip above and clamp to the top.
  let above_wins = compute_popup_placement(
    cursor_at(100, 200),
    screen,
    200,
    250,
  )
  assert_eq(above_wins.placement, AboveCursor)
  assert_eq(above_wins.y, 0)
  // A tie prefers below.
  let tie = compute_popup_placement(cursor_at(100, 140), screen, 200, 250)
  assert_eq(tie.placement, BelowCursor)
  assert_eq(tie.y, 50)
  // A popup larger than the screen is pinned to the screen origin.
  let huge = compute_popup_placement(
    cursor_at(10, 10),
    ScreenBounds::from_size(100, 100),
    300,
    300,
  )
  assert_eq(huge.placement, BelowCursor)
  assert_eq(huge.x, 0)
  assert_eq(huge.y, 0)
  assert_eq(huge.width, 300)
  assert_eq(huge.height, 300)
}

///|
test "placement clamps non-positive popup sizes and gaps" {
  let tiny = compute_popup_placement(
    cursor_at(100, 100),
    screen_1280x720(),
    -10,
    0,
  )
  assert_eq(tiny.width, 0)
  assert_eq(tiny.height, 0)
  assert_eq(tiny.x, 100)
  assert_eq(tiny.y, 124)
  assert_eq(tiny.placement, BelowCursor)
  let zero_gap = compute_popup_placement(
    cursor_at(100, 100),
    screen_1280x720(),
    200,
    150,
    gap=-5,
  )
  assert_eq(zero_gap.y, 120)
}

///|
test "theme defaults and color helpers" {
  let theme = PopupTheme::default()
  assert_eq(theme.max_candidates, 9)
  assert_eq(theme.padding, 8)
  assert_eq(theme.font_size, 14)
  assert_eq(theme.line_height, 22)
  assert_eq(theme.corner_radius, 6)
  assert_eq(theme.min_width, 160)
  assert_eq(theme.border_width, 1)
  assert_eq(theme.background_color, Color::from_hex(0x1E1E1E))
  assert_eq(theme.selected_background_color, Color::from_hex(0x2F6FEB))
  assert_eq(Color::from_hex(0x2F6FEB).to_hex(), "#2f6feb")
  assert_eq(Color::rgba(255, 0, 0, 128).to_hex(), "#ff000080")
  assert_eq(Color::rgb(300, -5, 10), Color::rgb(255, 0, 10))
  assert_eq(estimate_text_width("abc", 14), 21)
}

///|
test "layout paginates candidates with header and footer" {
  let theme = PopupTheme::default()
  let list = @ime.CandidateList::new(
    candidate_items(10),
    selected=3,
    page_size=2,
  )
  let view = CandidatePopupView::new(
    preedit=@ime.Preedit::single("にほん"),
    candidates=list,
  )
  assert_eq(view.header_text(), "にほん")
  assert_eq(view.page_text(), "2/5")
  assert_eq(view.selected_row(), Some(1))
  assert_true(view.is_visible())
  let rows = view.visible_candidates()
  assert_eq(rows.length(), 2)
  assert_eq(rows[0].text, "候補3")
  assert_eq(rows[1].text, "候補4")
  let scene = view.to_scene()
  match scene {
    Group(root) => {
      assert_eq(root.name, "popup")
      assert_eq(root.x, 0)
      assert_eq(root.y, 0)
      // 2px border + 16px padding + 4 lines * 22px = 106px; min_width = 160.
      assert_eq(root.width, 160)
      assert_eq(root.height, 106)
      assert_eq(root.children.length(), 4)
      match root.children[0] {
        Rect(background) => {
          assert_eq(background.width, 160)
          assert_eq(background.height, 106)
          assert_eq(background.fill, theme.background_color)
          assert_eq(background.corner_radius, 6)
          assert_eq(background.border_width, 1)
          assert_eq(background.border_color, Some(theme.border_color))
        }
        _ => fail("expected background rect")
      }
      match root.children[1] {
        Group(header) => {
          assert_eq(header.name, "header")
          assert_eq(header.x, 9)
          assert_eq(header.y, 9)
          assert_eq(header.width, 142)
          assert_eq(header.height, 22)
          assert_eq(collect_texts(Group(header)), ["にほん"])
        }
        _ => fail("expected header group")
      }
      match root.children[2] {
        Group(candidates) => {
          assert_eq(candidates.name, "candidates")
          assert_eq(candidates.y, 31)
          assert_eq(candidates.height, 44)
          assert_eq(candidates.children.length(), 2)
          match candidates.children[0] {
            Group(row) => {
              assert_eq(row.name, "candidate")
              assert_eq(row.x, 9)
              assert_eq(row.y, 31)
              assert_eq(row.width, 142)
              assert_eq(row.height, 22)
              assert_eq(collect_texts(Group(row)), ["1", "候補3", "a3"])
              match row.children[0] {
                Rect(highlight) => {
                  assert_eq(highlight.fill, theme.background_color)
                  assert_eq(highlight.corner_radius, 0)
                  assert_eq(highlight.border_width, 0)
                }
                _ => fail("expected row background rect")
              }
              match row.children[1] {
                Text(label) => {
                  assert_eq(label.text, "1")
                  assert_eq(label.color, theme.foreground_color)
                  assert_eq(label.font_size, 14)
                  assert_eq(label.bold, false)
                }
                _ => fail("expected label text")
              }
            }
            _ => fail("expected candidate row")
          }
          match candidates.children[1] {
            Group(row) => {
              assert_eq(row.name, "candidate.selected")
              assert_eq(row.y, 53)
              assert_eq(collect_texts(Group(row)), ["2", "候補4", "a4"])
            }
            _ => fail("expected selected candidate row")
          }
        }
        _ => fail("expected candidates group")
      }
      match root.children[3] {
        Group(footer) => {
          assert_eq(footer.name, "footer")
          assert_eq(footer.y, 75)
          assert_eq(collect_texts(Group(footer)), ["2/5"])
        }
        _ => fail("expected footer group")
      }
    }
    _ => fail("expected popup group")
  }
}
