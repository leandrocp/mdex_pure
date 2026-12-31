# Changelog

## [0.1.6](https://github.com/leandrocp/mdex_pure/compare/v0.1.5...v0.1.6) (2026-12-31)

### Bug Fixes

- Apply a fence theme with html_multi_themes in [\#29](https://github.com/leandrocp/mdex_pure/pull/29)
- Give highlighted lines a color for each theme in [\#30](https://github.com/leandrocp/mdex_pure/pull/30)

## [0.1.5](https://github.com/leandrocp/mdex_pure/compare/v0.1.4...v0.1.5) (2026-12-30)

### Features

- Support parse_memory and parse_time budgets by @francocatena in [\#18](https://github.com/leandrocp/mdex_pure/pull/18)

### Bug Fixes

- Count line endings and NUL characters without a list of them in [\#24](https://github.com/leandrocp/mdex_pure/pull/24)

### Documentation

- Add a guide about budget limits [\#25](https://github.com/leandrocp/mdex_pure/pull/25)

## [0.1.4](https://github.com/leandrocp/mdex_pure/compare/v0.1.3...v0.1.4) (2026-12-28)

### Features

- Port comrak 1.5.0 in [\#23](https://github.com/leandrocp/mdex_pure/pull/23)

### Bug Fixes

- Parse dialog as ammonia does and skip search in the sanitizer fuzz target in [\#19](https://github.com/leandrocp/mdex_pure/pull/19)
- Measure grid tables by their columns in to_markdown in [\#22](https://github.com/leandrocp/mdex_pure/pull/22)

## [0.1.3](https://github.com/leandrocp/mdex_pure/compare/v0.1.2...v0.1.3) (2026-12-23)

### Bug Fixes

- Start a makeup lexer application again after it fails to start
- Retry a failed makeup lexer start
- Reopen at most 12 formatting elements in [\#13](https://github.com/leandrocp/mdex_pure/pull/13)

### Features

- Highlight code with Lumis in [\#16](https://github.com/leandrocp/mdex_pure/pull/16)

### Documentation

- Add guides and shorten function docs in [\#17](https://github.com/leandrocp/mdex_pure/pull/17)

## [0.1.2](https://github.com/leandrocp/mdex_pure/compare/v0.1.1...v0.1.2) (2026-12-22)

### Bug Fixes

- Return the unhighlighted code when makeup does not start
- Sanitizer slow inputs and ammonia differences in [\#11](https://github.com/leandrocp/mdex_pure/pull/11)

### Performance Improvements

- Look up the makeup lexers once per render

## [0.1.1](https://github.com/leandrocp/mdex_pure/compare/v0.1.0...v0.1.1) (2026-12-22)

### Features

- Highlight code with makeup in [\#3](https://github.com/leandrocp/mdex_pure/pull/3)
- Sanitize HTML with a port of ammonia in [\#4](https://github.com/leandrocp/mdex_pure/pull/4)

### Bug Fixes

- `safe_html/2` defaults `sanitize:` to MDEx's default sanitize options and reads `sanitize: nil` as off in [`46230fa`](https://github.com/leandrocp/mdex_pure/commit/46230fadf76a9dc681f4200eca36634d0c067bda)

## 0.1.0 (2026-12-21)

### Features

- Initial release: a port of comrak in pure Elixir that implements the `MDEx.Parser` behaviour. See [MISSING.md](MISSING.md) for what it doesn't support yet.
