# MDExPure

> [!WARNING]
> MDExPure is experimental. Its API may change in any release.

A port of the Rust [comrak](https://crates.io/crates/comrak) Markdown parser and renderers to Elixir, without NIFs, for [MDEx](https://hex.pm/packages/mdex). It parses CommonMark with every comrak extension and renders HTML, XML and CommonMark, with the same functions and options as `MDExNative.Comrak` and the `MDEx` node structs of `mdex_core`, so MDEx can use either package.

## Installation

Add it to your `mix.exs`; it needs Elixir 1.15 or later:

```elixir
def deps do
  [
    {:mdex_pure, "~> 0.1.0"}
  ]
end
```

mdex_pure needs MDEx 0.16.0 or later in the same application.

## Quick start

```elixir
MDExPure.markdown_to_html!("# Hello")
#=> "<h1>Hello</h1>\n"

MDExPure.markdown_to_html!("Hello ~~world~~", extension: [strikethrough: true])
#=> "<p>Hello <del>world</del></p>\n"
```

Every function checks its options and returns `{:error, %NimbleOptions.ValidationError{}}` for an unknown option or a wrong value. Each one has a bang variant, such as `markdown_to_html!/2`, that returns the result or raises the error. To render many documents with the same options, validate them once and pass the struct:

```elixir
options = MDExPure.Options.validate!(extension: [table: true])
MDExPure.markdown_to_html!("| a |\n|---|\n| b |", options)
```

## Using it with MDEx

`MDExPure` implements the `MDEx.Parser` behaviour of `mdex_core` and returns the `MDEx` node structs, such as `MDEx.Heading`. Add it next to `mdex` in the dependencies of the application, and MDEx uses it:

```elixir
def deps do
  [
    {:mdex, "~> 0.16"},
    {:mdex_pure, "~> 0.1.0"}
  ]
end
```

When `mdex_native` is also a dependency, MDEx uses `mdex_native` and prints a warning at its first call. Select mdex_pure in `config/config.exs` in that case:

```elixir
config :mdex, parser: MDExPure
```

## What is missing

The tests compare mdex_pure with `mdex_native` 0.3.8, the version `reference/mix.exs` pins and records `test/fixtures/reference.etf` with. `mdex_native` below means that version unless a version is named.

- Syntax highlighting and sanitizing come after the first release. With `syntax_highlight:` or `sanitize:` set to anything but `nil` or `false`, `markdown_to_html/2` and `document_to_html/2` return `{:error, %MDEx.UnsupportedOptionError{option: :syntax_highlight}}` or `{:error, %MDEx.UnsupportedOptionError{option: :sanitize}}`, so they never return HTML without the highlighting or the sanitizing asked for. `parse_document/2`, the XML functions and `document_to_commonmark/2` ignore both options, as `mdex_native` does when it is built with Lumis; the precompiled `mdex_native` returns `SyntaxHighlightError` from every rendering function when `syntax_highlight:` is set. The options are checked first, then the UTF-8 of the Markdown, then `sanitize:`, `syntax_highlight:` and `budget:`, in that order. `safe_html/2` with `sanitize: nil` or `sanitize: false` escapes as `MDExNative.Ammonia.safe_html/2` does without a sanitizer: `{` and `}` in the text of `code` elements become `&lbrace;` and `&rbrace;` unless `escape_curly_braces_in_code: false`, and `escape_content: true` escapes `"`, `&`, `'`, `/`, `<` and `>` as the v_htmlescape crate does. Both flags must be booleans, or it raises `ArgumentError` as `mdex_native` does. With any other `sanitize:`, `:clean` by default, it raises `MDEx.UnsupportedOptionError` with `option: :sanitize`.
- The `budget:` limits come after the first release. A limit other than `0` or `nil` returns `{:error, %MDEx.UnsupportedOptionError{option: :budget}}`.
- `document_to_html/2`, `document_to_xml/2` and `document_to_commonmark/2` check a hand-built document as `mdex_native` reads it: a missing field, a value of the wrong type, an integer out of its range, a string that is not UTF-8 or an atom that is not one of its field's values returns `{:error, %MDEx.DecodeError{}}`. Extra fields are ignored, and a node the parser never builds in that place, such as a `Text` with children, renders as in `mdex_native`. The check takes about 1.7 ms on the 205 KB CommonMark spec, 15% of `document_to_html/2`. One difference: a `nodes` field that is an improper list returns `MDEx.DecodeError`, where `mdex_native` raises `ErlangError`.
- `mdex_native` panics, raising `ErlangError`, on four kinds of hand-built documents, and mdex_pure returns output or raises another error for them: a `TableCell` whose parent is not a `TableRow` in a `Table`, a `TableRow` with more children than its table has `alignments`, a `GridTableCell` outside a `GridTableRow` in a `GridTable` or with a `column` past the table's `columns`, and, in `document_to_commonmark/2`, a `ListItem` outside a `List` or a `DescriptionDetails` outside a `DescriptionItem`.
- mdex_pure reads `sanitize: false` as no sanitizing in `markdown_to_html/2`, `document_to_html/2` and `safe_html/2`. `mdex_native` raises in all three; 0.4.0 also reads it as no sanitizing in `markdown_to_html/2` and `document_to_html/2`, and still raises `FunctionClauseError` in `MDExNative.Ammonia.safe_html/2`.
- Two cases are slow: `document_to_commonmark/2` takes 17 to 25 times as long as `mdex_native`, and `markdown_to_html/2` on a document of many short blocks 26 to 30 times.

## Credits

mdex_pure is a port of [comrak](https://github.com/kivikakk/comrak) to Elixir, and it would not exist without comrak and its contributors. [NOTICE](NOTICE) keeps comrak's copyright notices and license.

## License

Copyright 2026 Leandro Pereira. mdex_pure is licensed under the Apache License, Version 2.0: see [LICENSE.md](LICENSE.md). [priv/README.md](priv/README.md) lists the sources and licenses of the data files it vendors, and [CONTRIBUTING.md](CONTRIBUTING.md) explains the tests and laws.
