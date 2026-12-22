# Changelog

### Features

- Highlight code with makeup through `syntax_highlight: [engine: :makeup]`. Add `{:makeup, "~> 1.2"}` and a lexer package per language, such as `{:makeup_elixir, "~> 1.0"}`, and the CSS of `Makeup.stylesheet/2` to the page. The other engines return `MDEx.SyntaxHighlightError` instead of `MDEx.UnsupportedOptionError`.
- `to_html/2` and `safe_html/2` sanitize HTML with a port of ammonia to Elixir, for every `sanitize:` option of `MDEx.Options` but `url_relative: {:rewrite_with_base, url}` and `url_relative: {:rewrite_with_root, {root, path}}`, which return `MDEx.UnsupportedOptionError`. [MISSING.md](MISSING.md) lists where it differs from ammonia.

### Bug Fixes

- `safe_html/2` defaults `sanitize:` to `MDEx.Options.default_sanitize_options/0` and escapes without sanitizing for `sanitize: nil`, as `MDEx.safe_html/2` does.

## 0.1.0 (2026-12-21)

### Features

- Initial release: a port of comrak in pure Elixir that implements the `MDEx.Parser` behaviour. See [MISSING.md](MISSING.md) for what it doesn't support yet.
