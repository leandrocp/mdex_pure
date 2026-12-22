# Changelog

### Bug Fixes

- `safe_html/2` escapes without sanitizing when `sanitize:` is missing or `nil`, as `MDEx.safe_html/2` does, where it raised `MDEx.UnsupportedOptionError`.

## 0.1.0 (2026-12-21)

### Features

- Initial release: a port of comrak in pure Elixir that implements the `MDEx.Parser` behaviour. See [MISSING.md](MISSING.md) for what it doesn't support yet.
