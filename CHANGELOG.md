# Changelog

## [0.1.1](https://github.com/leandrocp/mdex_pure/compare/v0.1.0...v0.1.1) (2026-12-22)

### Features

- Highlight code with makeup in [\#3](https://github.com/leandrocp/mdex_pure/pull/3)
- Sanitize HTML with a port of ammonia in [\#4](https://github.com/leandrocp/mdex_pure/pull/4)

### Bug Fixes

- `safe_html/2` defaults `sanitize:` to MDEx's default sanitize options and reads `sanitize: nil` as off in [`46230fa`](https://github.com/leandrocp/mdex_pure/commit/46230fadf76a9dc681f4200eca36634d0c067bda)

## 0.1.0 (2026-12-21)

### Features

- Initial release: a port of comrak in pure Elixir that implements the `MDEx.Parser` behaviour. See [MISSING.md](MISSING.md) for what it doesn't support yet.
