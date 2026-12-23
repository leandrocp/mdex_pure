# Changelog

## [0.1.3](https://github.com/leandrocp/mdex_pure/compare/v0.1.2...v0.1.3) (2026-12-23)

### Bug Fixes

- Start a makeup lexer application again after it fails to start
- Reopen at most 12 closed formatting elements at once and stop copying the HTML at each tag when sanitizing in [\#13](https://github.com/leandrocp/mdex_pure/pull/13)

### Documentation

- Shorter docs, with guides for sanitization and syntax highlighting in [\#17](https://github.com/leandrocp/mdex_pure/pull/17)

### Features

- Highlight code with Lumis in [\#16](https://github.com/leandrocp/mdex_pure/pull/16)

### Bug Fixes

- Retry a failed makeup lexer start
- Reopen at most 12 formatting elements in [\#13](https://github.com/leandrocp/mdex_pure/pull/13)

### Documentation

- Add guides and shorten function docs in [\#17](https://github.com/leandrocp/mdex_pure/pull/17)

### Dependencies

- Use lumis from Hex
- Use mdex_core from Hex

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
