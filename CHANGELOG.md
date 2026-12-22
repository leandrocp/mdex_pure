# Changelog

### Features

- Highlight code with makeup through `syntax_highlight: [engine: :makeup]`. Add `{:makeup, "~> 1.2"}` and a lexer package per language, such as `{:makeup_elixir, "~> 1.0"}`, and the CSS of `Makeup.stylesheet/2` to the page. The other engines return `MDEx.SyntaxHighlightError` instead of `MDEx.UnsupportedOptionError`.

## 0.1.0 (2026-12-21)

### Features

- Initial release: a port of comrak in pure Elixir that implements the `MDEx.Parser` behaviour. See [MISSING.md](MISSING.md) for what it doesn't support yet.
