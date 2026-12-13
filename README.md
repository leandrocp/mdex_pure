# MDExPure

A port of the Rust [comrak](https://crates.io/crates/comrak) Markdown parser and renderers to Elixir, without NIFs, for [MDEx](https://hex.pm/packages/mdex). It has the functions, options and node structs of `MDExNative.Comrak`, so MDEx can use either package:

```elixir
config :mdex, parser: MDExPure
```

## Status

mdex_pure is not on Hex and is not complete. Ported so far: CommonMark with comrak's default options.

- `MDExPure.parse_document/2`, `MDExPure.markdown_to_html/2` and `MDExPure.document_to_html/2` work. All 652 examples of the CommonMark spec render the HTML the spec expects, and the documents equal the ones `mdex_native` builds, except that inline nodes have no `sourcepos` yet.
- The parser reads no option yet. The HTML renderer reads `unsafe`, `escape`, `hardbreaks`, `sourcepos`, `github_pre_lang`, `full_info_string` and `gfm_quirks` from `render:`, and `relaxed_autolinks` from `parse:` for how `[` and `]` are escaped in `href`. Every other option is ignored without an error, so a document that needs an extension renders as plain CommonMark.
- `markdown_to_xml/2`, `document_to_xml/2`, `document_to_commonmark/2`, `anchorize/1`, `dangerous_url?/1` and `safe_html/2` report `MDExPure.NotImplementedError`.
- Two Unicode tables come from OTP for now and not from the crates comrak uses: punctuation for emphasis (`:unicode_util.lookup/1`) and case folding of link labels (`:string.casefold/1`). On OTP 26 the punctuation table differs from comrak's on 861 code points, none of them ASCII; the case folding has not been compared code point by code point.

## Tests

`mix test` checks mdex_pure against comrak 1.4.0:

- `test/spec_test.exs` renders the 2,281 examples comrak runs in its own CI (the CommonMark and GFM specs, cmark-gfm's extension, regression and smart punctuation tests, and the examples on comrak's `docs/` pages) and compares the HTML.
- `test/differential_test.exs` parses the same examples and compares the document with the one `mdex_native` 0.3.7 builds.
- `test/reference_test.exs` checks the examples themselves: `mdex_native` must render each one to the HTML comrak expects.

- `test/property_test.exs` builds random documents with StreamData and compares the HTML and the document with `mdex_native`'s.
- `test/scaling_test.exs` renders 29 inputs that make a naive Markdown parser quadratic, at two sizes, and fails when doubling the input more than 2.6 times the BEAM reductions.

`test/fixtures/known_failures.exs` lists the examples mdex_pure does not pass yet. An example that starts passing fails its test until it is removed from the list. `MIX_ENV=test mix mdex_pure.known_failures` rewrites the list from the examples that fail now; the diff must only remove examples.

`script/vendor-fixtures PATH_TO_COMRAK_CHECKOUT` copies the example files from a comrak release tag.

## Data

`priv/entities.tsv` holds the named character references of the HTML Standard, from https://html.spec.whatwg.org/entities.json (CC BY 4.0), as `entity<TAB>code points`. `MDExPure.Entity` compiles it into function clauses.
