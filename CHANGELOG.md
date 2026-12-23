# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/),
and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.19.1] - 2026-12-23

### Fixed

- `decode` and `push` crashed on JavaScript with a `RangeError` when one chunk held many lines, from about 2,000 blank lines or 1,000 short events with `default_limits`. They now read a chunk with any number of lines, as they already did on Erlang.

### Documentation

- The README and the `Limits` doc say how to read a stream from an LLM API, which puts a JSON object on each `data` line and can send lines over the default 8192 bytes: raise `max_line_bytes`, and `max_event_bytes` with it.

## [0.19.0] - 2026-12-02

### Fixed

- `encode` no longer splits a `data` line longer than 8000 bytes into lines of 2000 code points. A client joins `data` lines with LF, so the data it received had an LF at each split that the server never sent, and `decode(encode(new(x)))` did not return `x`. Each line of `data` is now one `data` line however long it is, so the data arrives unchanged; `decode` with `default_limits` returns `LineTooLong(8192)` for a line over 8186 bytes of data instead of changing it, and `max_line_bytes` can be raised to read it.

## [0.18.0] - 2026-11-23

### Changed

The decoder now follows "Interpreting an event stream" in the WHATWG HTML standard where it did not, and the builders refuse a value they used to change. Code that builds events, matches on `Item` or calls `finish` needs updating.

- `named`, `id` and `comment` return `Result(_, Nil)`. They return `Error(Nil)` for a value with CR or LF, and `id` also for one with NUL, instead of removing those characters. Removing them turned a value into a different one that the client then acted on: `id("1\n2")` became the id `12`, which may name another event, and `named("admin\n", _)` reached the `admin` listeners. This is the rule multipartkit already follows for names and filenames.
- An event at the end of the input without its closing blank line is dropped by `decode` and `finish`, as the standard and browsers drop it. It used to be returned. A stream cut off in the middle of an event no longer hands the caller an event the server had not finished.
- `Item` has a third variant, `ReconnectItem(id:, retry:)`. `decode` and `push` return it for a block with an `id` or a `retry` but no `data`, which a browser does not dispatch but still takes the last event id and the reconnection time from, and `finish` returns it for a `retry` read in an event the input ended before. Such blocks used to be dropped, so an `id` or `retry` sent on its own never reached `ReconnectState`. `update_reconnect` reads it, and `encode_items` writes it as a block without `data`, so a server can now send a `retry` without an event. Both leave out a field of a hand-built item that `id` or `retry` would refuse, so the item cannot add lines to the stream or put a line break into `last_event_id`.
- `finish` returns `List(Item)` instead of `Result(List(Item), SseError)`, because it can no longer fail.
- Bytes that are not UTF-8 are read as U+FFFD, one for each maximal invalid sequence, as the UTF-8 decoder of the WHATWG Encoding standard does. The `InvalidUtf8` variant is removed. One bad byte used to fail the whole stream.
- NUL is kept in `data`, in event names and in comments, on both decoding and building. The standard removes nothing from them; only an `id` with NUL is ignored, as before.

Before:

```gleam
let event = ssevents.named("job.done", "42") |> ssevents.id(job_id)
send(ssevents.encode(event))
let assert Ok(rest) = ssevents.finish(decoder)
```

After:

```gleam
case ssevents.named("job.done", "42") |> result.try(ssevents.id(_, job_id)) {
  Ok(event) -> send(ssevents.encode(event))
  Error(Nil) -> log("job id holds a line break")
}
let rest = ssevents.finish(decoder)
```

### Fixed

- `push` no longer counts the start of a byte order mark split across chunks as a line, so with `max_line_bytes` below 3 it no longer returns `LineTooLong` for a stream that `decode` accepts.
- `push` scanned the whole unfinished line again for each chunk. A 20_000-byte line fed one byte at a time took 9.0 s on JavaScript and 0.84 s on Erlang, and now takes 0.16 s and 0.37 s.

### Documentation

- The `Limits` doc says what each value below 1 does: every limit then rejects what it bounds, the same way for `decode` and `push`.
- doc/testing.md has a table of the rules of the standard and the tests that check each, and the mutation testing score is measured again on `src/ssevents.gleam`.

## [0.17.0] - 2026-11-23

### Changed

The public API is smaller: the 10 public modules become `ssevents`, and 151 public functions become 19. Code that used the old modules needs updating.

- `ssevents/event`, `encoder`, `decoder`, `error`, `limit`, `reconnect`, `heartbeat`, `validate` and `stream` are removed. `Event`, `Comment`, `Item`, `Limits`, `DecodeState`, `ReconnectState` and `SseError` are defined in `ssevents`, the re-export aliases are gone, and `EventItem` and `CommentItem` can be matched with one import.
- `decode(input, limits)` takes a `BitArray` and the limits. `decode_bytes`, `decode_with_limits` and `decode_bytes_with_limits` are removed. `new_decoder(limits)` replaces `new_decoder()` and `new_decoder_with_limits`.
- `Limits` is a plain record and `default_limits` is a constant: write `Limits(..ssevents.default_limits, max_event_bytes: 200_000)`. `limits()`, `default_limits()`, `new_limits`, `limit.new_checked`, `LimitConfigError`, `with_max_event_size`, the `max_*` getters, `max_event_size` and the `default_max_*` constants are removed. Limit values are no longer checked: 0 allows nothing of that kind except empty lines, and a negative value allows nothing.
- `with_strict_retry_cap` and `strict_retry_cap` are removed. A `retry` above `max_retry_value` is always ignored, and the `InvalidRetry` variant is removed with it.
- `encode` and `encode_items` return LF-terminated `String`s. `encode_bytes`, `encode_item`, `encode_item_bytes`, `encode_items_bytes`, `LineEnding`, `default_line_ending` and the three `*_with_line_ending` functions are removed. Use `encode_items([item])` for one item and `bit_array.from_string` for bytes.
- `retry` removes the field for a value below 0 instead of panicking, as it already did above 86_400_000. `retry_clamp` is removed.
- `named(name, data)` is the only way to set the event name. The `event` and `data` setters, `message`, `from_parts` and `event_item` are removed; wrap an event with `EventItem(event)`.
- The `*_checked` builders, `EventError`, `validate_event_name`, `validate_id`, `validate_retry` and `max_data_bytes` are removed. `named`, `id` and `comment` remove CR, LF and NUL, as before.
- `comment(text)` still returns an `Item`, and `comment_text(comment)` replaces `comment_text_of`. `heartbeat` and `heartbeat_text` are removed: write `comment("heartbeat")`.
- `is_event`, `is_comment`, `event_of_item`, `comment_text_of_item`, `events_of` and `comment_texts_of` are removed; match on `EventItem` and `CommentItem`.
- `ReconnectState` is a record with `last_event_id` and `retry` fields. `new_reconnect_state`, `last_event_id`, `retry_interval` and `last_event_id_header` are removed; start from `ReconnectState(last_event_id: None, retry: None)`.
- The `Iterator` type and its functions (`empty_iterator`, `iterator_from_list`, `iterator_to_list`, `iterator_next`, `encode_stream`, `decode_stream`, `decode_stream_with_limits`) are removed. Feed chunks to `push` and `finish`.
- `package_name`, `default_content_type` and the `InvalidField`, `UnexpectedEnd` and `UnsupportedFeature` variants, which nothing returned, are removed. `content_type()` stays.

Before:

```gleam
import ssevents
import ssevents/event.{EventItem}

let body =
  [
    ssevents.heartbeat(),
    ssevents.new("hi")
      |> ssevents.event("greet")
      |> ssevents.retry_clamp(ms)
      |> ssevents.event_item,
  ]
  |> ssevents.encode_items_bytes
let limits = ssevents.default_limits() |> ssevents.with_max_event_size(200_000)
let assert Ok([_, EventItem(event)]) =
  ssevents.decode_bytes_with_limits(body, limits: limits)
```

After:

```gleam
import ssevents.{EventItem}

let body =
  ssevents.encode_items([
    ssevents.comment("heartbeat"),
    ssevents.named("greet", "hi") |> ssevents.retry(ms) |> EventItem,
  ])
let limits =
  ssevents.Limits(..ssevents.default_limits, max_event_bytes: 200_000)
let assert Ok([_, EventItem(event)]) = ssevents.decode(<<body:utf8>>, limits)
```

### Fixed

- `encode` splits a long `data` line every 2000 code points. It counted graphemes, so data made of emoji with joiners or of combining marks gave a line over 8192 bytes, which `decode` with the default limits rejected with `LineTooLong(8192)`.
- On JavaScript, `decode` and `push` dropped a U+FEFF at the start of a line or of a field value, so `"\u{FEFF}data: b"` was read as a `data` field and `"data:\u{FEFF}x"` gave `"x"`. Erlang kept the character. Both targets now keep it.
- A NUL in an `event:` field no longer fails the whole stream with `InvalidField("event")`. It is removed from the name, as `named` does.
- `push` returns an event whose blank line ends with a CR at the end of a chunk. It used to wait for the next chunk to see whether an LF followed, so a server that ends events with CR CR had each one delivered a chunk late.
- An empty `event:` field, and `named("", data)`, give an event without a name, which a browser hands to its `message` listeners. `name_of` used to return `Some("")`.
- `update_reconnect` sets `last_event_id` to `None` for an event with an empty `id`, as a browser then sends no `Last-Event-ID`. It used to keep `Some("")`.

## [0.16.0] - 2026-11-19

### Fixed

- The incremental decoder (`push`) no longer counts a CR at the end of a chunk towards `max_line_bytes`. A line of exactly `max_line_bytes` bytes ending in CR or CRLF was rejected with `LineTooLong` when a chunk ended right after the CR, while `decode` and other chunkings accepted it.

### Changed

- GitHub Releases now attach the Hex package tarball, `checksums.txt`, a keyless cosign signature bundle for it and build provenance (`*.intoto.jsonl`). See "Verifying releases" in the README.

## [0.15.0] - 2026-09-11

### Changed

- The minimum Gleam version is now 1.14.0 (was 1.15.0). 1.14.0 builds and tests the package unchanged on both targets, and `gleam_stdlib` 1.0 already requires it. CI tests that floor alongside the latest Gleam 1.x.

### Fixed

- **`ssevents/event`**: `new`, `data` and `from_parts` now rewrite a lone CR in `data` to LF, as they already did for CRLF, instead of dropping it. WHATWG SSE treats CR as a line terminator, so dropping it joined two lines: `data_of(new("a\rb"))` was `"ab"` and is now `"a\nb"`, the wire is `data: a` / `data: b` instead of `data: ab`, and `decode(encode(new(" 0Az~\n\r\r\n")))` no longer loses one of its three line breaks. For data without NUL and with lines of at most 2000 code points, `decode(encode(new(x)))` returns `x` with every CR, LF and CRLF written as LF. (#100, #102)
- **`ssevents/encoder`**: on the JavaScript target, a `data` value starting with U+FEFF lost that character in the encoded wire (`encode(new("\u{FEFF}x"))` gave `"data: x\n\n"`, while Erlang kept it). The encoder's own newline pass, which decoded the value back from bytes, was redundant once `event` normalises line breaks, and is removed.

## [0.14.0] - 2026-05-21

### Changed

- **Breaking — `ssevents/decoder`**: `retry:` values whose integer form exceeds `limit.default_max_retry_value` (24 h in ms) no longer fail the whole stream with `Error(InvalidRetry(_))`. The decoder now silently drops the offending field to `None` and the surrounding event still dispatches — symmetric with the encoder's `retry_clamp/2` and matching WHATWG SSE's lenient parser thesis. A single hostile `retry: 99999999999999` can no longer knock out the rest of the stream. Callers that need to detect such overruns explicitly can opt back into the strict posture via `ssevents.with_strict_retry_cap(limits, True)`. (#95)

### Added

- **`ssevents` / `ssevents/limit`**: `with_strict_retry_cap/2` and `strict_retry_cap/1`. Opt back into the pre-0.14 strict posture where `retry:` values above `max_retry_value` fail the whole decode. The default stays lenient. (#95)
- **`ssevents` / `ssevents/limit`**: `with_max_event_size/2` and `max_event_size/1`. Raise the decoder's per-event byte cap so caller-trusted oversize events round-trip through `decode_with_limits` instead of failing the whole stream with `Error(EventTooLarge(65_536))`; the default `decode/1` keeps the 65_536-byte safety net. (#96)

## [0.13.0] - 2026-05-18

### Documentation

- README's `retry_clamp/2` paragraph now states both silent transformations: negative values are rounded up to `0`, **and** values above the 24 h cap (`limit.default_max_retry_value`) are silently dropped to `None`. The function docstring already documented the upper-bound drop; the README only mentioned the negative-side clamp, so a caller reading just the README who forwarded truly noisy input would silently emit events without any `retry:` line on the wire. (#92)

## [0.12.0] - 2026-05-11

### Fixed

- **`ssevents/decoder`**: a block containing only a `retry:` field no
  longer dispatches a phantom event. Per WHATWG §9.2.6 a dispatched
  `MessageEvent` requires at least one `data:` line in the block —
  earlier versions treated `id` / `event` / `retry` as enough to
  trigger dispatch, producing an empty `data:""` event the wire never
  promised. Fields outside dispatch (notably `retry:` updates) are
  still applied to the connection's reconnect time. (#87)
- **`ssevents/encoder`**: `data` values longer than ~8184 bytes on a
  single line previously emitted a `data: …` line the default
  decoder rejected with `LineTooLong(8192)`, breaking
  `decode(encode(e))`. Long values are now chunked into multiple
  `data:` lines (≤ 2000 codepoints each), trading byte-perfect
  round-trip for parseability — the WHATWG dispatch rule joins
  `data:` lines with LF, so callers needing byte-identical fidelity
  should base64-encode payloads above this threshold. (#88)
- **`ssevents/event`**: `from_parts` now panics on a negative `retry`
  the same way `retry/2` does, instead of silently dropping the
  value. The previous silent-drop posture was inconsistent with the
  setter and gave callers no signal that their input was rejected.
  Callers handling untrusted reconnect times should pre-clamp via
  `retry_clamp/2` or use the planned `from_parts_*` checked builders.
  (#89)

## [0.11.0] - 2026-05-10

### Documentation

- README's `### Encode one event` quick-start now flags
  `ssevents.retry/2`'s panic-on-negative behaviour and points at
  `retry_clamp/2` for callers piping untrusted input. The same
  callout cross-references `event_checked` / `id_checked` /
  `named_checked` / `comment_checked` (added below) so consumers
  know about the strict variants for the CR / LF / NUL strip
  case as well. Closes the discoverability gap from #80 — the
  panic was already documented in the function's docstring, but
  a user dropping in `retry(req.body.user_provided_ms)` had to
  go to source to find it. (#80)

### Added

- **`ssevents/event`**: `event_checked` / `id_checked` /
  `named_checked` / `comment_checked` are the typed-error
  counterparts of the existing `event` / `id` / `named` /
  `comment` constructors. The non-strict variants silently strip
  CR / LF / NUL bytes from the values that flow into SSE field
  lines (so `named("\n", _)` produces `name = ""`, and
  `id(_, "ab\u{0000}cd")` produces `id = "abcd"` — a *different
  valid id* that can silently match the wrong subscription
  channel on Last-Event-ID resume). The strict variants surface
  bad input as
  `Error(NameContainsControlBytes(value:))` /
  `Error(IdContainsControlBytes(value:))` /
  `Error(CommentContainsControlBytes(value:))` so callers
  passing user-typed or upstream data can render an actionable
  error rather than producing the wrong wire silently. Add the
  matching `EventError` type (re-exported from the top-level
  `ssevents` module) and a `comment_item_of/1` helper that wraps
  an already-validated `Comment` into an `Item`. The existing
  non-strict variants keep their void return for backward
  compatibility, with doc-comments updated to point at the strict
  counterparts. (#81)
- Property-based tests using
  [metamon](https://github.com/nao1215/metamon) covering the
  encoder → decoder round-trip and the `ssevents/event`
  constructors / accessors. Lives in
  `test/ssevents_metamon_test.gleam`. Highlights: `event.new` /
  `named` / `id` / `data` / `retry_clamp` accessors round-trip;
  `retry_clamp` rounds negative values up to zero and is the
  identity on non-negative values; encode-then-decode preserves
  data, name, id, and retry on a single event; `encode_items`
  preserves item count through the round-trip; comments round-trip
  through `is_comment`; `is_event` and `is_comment` are mutually
  exclusive; encoded events end with the blank-line terminator
  (`\n\n`); the encoded wire contains the literal `data: <body>`
  field for non-empty data. The round-trip generators use
  `no_edges` so the CR / LF strip behaviour stays out of the
  unambiguous shape.

## [0.10.0] - 2026-05-09

### Added
- **Item-level accessors on the top-level `ssevents` facade** so
  callers that decode an SSE stream can pattern-match (or filter)
  results without reaching into `ssevents/event` for the
  `EventItem` / `CommentItem` constructors. Gleam's type aliases do
  not re-export variant constructors, which forced every `decode`
  caller to add a second `import ssevents/event.{...}`. The new
  accessors solve this without breaking the type-alias re-export
  contract:
    - `ssevents.is_event(item)` / `ssevents.is_comment(item)` —
      shape predicates.
    - `ssevents.event_of_item(item) -> Option(Event)` — extract the
      event payload, `None` for comments.
    - `ssevents.comment_text_of_item(item) -> Option(String)` —
      mirror for the comment side.
    - `ssevents.events_of(items)` /
      `ssevents.comment_texts_of(items)` — list-level filter helpers
      for the common "I just want the events" pattern.
  (#77)

## [0.9.0] - 2026-05-08

### Fixed
- **`ssevents.retry/2` and `ssevents/event.retry/2` now panic on
  negative `milliseconds`** with
  `"ssevents.retry: milliseconds must be >= 0 (got <n>); the SSE spec
  mandates a non-negative reconnection time."`. Previously the builder
  silently dropped negative values to `None` (the round-trip
  sanitisation added in #60), which left callers unaware they had
  passed an out-of-spec value. WHATWG SSE §9.2.6 only recognises a
  retry value whose textual form "consists of only ASCII digits", so a
  negative value would either be dropped by spec-compliant clients (the
  leading `-` breaks the digits-only check) or interpreted as `0` and
  trigger a tight reconnect loop against the server. (#73)

### Added
- **`ssevents.retry_clamp/2` (and `ssevents/event.retry_clamp/2`)** is
  the lenient sibling of `retry/2`: it clamps `milliseconds < 0` to
  `0` instead of panicking. Use it when forwarding a value computed
  from possibly-noisy input (CLI flag, deserialised config) and the
  caller would rather "publish a spec-valid retry" than crash. All
  other behaviour matches `retry/2`, including the `> max_retry`
  silent drop to `None` for round-trip with the default decoder. (#73)

### Documentation
- **`encoder.encode/1` doc string** now states the determinism
  invariant explicitly: the encoded bytes depend only on the *value*
  of the `Event`, not on the builder call sequence used to construct
  it. The same property holds across the BEAM and JavaScript targets,
  so caches, signatures, and content-addressable storage on the wire
  are stable across runtimes. (#72)

### Tests
- New `test/ssevents/encode_determinism_test.gleam` pins the
  builder-call-order invariance with ten deterministic cases covering
  every interleaving of the four optional setters
  (`event` / `id` / `retry` / `data`), `from_parts/4` vs builder
  parity, multiline `data`, idempotent setters, and last-write-wins
  semantics. metamon is not a dev-dep so the property is exercised
  exhaustively over a hand-picked permutation space rather than via
  `forall_morph`. (#72)

## [0.8.0] - 2026-05-07

### Changed (BREAKING)
- **`Comment` is now an opaque type** in `ssevents/event` and the
  `Item` variant is renamed `Comment(String)` → `CommentItem(Comment)`.
  Construct a `Comment` via the new smart constructor
  `event.comment(text: String) -> Comment`, which strips CR / LF /
  NUL at construction (the same posture taken for `event_name` and
  `id` — comments cannot be multi-line per WHATWG SSE §9.2.6, so
  unlike `data` no LF is preserved). Inspect with
  `event.comment_text_of(c) -> String`. The convenience
  `event.comment_item(text)` wraps the two-step
  `CommentItem(comment(text))`.

  Why: WHATWG SSE §9.2.6 has no notion of a multi-line comment, so
  any embedded line break in a `Comment` value would fan out to
  multiple `:` lines on the wire and the decoder would surface them
  as separate `Comment` items — breaking
  `decode(encode([CommentItem(c)])) == [CommentItem(c)]`. Closing
  the round-trip law at construction is the same fix shape as #67
  for `Event.data`. The `encode_item` / `decode` paths now rely on
  the construction-time invariant; the encoder no longer needs the
  `strip_line_breaks` workaround that #61 introduced.

  Migration:
  - `event.Comment(text)` constructor → `event.comment(text)` (or
    `event.comment_item(text)` if you immediately want an `Item`).
  - Pattern match `event.Comment(text)` → `event.CommentItem(c)`
    plus `let text = event.comment_text_of(c)`.

  The facade helper `ssevents.comment(text)` is unchanged on the
  surface — it still returns an `Item`, matching the previous
  behaviour. Built-in examples (`quick_start`, `streaming_consume`)
  and tests are updated. (#68)

### Fixed
- **`event.new`, `event.from_parts`, and `event.data` now sanitise
  the `data` value at construction**: CR (U+000D) and NUL (U+0000)
  are stripped, and a CRLF grapheme is normalised to a single LF.
  LF is preserved as a logical line separator (the encoder splits
  on LF to emit multi-line `data:` blocks; the decoder rejoins them
  with LF). Previously the in-memory `data` carried whatever bytes
  the caller passed, but the encoder ran them through
  `normalise_newlines` on the way to the wire — so an `Event` with
  `data = "a\r\nb"` round-tripped to an `Event` with `data = "a\nb"`,
  violating the round-trip guarantee documented in
  `event.gleam`'s top comment. Construction now matches the wire
  shape, closing the round-trip law for any caller-built `Event`.
  Matches the `sanitize_field_value` posture already used for
  `event_name` and `id` (silent strip, not a `Result`-returning
  builder). The `encode_normalises_lone_cr_between_lf_pair_test`
  regression test from #58 stays in place but now relies on the
  construction-time sanitiser to keep CR off the wire. (#67)

## [0.7.0] - 2026-05-06

### Fixed

- **encoder**: `normalise_newlines` now rewrites every CRLF / lone CR
  to LF in a single byte-level pass. The previous two-pass
  `string.replace` shape could leak a lone CR into the wire on the
  BEAM for inputs whose `\r\n` neighbours another `\r` — e.g.
  `" 0Az~\n\r\r\n"` produced wire bytes containing a literal `CR`
  inside a `data:` line, breaking `decode(encode(event))`
  round-tripping. The single-pass walker is also robust against
  whatever the underlying `string.replace` does on each target. (#58)
- **decoder**: `trim_optional_leading_space` (used for the optional
  U+0020 SPACE after the field colon) now drops a single UTF-8
  code point rather than calling `string.drop_start(.., up_to: 1)`.
  The latter operates on grapheme clusters, so when the byte after
  the space was a combining mark such as U+1B00 BALINESE SIGN ULU
  RICEM or U+0301 COMBINING ACUTE ACCENT, the whole `space + mark`
  cluster was deleted and the mark was silently lost on decode.
  The fix uses `string.to_utf_codepoints` so it is grapheme-cluster-
  agnostic and also BOM-safe on JavaScript (where round-tripping
  through `bit_array.to_string` would have stripped a leading
  U+FEFF). The fix applies to `event:`, `id:`, and comment lines
  (which share the helper). (#59)
- **event**: `event.retry/2` and `event.from_parts(retry: Some(_))`
  now silently coerce out-of-range retry values to `None` at
  construction. Previously a negative `Some(n)` survived into the
  wire output but was dropped by §9.2.6's ASCII-digits rule on
  decode, and a value above `limit.default_max_retry_value`
  (24 hours in milliseconds) hard-failed the default decoder with
  `InvalidRetry`. `decode(encode(event))` now round-trips for any
  caller-built `Event` — matching the silent-sanitisation posture
  already used for CR / LF / NUL inside `event:` and `id:` (#39). (#60)
- **encoder**: `encode_item(Comment(text))` now strips CR / LF from
  `text` before emitting the wire `:` line. Previously any embedded
  line break fanned the comment out to one `:` line per fragment
  (`Comment("a\nb")` → `: a\n: b\n`), and `decoder.decode` surfaced
  the result as N separate `Comment` values, breaking the round-
  trip law `decode(encode(item)) == [item]`. WHATWG SSE §9.2.6 has
  no notion of a multi-line comment, so silently sanitising matches
  the same posture taken for `event:` / `id:` in #39. (#61)

## [0.6.0] - 2026-05-04

### Documentation

- **examples**: Add a Wisp wiring snippet under
  "Wiring SSE bytes into a web framework" in `examples/README.md`.
  Shows the four required SSE response headers plus
  `ssevents.encode_items_bytes` flowing into a `wisp.bit_array_response`,
  with a closing paragraph pointing at per-event encoding for
  long-lived chunked streams and noting that the same shape applies
  to Mist. The snippet stays as documentation rather than a runnable
  example so the package keeps zero framework dependencies. (#55)

## [0.5.0] - 2026-04-30

### Added

- **tests**: cross-target parity and chunk-boundary tests under
  `test/ssevents/parity_test.gleam`, covering encode/decode round-trip
  parity, parameterised chunk-size parity, every-split-position parity,
  line-ending (Lf/Crlf) parity, and encode/concat parity over a curated
  15-item corpus that exercises empty data, multi-line data, named
  events, retry boundaries, multi-byte UTF-8, and a 300-byte payload.
  The new file is target-agnostic Gleam, so it runs on both
  `--target erlang` and `--target javascript` via the existing test
  recipes. Each test function is tagged with the documented invariant
  (I1–I8) it asserts so future contributors know what must stay
  stable. (#47)
- **examples**: three runnable Gleam projects under `examples/`
  (`quick_start`, `streaming_consume`, `server_emit`), each depending
  on `ssevents` via a path dependency. They show the encode/decode
  round-trip path, incremental decoding with reconnect-metadata
  tracking, and producing the `BitArray` chunk sequence an HTTP server
  would write to a `text/event-stream` response. (#46)
- **docs**: `examples/README.md` documents the required HTTP response
  headers (`Content-Type`, `Cache-Control: no-cache, no-transform`,
  `Connection: keep-alive`, `X-Accel-Buffering: no`), browser-side
  `EventSource` usage, framework wiring (Mist, Wisp), `gleam/yielder`
  interop, proxy buffering / compression / caching caveats, and
  `Last-Event-ID` resume semantics. The top-level README now points
  to it. (#46)
- **ci**: a new `examples` job in `.github/workflows/ci.yml` runs
  `just examples` on every push, building and running each example
  with `--warnings-as-errors` so they stay compile-checked across
  changes to the core API. (#46)

## [0.4.0] - 2026-04-30

### Added

- **limit**: `limit.new_checked(...)` returns
  `Result(Limits, LimitConfigError)` instead of panicking on a
  non-positive value, and the new `LimitConfigError.NonPositiveLimit(field:, given:)`
  variant lets callers route configuration failures through their
  normal result chain. Use this when limit values come from
  application config, environment variables, or framework settings;
  the panicking `limit.new` remains the right tool for hard-coded
  programmer-trusted constants. (#49)
- **validate**: `validate.max_data_bytes_checked(...)` returns
  `Result(Result(event.Event, SseError), LimitConfigError)`, splitting
  argument-validation failures (outer `Error`, configuration-shaped)
  from event-validation failures (inner `Result`, the existing
  `EventTooLarge` path). Use this when the size cap is sourced from
  dynamic input. (#49)

## [0.3.0] - 2026-04-30

### Fixed

- **Construction: `event` and `id` values are now sanitised on the way
  in** — CR (U+000D), LF (U+000A), and NUL (U+0000) are silently
  stripped from the value passed to `from_parts`, `event/2`, and
  `id/2`. The encoder previously emitted those bytes verbatim,
  producing wire that the decoder either silently corrupted (LF
  splits the field across two lines, the post-LF tail is parsed as
  an unrelated unknown field) or rejected (NUL in id triggered the
  field-validation path before this release introduced silent-ignore).
  After this fix `decode(encode(x))` round-trips for any caller-built
  `Event`, matching the posture `multipartkit/form` already takes for
  header values. (#39)
- **Decoder: lone CR (U+000D) is now accepted as a line separator** per
  WHATWG SSE §9.2.5, alongside CRLF and lone LF. A stream like
  `data: a\rdata: b\r\r` now decodes the same as the LF-terminated
  shape (one event with data `"a\nb"`). The incremental decoder still
  waits when a buffer ends with CR (could become CRLF on the next
  push), but `finish` on a buffer ending in CR is no longer an
  `Error(UnexpectedEnd)` — the trailing CR is treated as a lone-CR
  terminator since no more bytes are coming. (#38)
- **Decoder: `retry` field that isn't all ASCII digits is now silently
  ignored** per WHATWG SSE §9.2.6, instead of failing the whole decode
  with `Error(InvalidRetry(value))`. Affects `12.5` (decimal),
  `-100` (negative — `-` isn't an ASCII digit), the empty string, and
  any value containing letters or punctuation. The surrounding event
  still dispatches from its other fields. The custom `max_retry_value`
  safety bound (a per-decoder DoS limit, not a spec rule) continues
  to be a hard `Error(InvalidRetry(value))`. **Behavioural change**:
  `decode("retry: nope\n\n")` previously returned
  `Error(InvalidRetry("nope"))`; it now returns `Ok([])` (event has
  no `data:` so nothing to dispatch). (#37)
- **Decoder: `id` field with U+0000 NUL is now silently ignored** per
  WHATWG SSE §9.2.6, instead of failing the entire decode with
  `Error(InvalidField("id"))`. The directive in the spec is to drop
  the *field*, not to fail the *event* — a producer cannot signal
  "ignore the entire event you were assembling" via a malformed id.
  An event with a NUL-tainted id and a valid `data:` line now
  dispatches with the data intact and `id_of(_) == None`. (#36)
- **Decoder: leading UTF-8 BOM (U+FEFF) is now stripped** before
  parsing, per WHATWG SSE §9.2.5. Previously a stream that began
  with the three-byte BOM (`EF BB BF`) — common from UTF-8 emitters
  like `iconv -t UTF-8` and hand-edited fixtures — failed to parse
  the first event. The check runs once per `DecodeState` (tracked
  via a new `bom_handled` flag) and correctly handles the
  incremental decoder when the BOM is split across `push` calls. (#35)

## [0.2.0] - 2026-04-29

### Added

- `ssevents.error_to_string` re-exports `error.to_string` on the facade,
  so user code that needs to format an `SseError` no longer has to
  reach into the `ssevents/error` submodule.
- Initial Gleam project scaffold with package metadata, CI workflows,
  release automation, `just` tasks, mise toolchain pinning, and
  baseline source/test layout.
- Core SSE implementation:
  `ssevents/event`, `encoder`, `decoder`, `stream`, `reconnect`,
  `validate`, `heartbeat`, `error`, and `limit`.
- Full-body and incremental decoding with LF / CRLF support, unknown
  field ignore semantics, EOF final-event dispatch, and explicit limit
  enforcement.
- Deterministic encoding for events, comments, and item sequences on
  both Erlang and JavaScript targets.
- Reconnect helpers for `Last-Event-ID` and retry metadata.
- Cross-target test coverage for roundtrip behavior, partial chunks,
  UTF-8 chunk boundaries, retry parsing, comments, and limit
  violations.

### Changed

- `error.to_string` for `InvalidRetry` now states the constraint
  ("must be a non-negative integer") so the message is actionable
  without consulting the SSE spec.

- `reconnect.update` now uses `option.or` for the
  "prefer-new-fall-back-to-old" merge of `last_event_id` / `retry`,
  replacing the explicit `case` ladders with a single idiomatic
  expression.

- Decoder field splitting now propagates `Error(InvalidUtf8)` instead of
  silently substituting an empty string when a `BitArray` → `String`
  decode fails. The previous `unsafe_text` helper has been removed; the
  in-practice path through `decode_line` continues to reject invalid
  UTF-8 upstream, so observable behavior is unchanged for valid inputs.

- `validate.validate_event_name` and `validate.validate_id` now share a
  single `validate_no_forbidden_bytes` helper. No behavior change;
  removes the duplicated body so adding a new validated field is a
  one-liner.

- `stream.pull_decoded` is split into focused private helpers
  (`step_decoded`, `advance_decoder`, `handle_push`, `handle_finish`,
  `terminal_error`). Concerns (pending emission, chunk pulling,
  decoder-result translation, error termination) are now layered
  instead of interleaved; the original six levels of nested `case`
  collapse to two.

- **Breaking:** the facade-level `Event` accessor is renamed
  `ssevents.event_name` → `ssevents.name_of` so the four event
  accessors share the `*_of` suffix already used by `data_of`,
  `id_of`, and `retry_of`. Callers that read the event name through
  the facade need to update the call site.

- `decoder.apply_field_parts` no longer hand-rolls four near-identical
  branches for `data` / `event` / `id` / `retry`. The three
  validated-then-set fields share a new `apply_validated_field` helper
  that takes the validation `Result` plus a setter closure; `data`
  keeps its dedicated `apply_data_field` because it has its own
  `TooManyDataLines` limit check. Adding a new validated field now
  costs one entry in the `case`, not a copy-pasted block.

- The monolithic `test/ssevents_test.gleam` is split into
  module-aligned files under `test/ssevents/`: `event_test`,
  `encoder_test`, `decoder_test`, `stream_test`, `reconnect_test`,
  `validate_test`, and `error_test`. The top-level
  `test/ssevents_test.gleam` keeps the gleeunit `main` entry, the
  package-name smoke check, the cross-cutting encode/decode roundtrip,
  and the facade-vs-submodule `error_to_string` parity check. Total
  test count is preserved (40 tests, both Erlang and JavaScript
  targets).

### Performance

- `decoder.ends_with_cr` is now O(1): it slices the last byte of the
  buffered chunk instead of reversing the whole buffer just to look at
  the final byte. Removes a per-`push` cost that scaled with the
  configured `max_event_bytes`.

### Documentation

- Document the release process in the README so the `gleam.toml`
  version, the `[Unreleased]` → `[X.Y.Z] - YYYY-MM-DD` rename, and the
  `vX.Y.Z` tag that drives `release.yml` stay in sync.

- The `ssevents` facade module is now declared the canonical public
  surface in its top-of-file doc comment; submodules are an
  implementation detail and may be reorganized between releases. The
  README's "Decode a full body" example switches from
  `ssevents/error.to_string` to the new facade-level
  `ssevents.error_to_string` to match.
