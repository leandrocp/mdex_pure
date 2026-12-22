# Changelog

### Bug Fixes

- `safe_html/2` defaults `sanitize:` to `MDEx.Options.default_sanitize_options/0` and escapes without sanitizing for `sanitize: nil`, as `MDEx.safe_html/2` does. A missing `sanitize:` still raises `MDEx.UnsupportedOptionError`, and `sanitize: nil` no longer does.

## 0.1.0 (2026-12-21)

### Features

- Initial release: a port of comrak in pure Elixir that implements the `MDEx.Parser` behaviour. See [MISSING.md](MISSING.md) for what it doesn't support yet.
