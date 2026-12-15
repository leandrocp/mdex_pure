# MDExPure

A port of the Rust [comrak](https://crates.io/crates/comrak) Markdown parser and renderers to Elixir, without NIFs, for [MDEx](https://hex.pm/packages/mdex). It has the functions, options and node structs of `MDExNative.Comrak`, so MDEx can use either package:

```elixir
config :mdex, parser: MDExPure
```

## Status

mdex_pure is not on Hex yet. `main` ports comrak 1.4.0 as MDEx uses it:

- CommonMark and every comrak extension, with the `parse:`, `render:` and `extension:` options MDEx passes, including the `tagfilter` that `mdex_native` keeps and the image and link URL rewriters.
- `parse_document/2`, the HTML renderer (`markdown_to_html/2`, `document_to_html/2`), the CommonMark XML renderer (`markdown_to_xml/2`, `document_to_xml/2`), the CommonMark renderer (`document_to_commonmark/2`), `anchorize/1` and `dangerous_url?/1`.
- Option validation with [NimbleOptions](https://hex.pm/packages/nimble_options): `MDExPure.Options` is built from `priv/options.exs`, MDEx's options contract, and an unknown option or a value of the wrong type returns `{:error, %NimbleOptions.ValidationError{}}`.
- Every example comrak runs in its CI passes, so `test/fixtures/known_failures.exs` is empty. The Lynx laws live in `laws/` and the fuzz target in `fuzz/`, each its own Mix project.

The first version leaves out syntax highlighting and sanitizing on purpose; both come later. Until then `syntax_highlight:` is validated and ignored, `safe_html/2` raises `MDExPure.NotImplementedError`, and `markdown_to_html/2` and `document_to_html/2` return `{:error, %MDExPure.NotImplementedError{}}` when `sanitize:` is set, so they never return unsanitized HTML in its place.

The `budget:` limits are not ported yet either: a limit other than `0` or `nil` returns `{:error, %MDExPure.NotImplementedError{option: :budget}}`.

## Tests

`mix test` checks mdex_pure against comrak 1.4.0:

- `test/spec_test.exs` renders the 2,281 examples comrak runs in its own CI (the CommonMark and GFM specs, cmark-gfm's extension, regression and smart punctuation tests, and the examples on comrak's `docs/` pages) and compares the HTML, and writes each example as CommonMark under two sets of options and compares it with `mdex_native`'s.
- `test/differential_test.exs` parses the same examples and compares the document with the one `mdex_native` 0.3.8 builds.
- `test/reference_test.exs` checks the examples themselves: `mdex_native` must render each one to the HTML comrak expects.

- `test/property_test.exs` builds random documents with StreamData, under random combinations of the options above, and compares the HTML, the XML, the CommonMark and the document with `mdex_native`'s. One property renders random raw HTML under `phoenix_heex` and compares the escaped braces with lol_html's.
- `test/unicode_test.exs` checks the Unicode tables against `mdex_native`: which characters are punctuation next to `*` and `_`, which are CJK for `cjk_friendly_emphasis`, how link labels fold case, what `anchorize/1` returns, and the title a callout gets from its type. `mix test --include exhaustive` checks them for every code point, which takes three minutes.
- `test/differential_test.exs` has one more test behind `--include exhaustive`, which takes 50 seconds: tables at comrak's limits of 65,535 cells in a row and 500,000 cells made up for short rows.
- `test/scaling_test.exs` renders 224 inputs that make a naive Markdown parser or renderer quadratic, at two sizes, to HTML, to XML and to CommonMark, and fails when doubling the input more than 2.6 times the BEAM reductions.
- `test/options_test.exs` runs every entry of `cases` in `priv/options.exs`, checks that every function returns the same result for a `%MDExPure.Options{}` as for the options it was built from and that `NimbleOptions.validate/2` is never called for valid options or a struct, and has a StreamData property that `MDExPure.Options.validate/1` returns what `NimbleOptions.validate/2` alone returns over `MDExPure.Options.schema/0`.
- `fuzz/` is a coverage-guided fuzz target against `mdex_native`, in its own Mix project. See [fuzz/README.md](fuzz/README.md).

`test/fixtures/known_failures.exs` lists the examples mdex_pure does not pass yet. An example that starts passing fails its test until it is removed from the list. `MIX_ENV=test mix mdex_pure.known_failures` rewrites the list from the examples that fail now; the diff must only remove examples.

The dev chores are [mise](https://mise.jdx.dev) tasks in `mise.toml`; `mise tasks` lists them. `mise run vendor-fixtures PATH_TO_COMRAK_CHECKOUT` copies the example files from a comrak checkout at a release tag, with the submodules `vendor/commonmark-spec` and `vendor/cmark-gfm` initialized, and makes the edits to the GFM files that comrak's `script/cibuild` makes.

## Laws

`laws/` proves properties of mdex_pure's functions for every input with Lynx and Lean 4, in its own Mix project. See [laws/README.md](laws/README.md).

## Data

`priv/entities.tsv` holds the named character references of the HTML Standard, from https://html.spec.whatwg.org/entities.json (CC BY 4.0), as `entity<TAB>code points`. `MDExPure.Entity` compiles it into function clauses.

`priv/emoji_shortcodes.tsv` holds the 1,913 shortcodes of the [emojis](https://crates.io/crates/emojis) crate 0.9.0 ((MIT OR Apache-2.0) AND Unicode-3.0), which is where comrak looks up `:rocket:`, as `shortcode<TAB>emoji`. `MDExPure.Parser.Shortcodes` compiles it into a map. `mise run vendor-emojis 0.9.0` writes it from the crate's `src/gen/mod.rs`; the version is the one of `emojis` in comrak's `Cargo.lock`.

`priv/unicode/` holds eight tables: seven of the Unicode Character Database ([Unicode License v3](https://www.unicode.org/license.txt)), and one of the unicode-width crate (MIT OR Apache-2.0), which `MDExPure.Unicode` compiles in. comrak takes them from three crates and from the Rust standard library, which embed different Unicode versions, so mdex_pure does not use the tables of the Elixir and OTP release it runs on:

- `punctuation.txt`: the general categories P and S of Unicode 17.0.0, as in finl_unicode 1.4.0.
- `anchor.txt`: the general categories L, M, N and Pc of Unicode 17.0.0, as in finl_unicode 1.4.0. They are the characters a heading id keeps.
- `case_folding.txt`: full case folding of Unicode 16.0.0, as in caseless 0.2.2.
- `lowercase.txt`, `cased.txt` and `case_ignorable.txt`: the lowercase mappings and the properties Cased and Case_Ignorable of Unicode 18.0.0, as in `str::to_lowercase` of the Rust standard library that compiled mdex_native 0.3.7. A heading id is the lowercased heading, and `Σ` lowercases to `ς` after a cased letter that no cased letter follows.
- `uppercase.txt`: the uppercase mappings of Unicode 18.0.0, as in `char::to_uppercase` of the same Rust standard library. The title of a callout without one is its type with the first character in uppercase, and `ß` becomes `SS`.
- `width.txt`: the columns of every character that does not take one, as `UnicodeWidthChar::width` of unicode-width 0.2.3 (Unicode 18.0.0) returns them, with 0 for a control character. A grid table counts its columns with them. `mise run vendor-unicode-width 0.2.3` writes it from the crate's `src/gen/tables.rs` and `src/gen/lookup.rs`; the version is the one of `unicode-width` in comrak's `Cargo.lock`.

`mise run vendor-unicode 17.0.0 16.0.0 18.0.0` writes them. When comrak changes its crates, read the versions in comrak's `Cargo.lock` at the release mdex_pure matches: the first is the Unicode version of finl_unicode (its table is `src/data/characters.rs`), the second is `UNICODE_VERSION` in caseless's `src/case_folding_data.rs`. The third is `char::UNICODE_VERSION` of the Rust toolchain that compiled the mdex_native release in `mix.exs`. `mix test --include exhaustive` then compares the tables with `mdex_native` for every code point, and it names the code points a wrong version gets wrong.

## License

Copyright 2026 Leandro Pereira. mdex_pure is licensed under the Apache License, Version 2.0: see [LICENSE.md](LICENSE.md).
