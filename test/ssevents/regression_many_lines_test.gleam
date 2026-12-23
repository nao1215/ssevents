//// A chunk with many lines overflowed the JavaScript stack: about 2,000
//// blank lines or 1,000 events were enough with the default limits.

import gleam/list
import gleam/string
import ssevents.{type Item, type SseError, EventItem}

const count = 100_000

fn push_all(input: BitArray) -> Result(List(Item), SseError) {
  let decoder = ssevents.new_decoder(ssevents.default_limits)
  case ssevents.push(decoder, input) {
    Ok(#(decoder, items)) -> Ok(list.append(items, ssevents.finish(decoder)))
    Error(error) -> Error(error)
  }
}

pub fn decode_many_blank_lines_test() -> Nil {
  let input = <<string.repeat("\n", count):utf8>>
  assert ssevents.decode(input, ssevents.default_limits) == Ok([])
}

pub fn decode_many_events_test() -> Nil {
  let input = <<string.repeat("data: x\n\n", count):utf8>>
  assert ssevents.decode(input, ssevents.default_limits)
    == Ok(list.repeat(EventItem(ssevents.new("x")), count))
}

pub fn push_many_blank_lines_in_one_chunk_test() -> Nil {
  let input = <<string.repeat("\n", count):utf8>>
  assert push_all(input) == Ok([])
}

pub fn push_many_events_in_one_chunk_test() -> Nil {
  let input = <<string.repeat("data: x\n\n", count):utf8>>
  assert push_all(input) == Ok(list.repeat(EventItem(ssevents.new("x")), count))
}
