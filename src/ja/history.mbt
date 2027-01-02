///|
/// Learned conversion history shared by forked sessions. Copies share the same
/// mutable `core` cell, so committing in one session updates every fork.
priv struct CandStat {
  surface : String
  mut count : Int32
  mut last_tick : UInt64
}

///|
priv struct BigramStat {
  prev : String
  reading : String
  surface : String
  mut count : Int32
  mut last_tick : UInt64
}

///|
priv struct RangeStat {
  context : String
  len : Int32
  last_tick : UInt64
}

///|
priv struct HistoryCore {
  max_entries : Int32
  candidates : Map[String, Array[CandStat]]
  bigrams : Map[String, Array[BigramStat]]
  ranges : Map[String, RangeStat]
  mut total_candidates : Int32
  mut total_bigrams : Int32
  mut tick : UInt64
}

///|
fn new_history_core(max_entries : Int32) -> HistoryCore {
  let mut cap = max_entries
  if cap < 1 {
    cap = 1
  }
  if cap > 1000000 {
    cap = 1000000
  }
  {
    max_entries: cap,
    candidates: Map([]),
    bigrams: Map([]),
    ranges: Map([]),
    total_candidates: 0,
    total_bigrams: 0,
    tick: 0UL,
  }
}

///|
pub(all) struct HistoryStore {
  priv core : Array[HistoryCore]
}

///|
pub fn HistoryStore::new() -> HistoryStore {
  { core: [new_history_core(1024)] }
}

///|
pub fn HistoryStore::with_capacity(max_entries : Int32) -> HistoryStore {
  { core: [new_history_core(max_entries)] }
}

///|
fn HistoryStore::next_history_tick(self : HistoryStore) -> UInt64 {
  let core = self.core[0]
  let tick = core.tick + 1UL
  core.tick = tick
  self.core[0] = core
  tick
}

///|
fn evict_oldest_bigram(core : HistoryCore) -> Bool {
  let mut found = false
  let mut oldest_key = ""
  let mut oldest_prev = ""
  let mut oldest_reading = ""
  let mut oldest_surface = ""
  let mut oldest_tick = 0UL
  for pair in core.bigrams.to_array() {
    for entry in pair.1 {
      if !found || entry.last_tick < oldest_tick {
        found = true
        oldest_key = pair.0
        oldest_prev = entry.prev
        oldest_reading = entry.reading
        oldest_surface = entry.surface
        oldest_tick = entry.last_tick
      }
    }
  }
  if !found {
    return false
  }
  match core.bigrams.get(oldest_key) {
    Some(arr) => {
      let kept : Array[BigramStat] = []
      for entry in arr {
        if !(entry.prev == oldest_prev && entry.reading == oldest_reading && entry.surface == oldest_surface) {
          kept.push(entry)
        }
      }
      if kept.length() == 0 {
        let _ = core.bigrams.remove(oldest_key)
      } else {
        core.bigrams.set(oldest_key, kept)
      }
    }
    None => ()
  }
  true
}

///|
pub fn HistoryStore::record_candidate(
  self : HistoryStore,
  reading : String,
  surface : String,
) -> Unit {
  if reading == "" || surface == "" {
    return
  }
  let tick = self.next_history_tick()
  let core = self.core[0]
  let arr = match core.candidates.get(reading) {
    Some(existing) => existing
    None => []
  }
  let mut found = false
  let mut i = 0
  while i < arr.length() {
    if arr[i].surface == surface {
      let entry = arr[i]
      entry.count = entry.count + 1
      entry.last_tick = tick
      arr[i] = entry
      found = true
      break
    }
    i = i + 1
  }
  if !found {
    arr.push({ surface, count: 1, last_tick: tick })
    core.total_candidates = core.total_candidates + 1
  }
  core.candidates.set(reading, arr)
  while core.total_candidates > core.max_entries {
    let mut oldest_reading = ""
    let mut oldest_surface = ""
    let mut oldest_tick = 0UL
    let mut has_oldest = false
    for pair in core.candidates.to_array() {
      for entry in pair.1 {
        if !has_oldest || entry.last_tick < oldest_tick {
          has_oldest = true
          oldest_reading = pair.0
          oldest_surface = entry.surface
          oldest_tick = entry.last_tick
        }
      }
    }
    if !has_oldest {
      break
    }
    match core.candidates.get(oldest_reading) {
      Some(old_arr) => {
        let kept : Array[CandStat] = []
        for entry in old_arr {
          if entry.surface != oldest_surface {
            kept.push(entry)
          }
        }
        if kept.length() == 0 {
          let _ = core.candidates.remove(oldest_reading)
        } else {
          core.candidates.set(oldest_reading, kept)
        }
      }
      None => ()
    }
    core.total_candidates = core.total_candidates - 1
  }
  self.core[0] = core
}

///|
pub fn HistoryStore::record_bigram(
  self : HistoryStore,
  prev_surface : String,
  reading : String,
  surface : String,
) -> Unit {
  if prev_surface == "" || reading == "" || surface == "" {
    return
  }
  let tick = self.next_history_tick()
  let core = self.core[0]
  let key = prev_surface + "\u{0001}" + reading
  let arr = match core.bigrams.get(key) {
    Some(existing) => existing
    None => []
  }
  let mut found = false
  let mut i = 0
  while i < arr.length() {
    if arr[i].surface == surface {
      let entry = arr[i]
      entry.count = entry.count + 1
      entry.last_tick = tick
      arr[i] = entry
      found = true
      break
    }
    i = i + 1
  }
  if !found {
    arr.push({ prev: prev_surface, reading, surface, count: 1, last_tick: tick })
    core.total_bigrams = core.total_bigrams + 1
  }
  core.bigrams.set(key, arr)
  let max_bigrams = if core.max_entries * 4 < 16 {
    16
  } else {
    core.max_entries * 4
  }
  while core.total_bigrams > max_bigrams {
    if evict_oldest_bigram(core) {
      core.total_bigrams = core.total_bigrams - 1
    } else {
      break
    }
  }
  self.core[0] = core
}

///|
pub fn HistoryStore::record_commit(
  self : HistoryStore,
  prev_surface : String,
  reading : String,
  surface : String,
) -> Unit {
  self.record_candidate(reading, surface)
  self.record_bigram(prev_surface, reading, surface)
}

///|
pub fn HistoryStore::record_range(
  self : HistoryStore,
  reading_context : String,
  char_len : Int32,
) -> Unit {
  if reading_context == "" || char_len <= 0 {
    return
  }
  let tick = self.next_history_tick()
  let core = self.core[0]
  core.ranges.set(reading_context, { context: reading_context, len: char_len, last_tick: tick })
  let max_ranges = if core.max_entries * 2 < 64 {
    64
  } else {
    core.max_entries * 2
  }
  while core.ranges.to_array().length() > max_ranges {
    let mut oldest_key = ""
    let mut oldest_tick = 0UL
    let mut has_oldest = false
    for pair in core.ranges.to_array() {
      if !has_oldest || pair.1.last_tick < oldest_tick {
        has_oldest = true
        oldest_key = pair.0
        oldest_tick = pair.1.last_tick
      }
    }
    if !has_oldest {
      break
    }
    let _ = core.ranges.remove(oldest_key)
  }
  self.core[0] = core
}

///|
pub fn HistoryStore::preferred_char_len(
  self : HistoryStore,
  reading_context : String,
) -> Int32? {
  let core = self.core[0]
  match core.ranges.get(reading_context) {
    Some(entry) => if entry.len > 0 { Some(entry.len) } else { None }
    None => None
  }
}

///|
pub fn HistoryStore::candidates(self : HistoryStore, reading : String) -> Array[String] {
  let core = self.core[0]
  let out : Array[String] = []
  match core.candidates.get(reading) {
    None => ()
    Some(arr) => {
      let sorted = arr.copy()
      let mut i = 1
      while i < sorted.length() {
        let current = sorted[i]
        let mut j = i - 1
        while j >= 0 &&
          (sorted[j].count < current.count ||
            (sorted[j].count == current.count &&
              sorted[j].last_tick < current.last_tick)) {
          sorted[j + 1] = sorted[j]
          j = j - 1
        }
        sorted[j + 1] = current
        i = i + 1
      }
      for entry in sorted {
        if !out.contains(entry.surface) {
          out.push(entry.surface)
        }
      }
    }
  }
  out
}

///|
pub fn HistoryStore::bigram_candidate(
  self : HistoryStore,
  prev_surface : String,
  reading : String,
) -> String? {
  if prev_surface == "" {
    return None
  }
  let core = self.core[0]
  let key = prev_surface + "\u{0001}" + reading
  match core.bigrams.get(key) {
    None => None
    Some(arr) => {
      let mut best : String? = None
      let mut best_count = 0
      let mut best_tick = 0UL
      for entry in arr {
        if best is None ||
          entry.count > best_count ||
          (entry.count == best_count && entry.last_tick > best_tick) {
          best = Some(entry.surface)
          best_count = entry.count
          best_tick = entry.last_tick
        }
      }
      best
    }
  }
}

///|
pub fn HistoryStore::entry_count(self : HistoryStore) -> Int32 {
  self.core[0].total_candidates
}

///|
pub fn HistoryStore::clear(self : HistoryStore) -> Unit {
  let old = self.core[0]
  self.core[0] = new_history_core(old.max_entries)
}

///|
fn history_push_varint(out : Array[Byte], value : UInt64) -> Unit {
  let mut v = value
  while v >= 0x80UL {
    out.push(((v & 0x7FUL).to_int() | 0x80).to_byte())
    v = v >> 7
  }
  out.push(v.to_int().to_byte())
}

///|
fn history_push_string(out : Array[Byte], text : String) -> Unit {
  let bytes = @encoding.string_to_utf8(text)
  history_push_varint(out, bytes.length().to_uint64())
  let mut i = 0
  while i < bytes.length() {
    out.push(bytes[i])
    i = i + 1
  }
}

///|
/// Compact binary serialization: `MHST`, version 1, varints and UTF-8 tables.
/// Native hosts further compress these bytes with Zstd when saving history.
pub fn HistoryStore::encode_binary(self : HistoryStore) -> Bytes {
  let core = self.core[0]
  let out : Array[Byte] = []
  out.push((0x4D).to_byte())
  out.push((0x48).to_byte())
  out.push((0x53).to_byte())
  out.push((0x54).to_byte())
  out.push((1).to_byte())
  history_push_varint(out, core.max_entries.to_uint64())
  history_push_varint(out, core.tick)
  let reading_keys : Array[String] = []
  for pair in core.candidates.to_array() {
    reading_keys.push(pair.0)
  }
  reading_keys.sort()
  history_push_varint(out, reading_keys.length().to_uint64())
  for reading in reading_keys {
    history_push_string(out, reading)
    match core.candidates.get(reading) {
      Some(arr) => {
        history_push_varint(out, arr.length().to_uint64())
        for entry in arr {
          history_push_string(out, entry.surface)
          history_push_varint(out, entry.count.to_uint64())
          history_push_varint(out, entry.last_tick)
        }
      }
      None => history_push_varint(out, 0UL)
    }
  }
  history_push_varint(out, core.total_bigrams.to_uint64())
  let bigram_keys : Array[String] = []
  for pair in core.bigrams.to_array() {
    bigram_keys.push(pair.0)
  }
  bigram_keys.sort()
  for key in bigram_keys {
    match core.bigrams.get(key) {
      Some(arr) =>
        for entry in arr {
          history_push_string(out, entry.prev)
          history_push_string(out, entry.reading)
          history_push_string(out, entry.surface)
          history_push_varint(out, entry.count.to_uint64())
          history_push_varint(out, entry.last_tick)
        }
      None => ()
    }
  }
  let range_keys : Array[String] = []
  for pair in core.ranges.to_array() {
    range_keys.push(pair.0)
  }
  range_keys.sort()
  history_push_varint(out, range_keys.length().to_uint64())
  for key in range_keys {
    match core.ranges.get(key) {
      Some(entry) => {
        history_push_string(out, entry.context)
        history_push_varint(out, entry.len.to_uint64())
        history_push_varint(out, entry.last_tick)
      }
      None => ()
    }
  }
  Bytes::from_array(out)
}

///|
fn history_read_varint(data : Bytes, pos : Int32) -> (UInt64, Int32)? {
  let mut value = 0UL
  let mut shift = 0
  let mut p = pos
  let mut count = 0
  while p < data.length() && count < 10 {
    let b = data[p].to_int()
    p = p + 1
    count = count + 1
    if shift >= 64 {
      return None
    }
    let low = b & 0x7F
    if shift == 63 && low > 1 {
      return None
    }
    value = value | (low.to_uint64() << shift)
    if (b & 0x80) == 0 {
      return Some((value, p))
    }
    shift = shift + 7
  }
  None
}

///|
fn history_read_count(data : Bytes, pos : Int32) -> (Int32, Int32)? {
  match history_read_varint(data, pos) {
    None => None
    Some(pair) => {
      let (value, next) = pair
      if value > 100000000UL {
        None
      } else {
        Some((value.to_int(), next))
      }
    }
  }
}

///|
fn history_read_string(data : Bytes, pos : Int32) -> (String, Int32)? {
  match history_read_count(data, pos) {
    None => None
    Some(pair) => {
      let (len, next) = pair
      if len < 0 || next + len > data.length() {
        return None
      }
      let buf : Array[Byte] = []
      let mut i = 0
      while i < len {
        buf.push(data[next + i])
        i = i + 1
      }
      Some((@encoding.utf8_to_string(Bytes::from_array(buf)), next + len))
    }
  }
}

///|
/// Decode a blob produced by `encode_binary`. Returns None for bad magic,
/// unsupported versions, truncated data, out-of-range counts, or trailing
/// garbage; never panics on corrupt input.
pub fn decode_binary(data : Bytes) -> HistoryStore? {
  if data.length() < 6 {
    return None
  }
  if data[0].to_int() != 0x4D ||
    data[1].to_int() != 0x48 ||
    data[2].to_int() != 0x53 ||
    data[3].to_int() != 0x54 {
    return None
  }
  if data[4].to_int() != 1 {
    return None
  }
  let mut pos = 5
  let max_entries = match history_read_count(data, pos) {
    Some(pair) => {
      pos = pair.1
      pair.0
    }
    None => return None
  }
  if max_entries < 1 {
    return None
  }
  let tick = match history_read_varint(data, pos) {
    Some(pair) => {
      pos = pair.1
      pair.0
    }
    None => return None
  }
  let core = new_history_core(max_entries)
  core.tick = tick
  let group_count = match history_read_count(data, pos) {
    Some(pair) => {
      pos = pair.1
      pair.0
    }
    None => return None
  }
  if group_count > data.length() {
    return None
  }
  let mut gi = 0
  while gi < group_count {
    let reading = match history_read_string(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    let surface_count = match history_read_count(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    let stats : Array[CandStat] = []
    let mut si = 0
    while si < surface_count {
      let surface = match history_read_string(data, pos) {
        Some(pair) => {
          pos = pair.1
          pair.0
        }
        None => return None
      }
      let count = match history_read_count(data, pos) {
        Some(pair) => {
          pos = pair.1
          pair.0
        }
        None => return None
      }
      let last_tick = match history_read_varint(data, pos) {
        Some(pair) => {
          pos = pair.1
          pair.0
        }
        None => return None
      }
      if count <= 0 {
        return None
      }
      stats.push({ surface, count, last_tick })
      si = si + 1
    }
    core.candidates.set(reading, stats)
    core.total_candidates = core.total_candidates + surface_count
    gi = gi + 1
  }
  let bigram_count = match history_read_count(data, pos) {
    Some(pair) => {
      pos = pair.1
      pair.0
    }
    None => return None
  }
  if bigram_count > data.length() {
    return None
  }
  let mut bi = 0
  while bi < bigram_count {
    let prev = match history_read_string(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    let reading = match history_read_string(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    let surface = match history_read_string(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    let count = match history_read_count(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    let last_tick = match history_read_varint(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    if count <= 0 {
      return None
    }
    let key = prev + "\u{0001}" + reading
    let arr = match core.bigrams.get(key) {
      Some(existing) => existing
      None => []
    }
    arr.push({ prev, reading, surface, count, last_tick })
    core.bigrams.set(key, arr)
    core.total_bigrams = core.total_bigrams + 1
    bi = bi + 1
  }
  let range_count = match history_read_count(data, pos) {
    Some(pair) => {
      pos = pair.1
      pair.0
    }
    None => return None
  }
  if range_count > data.length() {
    return None
  }
  let mut ri = 0
  while ri < range_count {
    let context = match history_read_string(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    let len = match history_read_count(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    let last_tick = match history_read_varint(data, pos) {
      Some(pair) => {
        pos = pair.1
        pair.0
      }
      None => return None
    }
    if len <= 0 {
      return None
    }
    core.ranges.set(context, { context, len, last_tick })
    ri = ri + 1
  }
  if pos != data.length() {
    return None
  }
  Some({ core: [core] })
}

///|
pub fn HistoryStore::decode_binary(data : Bytes) -> HistoryStore? {
  decode_binary(data)
}

///|
/// Replace this store's shared contents in place from an encoded blob. Every
/// copy/fork sharing the cell observes the restored history.
pub fn HistoryStore::load_binary(self : HistoryStore, data : Bytes) -> Bool {
  match decode_binary(data) {
    Some(decoded) => {
      self.core[0] = decoded.core[0]
      true
    }
    None => false
  }
}
