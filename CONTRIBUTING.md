# Contributing to mdex_pure

## Tests

`mix test` checks mdex_pure against comrak 1.4.0:

- `test/spec_test.exs` renders the 2,281 examples comrak runs in its own CI (the CommonMark and GFM specs, cmark-gfm's extension, regression and smart punctuation tests, and the examples on comrak's `docs/` pages) and compares the HTML, and writes each example as CommonMark under two sets of options and compares it with `mdex_native`'s.
- `test/differential_test.exs` parses the same examples and compares the document with the one `mdex_native` 0.3.8 builds.
- `test/reference_test.exs` checks the examples themselves: `mdex_native` must render each one to the HTML comrak expects.

- `test/property_test.exs` builds random documents with StreamData, under random combinations of the options above, and compares the HTML, the XML, the CommonMark and the document with `mdex_native`'s. One property renders random raw HTML under `phoenix_heex` and compares the escaped braces with lol_html's.
- `test/unicode_test.exs` checks the Unicode tables against `mdex_native`: which characters are punctuation next to `*` and `_`, which are CJK for `cjk_friendly_emphasis`, how link labels fold case, what `anchorize/1` returns, and the title a callout gets from its type. `mix test --include exhaustive` checks them for every code point, which takes three minutes.
- `test/differential_test.exs` has one more test behind `--include exhaustive`, which takes 50 seconds: tables at comrak's limits of 65,535 cells in a row and 500,000 cells made up for short rows.
- `test/scaling_test.exs` renders 224 inputs that make a naive Markdown parser or renderer quadratic, at two sizes, to HTML, to XML and to CommonMark, and fails when doubling the input more than 2.6 times the BEAM reductions.
- `test/budget_test.exs` checks the limits of `budget:`: which documents `parse_memory:` refuses and accepts at 8 MB, that a refused table is not built in memory, that `parse_time:` stops a parse early, and that neither has an effect on a document that is already parsed.
- `test/options_test.exs` checks that every function returns the same result for a `%MDEx.Options{}` as for the options from which it was built, and that `NimbleOptions.validate/2` is never called for valid options or a struct. mdex_core tests `MDEx.Options` itself.
- `test/sanitizer_test.exs` sanitizes 200 HTML strings of ammonia's own tests under 11 sets of sanitize options, and the examples above rendered with `render: [unsafe: true]` under MDEx's default sanitize options, and compares the HTML with `mdex_native`'s, which sanitizes with ammonia 4.2.6. Each test lists the inputs that are known to differ, which [MISSING.md](MISSING.md) explains. `test/sanitizer_style_test.exs` and `test/sanitizer_srcset_test.exs` do the same for `style` and `srcset` attributes.
- `test/sanitizer_html_test.exs` runs the 1,792 tree-construction cases of html5lib-tests against `MDExPure.Sanitizer.Html`, the HTML parser the sanitizer parses with, and parses 18 inputs that make a naive HTML parser quadratic, at two sizes, with the same limit of 2.6 times the reductions.
- `fuzz/` has three coverage-guided fuzz targets against `mdex_native`, in its own Mix project. See [fuzz/README.md](fuzz/README.md).

mdex_pure has no dependency on `mdex_native`. The tests compare with what `mdex_native` 0.3.8, built on comrak 1.4.0, returned for each call, recorded in `test/fixtures/reference.etf`. `mise run reference` runs the whole suite, `--include exhaustive` too, in `reference/`, a Mix project that adds `mdex_native`, and records the file again; run it after changing a test, since a call that is not recorded fails with `mise run reference` in its message. The properties run with fixed seeds so that their calls are recorded, and without `mdex_native` they report the failing input as generated, without shrinking it.

`test/fixtures/known_failures.exs` lists the examples mdex_pure does not pass yet. An example that starts passing fails its test until it is removed from the list. `MIX_ENV=test mix mdex_pure.known_failures` rewrites the list from the examples that fail now; the diff must only remove examples.

The dev chores are [mise](https://mise.jdx.dev) tasks in `mise.toml`; `mise tasks` lists them. `mise run vendor-fixtures PATH_TO_COMRAK_CHECKOUT` copies the example files from a comrak checkout at a release tag, with the submodules `vendor/commonmark-spec` and `vendor/cmark-gfm` initialized, and makes the edits to the GFM files that comrak's `script/cibuild` makes.

## Laws

`laws/` proves properties of mdex_pure's functions for every input with Lynx and Lean 4, in its own Mix project. See [laws/README.md](laws/README.md).
