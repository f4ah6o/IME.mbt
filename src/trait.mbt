///|
/// The single trait an IME implementer needs to provide. Every method except
/// `on_key` has a no-op default, so a minimal IME is just one function.
pub(open) trait InputMethod {
  fn on_key(Self, KeyEvent, Context) -> KeyAction
  fn on_activate(Self, Context) -> Unit = _
  fn on_deactivate(Self, Context) -> Unit = _
  fn on_reset(Self, Context) -> Unit = _
  fn on_surrounding_text(Self, SurroundingText, Context) -> Unit = _
  fn on_candidate_select(Self, Int32, Context) -> Unit = _
  fn on_async_result(Self, AsyncResult, Context) -> Unit = _
  fn on_load_state(Self, String, Bytes, Context) -> Unit = _
}

///|
/// Default no-op implementations shared by every `InputMethod`.
impl InputMethod with fn on_activate(_self, _cx) {
  ()
}

///|
impl InputMethod with fn on_deactivate(_self, _cx) {
  ()
}

///|
impl InputMethod with fn on_reset(_self, _cx) {
  ()
}

///|
impl InputMethod with fn on_surrounding_text(_self, _text, _cx) {
  ()
}

///|
impl InputMethod with fn on_candidate_select(_self, _index, _cx) {
  ()
}

///|
impl InputMethod with fn on_async_result(_self, _result, _cx) {
  ()
}

///|
/// Default: restoring persisted state is a no-op unless the engine stores
/// data with `Context::save_state`.
impl InputMethod with fn on_load_state(_self, _key, _data, _cx) {
  ()
}
