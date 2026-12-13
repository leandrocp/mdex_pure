# MDExPure

A port of the Rust [comrak](https://crates.io/crates/comrak) Markdown parser and renderers to Elixir, without NIFs, for [MDEx](https://hex.pm/packages/mdex). It has the functions, options and node structs of `MDExNative.Comrak`, so MDEx can use either package:

```elixir
config :mdex, parser: MDExPure
```

**Nothing is ported yet.** Every function reports `MDExPure.NotImplementedError`. The repository holds the interface, the node structs and the tests the port has to pass.

## Tests

`mix test` checks mdex_pure against comrak 1.4.0 in three ways:

- `test/spec_test.exs` renders the 2,281 examples comrak runs in its own CI (the CommonMark and GFM specs, cmark-gfm's extension, regression and smart punctuation tests, and the examples on comrak's `docs/` pages) and compares the HTML.
- `test/differential_test.exs` parses the same examples and compares the document with the one `mdex_native` 0.3.7 builds.
- `test/reference_test.exs` checks the examples themselves: `mdex_native` must render each one to the HTML comrak expects.

`test/fixtures/known_failures.exs` lists the examples mdex_pure does not pass yet. An example that starts passing fails its test until it is removed from the list.

`script/vendor-fixtures PATH_TO_COMRAK_CHECKOUT` copies the example files from a comrak release tag.
