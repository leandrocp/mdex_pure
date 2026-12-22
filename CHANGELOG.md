# Changelog

## [0.1.1](https://github.com/leandrocp/mdex_pure/compare/v0.1.0...v0.1.1) (2026-12-22)

### Features

- Highlight code with makeup in [\#3](https://github.com/leandrocp/mdex_pure/pull/3)
- Sanitize HTML with a port of ammonia in [\#4](https://github.com/leandrocp/mdex_pure/pull/4)

### Bug Fixes

- `safe_html/2` defaults `sanitize:` to MDEx's default sanitize options and reads `sanitize: nil` as off in [`46230fa`](https://github.com/leandrocp/mdex_pure/commit/46230fadf76a9dc681f4200eca36634d0c067bda)

### Features

- Highlight code with makeup in [\#3](https://github.com/leandrocp/mdex_pure/pull/3)
- Sanitize HTML with a port of ammonia in [\#4](https://github.com/leandrocp/mdex_pure/pull/4)

### Bug Fixes

- Escape without sanitizing when safe_html/2 gets no sanitize:
- Default safe_html/2 sanitize: to MDEx's sanitize options

### Code Refactoring

- Match document sources with function clauses
- Alias nested modules at the top of each module
- Rename Analysis.is_line_break?/3 to breaks?/3
- If and case in place of cond and with

### Documentation

- One short changelog line per change

## 0.1.0 (2026-12-21)

### Features

- Initial release: a port of comrak in pure Elixir that implements the `MDEx.Parser` behaviour. See [MISSING.md](MISSING.md) for what it doesn't support yet.
