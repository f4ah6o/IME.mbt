///|
test "layout caps rows with theme.max_candidates" {
  let items : Array[@ime.Candidate] = []
  let mut i = 1
  while i < 10 {
    items.push(@ime.Candidate::new("c" + i.to_string()))
    i = i + 1
  }
  let theme = { ..PopupTheme::default(), max_candidates: 2, }
  let list = @ime.CandidateList::new(items, selected=3, page_size=9)
  let view = CandidatePopupView::new(candidates=list, theme~)
  assert_eq(view.page_text(), "1/1")
  assert_eq(view.visible_candidates().length(), 2)
  // The selected candidate (row 3) is hidden by the cap.
  assert_eq(view.selected_row(), None)
  match view.to_scene() {
    Group(root) => {
      // No header: background + candidates + footer = 3 children.
      assert_eq(root.children.length(), 3)
      // 2px border + 16px padding + 3 lines * 22px = 84px.
      assert_eq(root.height, 84)
      match root.children[1] {
        Group(candidates) => {
          assert_eq(candidates.children.length(), 2)
          match candidates.children[0] {
            Group(row) => assert_eq(row.name, "candidate")
            _ => fail("expected candidate row")
          }
          match candidates.children[1] {
            Group(row) => assert_eq(row.name, "candidate")
            _ => fail("expected candidate row")
          }
        }
        _ => fail("expected candidates group")
      }
    }
    _ => fail("expected popup group")
  }
  // A selection that is still visible is highlighted.
  let visible_selection = CandidatePopupView::new(
    candidates=@ime.CandidateList::new(items, selected=1, page_size=9),
    theme~,
  )
  assert_eq(visible_selection.selected_row(), Some(1))
  match visible_selection.to_scene() {
    Group(root) =>
      match root.children[1] {
        Group(candidates) => {
          match candidates.children[0] {
            Group(row) => assert_eq(row.name, "candidate")
            _ => fail("expected candidate row")
          }
          match candidates.children[1] {
            Group(row) => {
              assert_eq(row.name, "candidate.selected")
              match row.children[0] {
                Rect(highlight) =>
                  assert_eq(
                    highlight.fill,
                    PopupTheme::default().selected_background_color,
                  )
                _ => fail("expected highlight rect")
              }
              match row.children[1] {
                Text(label) => {
                  assert_eq(label.text, "2")
                  assert_eq(
                    label.color,
                    PopupTheme::default().selected_foreground_color,
                  )
                  assert_eq(label.bold, true)
                }
                _ => fail("expected label text")
              }
            }
            _ => fail("expected selected candidate row")
          }
        }
        _ => fail("expected candidates group")
      }
    _ => fail("expected popup group")
  }
}

///|
test "layout hides invisible or empty candidates" {
  let items = [@ime.Candidate::new("東京")]
  let hidden = @ime.CandidateList::new(items, visible=false)
  let view = CandidatePopupView::new(candidates=hidden)
  assert_eq(view.visible_candidates().length(), 0)
  assert_eq(view.page_text(), "")
  assert_eq(view.selected_row(), None)
  assert_eq(view.is_visible(), false)
  let empty_scene = view.to_scene()
  match empty_scene {
    Group(root) => {
      assert_eq(root.name, "popup")
      assert_eq(root.width, 0)
      assert_eq(root.height, 0)
      assert_eq(root.children.length(), 0)
    }
    _ => fail("expected popup group")
  }
  // An empty candidate list with a preedit still shows the header only.
  let header_only = CandidatePopupView::new(
    preedit=@ime.Preedit::single("あ"),
    candidates=@ime.CandidateList::new([]),
  )
  assert_eq(header_only.page_text(), "")
  assert_true(header_only.is_visible())
  match header_only.to_scene() {
    Group(root) => {
      // Background + header only.
      assert_eq(root.children.length(), 2)
      assert_eq(root.width, 160)
      assert_eq(root.height, 40)
      match root.children[1] {
        Group(header) => {
          assert_eq(header.name, "header")
          assert_eq(collect_texts(Group(header)), ["あ"])
        }
        _ => fail("expected header group")
      }
    }
    _ => fail("expected popup group")
  }
}

///|
test "spinner glyphs cycle deterministically" {
  assert_eq(spinner_frame_glyph(0), "|")
  assert_eq(spinner_frame_glyph(1), "/")
  assert_eq(spinner_frame_glyph(2), "-")
  assert_eq(spinner_frame_glyph(3), "\\")
  assert_eq(spinner_frame_glyph(4), "|")
  assert_eq(spinner_frame_glyph(-1), "\\")
}

///|
///"
test "layout shows the spinner footer while inferring" {
  let theme = PopupTheme::default()
  let view = CandidatePopupView::new(inferring=true, spinner_frame=1)
  assert_eq(view.header_text(), "")
  assert_eq(view.page_text(), "")
  assert_eq(view.spinner_text(), "thinking /")
  assert_true(view.is_visible())
  match view.to_scene() {
    Group(root) => {
      // Background + footer only.
      assert_eq(root.children.length(), 2)
      assert_eq(root.width, 160)
      assert_eq(root.height, 40)
      match root.children[1] {
        Group(footer) => {
          assert_eq(footer.name, "footer")
          assert_eq(footer.x, 9)
          assert_eq(footer.y, 9)
          assert_eq(footer.width, 142)
          assert_eq(collect_texts(Group(footer)), ["thinking /"])
          // Right-aligned inside the content area.
          match footer.children[0] {
            Text(spinner) => {
              assert_eq(spinner.text, "thinking /")
              assert_eq(spinner.x, 9 + 142 - 4 - 70)
              assert_eq(spinner.color, theme.foreground_color)
            }
            _ => fail("expected spinner text")
          }
        }
        _ => fail("expected footer group")
      }
    }
    _ => fail("expected popup group")
  }
  // While inferring with existing candidates, both page indicator and spinner
  // are present in the footer.
  let with_candidates = CandidatePopupView::new(
    candidates=@ime.CandidateList::new([@ime.Candidate::new("東京")]),
    inferring=true,
    spinner_frame=0,
  )
  assert_eq(with_candidates.spinner_text(), "thinking |")
  assert_eq(with_candidates.page_text(), "1/1")
  match with_candidates.to_scene() {
    Group(root) =>
      match root.children[2] {
        Group(footer) => {
          assert_eq(footer.name, "footer")
          assert_eq(collect_texts(Group(footer)), ["1/1", "thinking |"])
        }
        _ => fail("expected footer group")
      }
    _ => fail("expected popup group")
  }
  // Not inferring: no spinner text.
  let idle = CandidatePopupView::new(
    candidates=@ime.CandidateList::new([@ime.Candidate::new("東京")]),
  )
  assert_eq(idle.spinner_text(), "")
}

///|
test "ascii snapshot shows header rows selection and footer" {
  let items : Array[@ime.Candidate] = []
  let mut i = 1
  while i < 11 {
    items.push(@ime.Candidate::new("候補" + i.to_string()))
    i = i + 1
  }
  let list = @ime.CandidateList::new(items, selected=3, page_size=2)
  let view = CandidatePopupView::new(
    preedit=@ime.Preedit::single("にほん"),
    candidates=list,
  )
  let renderer = AsciiPopupRenderer::new()
  assert_eq(renderer.render_count(), 0)
  let snapshot = renderer.render(view)
  let expected = "+---------+\n|   にほん   |\n|   1 候補3 |\n| > 2 候補4 |\n|   2/5   |\n+---------+"
  assert_eq(snapshot, expected)
  assert_eq(renderer.render_count(), 1)
}

///|
test "ascii snapshot shows annotations and spinner" {
  let items = [
    @ime.Candidate::new("東京", annotation="Tokyo"),
    @ime.Candidate::new("大阪", annotation="Osaka"),
  ]
  let view = CandidatePopupView::new(
    candidates=@ime.CandidateList::new(items),
    inferring=true,
    spinner_frame=1,
  )
  let renderer = AsciiPopupRenderer::new()
  let snapshot = renderer.render(view)
  let expected = "+-------------------+\n| > 1 東京  Tokyo     |\n|   2 大阪  Osaka     |\n|   1/1  thinking / |\n+-------------------+"
  assert_eq(snapshot, expected)
  assert_eq(renderer.render_count(), 1)
}

///|
test "ascii renderer returns an empty string for an empty view" {
  let renderer = AsciiPopupRenderer::new()
  let view = CandidatePopupView::new()
  assert_eq(view.is_visible(), false)
  assert_eq(renderer.render(view), "")
  assert_eq(renderer.render_count(), 1)
}

///|
test "ascii snapshot for an inferring view without candidates" {
  let view = CandidatePopupView::new(inferring=true, spinner_frame=2)
  let renderer = AsciiPopupRenderer::new()
  let snapshot = renderer.render(view)
  assert_eq(snapshot, "+--------------+\n|   thinking - |\n+--------------+")
}

///|
test "mock renderer records scenes and counts renders" {
  let renderer = MockPopupRenderer::new()
  assert_eq(renderer.render_count(), 0)
  assert_eq(renderer.last_scene(), None)
  assert_eq(renderer.last_view(), None)
  assert_eq(renderer.scenes().length(), 0)
  let items = [@ime.Candidate::new("東京"), @ime.Candidate::new("大阪")]
  let view1 = CandidatePopupView::new(
    preedit=@ime.Preedit::single("とう"),
    candidates=@ime.CandidateList::new(items),
  )
  assert_eq(renderer.render(view1), "mock:#1")
  assert_eq(renderer.render_count(), 1)
  assert_eq(renderer.last_scene(), Some(view1.to_scene()))
  assert_eq(renderer.last_view(), Some(view1))
  let view2 = CandidatePopupView::new(inferring=true, spinner_frame=2)
  assert_eq(renderer.render(view2), "mock:#2")
  assert_eq(renderer.render_count(), 2)
  assert_eq(renderer.last_scene(), Some(view2.to_scene()))
  assert_eq(renderer.last_view(), Some(view2))
  let scenes = renderer.scenes()
  assert_eq(scenes.length(), 2)
  assert_eq(scenes[0], view1.to_scene())
  assert_eq(scenes[1], view2.to_scene())
  // The returned history is a copy: mutating it must not affect the renderer.
  scenes.push(view1.to_scene())
  assert_eq(renderer.scenes().length(), 2)
  renderer.reset()
  assert_eq(renderer.render_count(), 0)
  assert_eq(renderer.last_scene(), None)
  assert_eq(renderer.last_view(), None)
  assert_eq(renderer.scenes().length(), 0)
}

///|
fn[R : PopupRenderer] render_popup(
  renderer : R,
  view : CandidatePopupView,
) -> String {
  renderer.render(view)
}

///|
test "both renderers satisfy the PopupRenderer trait" {
  let view = CandidatePopupView::new(inferring=true, spinner_frame=0)
  let ascii = AsciiPopupRenderer::new()
  let mock = MockPopupRenderer::new()
  assert_eq(render_popup(ascii, view), ascii_render_scene(view.to_scene()))
  assert_eq(render_popup(mock, view), "mock:#1")
  assert_eq(ascii.render_count(), 1)
  assert_eq(mock.render_count(), 1)
  assert_eq(mock.last_scene(), Some(view.to_scene()))
}
