# Seeds

Curated starting inputs. libFuzzer is given these directories *after* `Corpus/`,
which makes them read-only: discoveries are written to the corpus and never
here.

Keep them separate from the corpus deliberately. `-merge=1` rewrites the
directory it minimizes, keeping the smallest set that preserves coverage — and a
specification vector whose coverage is reachable some other way is exactly what
it drops. These files were lost that way once already, when seeds and
discoveries shared a directory.

## Provenance

- `CBORDecode/rfc8949-*`, `CBORRoundTrip/rfc8949-*` — the example encodings from
  [RFC 8949 Appendix A](https://www.rfc-editor.org/rfc/rfc8949.html#appendix-A),
  one file per vector, named after the leading bytes of its hex encoding. They
  cover every major type, both indefinite-length forms, the three float widths,
  tags, and the simple values.
- `CBORDeepNesting/nested-indefinite-arrays` — 20,000 × `0x9f`, an
  indefinite-length array nested 20,000 deep. Generated, not curated, but worth
  protecting for the same reason: it is the input that makes the deep-nesting
  target productive from the first run, and one byte of input is one level of
  nesting.
- `CBORDeepMapKeys/many-deep-keys` — a short text seed that the target expands
  into a map with many distinct keys nested at least 17 levels deep. It exercises the
  key shape that once made map decoding quadratic.
- `CBORDecode/{unicode-distinct-keys,signed-zero-duplicate,cross-width-duplicate,nan-cross-width-duplicate}`
  and their `CBORRoundTrip` counterparts — byte-distinct Unicode keys and
  RFC 8949 float-key equivalence cases.
- `CBORDeepNesting/large-declared-{maps,arrays}` — 512 nested containers that
  each claim 1024 entries, then end abruptly. They exercise the shared
  reservation budget on a small input.
- `{CBORDecode,CBORRoundTrip,CBORCodable}/split-utf8-*` and `valid-utf8-chunks`
  — indefinite text strings whose chunk boundaries respectively split a UTF-8
  code point or fall between complete code points.
- `CBORCodable/recursive-arrays-129` — 129 nested one-element arrays followed by
  an empty array; the Codable recursion guard should reject it with an error.
- `CBORCodable/everything-sample` — `Everything.sample` from the unit tests,
  encoded by `CBOREncoder`. Random mutation never assembles a map with all of
  `Everything`'s keys, so without it the target only ever rejects input and its
  fixed-point check never runs. Regenerate it if `Everything` changes shape.
- `CBORCodable/everything-sample-byte-array` — the same value with `bytes` written
  as an array of integers rather than a byte string, the other form `[UInt8]`
  decodes from.

Adding more is just a matter of dropping files in.
