# MDExPure

A port of [comrak](https://crates.io/crates/comrak) for [MDEx](https://hex.pm/packages/mdex) in pure Elixir.

> [!WARNING]
> MDExPure is experimental. Its API may change in any release.

## Installation

Add it to your `mix.exs`:

```elixir
def deps do
  [
    {:mdex_pure, "~> 0.1"}
  ]
end
```

## Quick start

Use mdex_pure on its own or as the parser of MDEx to get its plugins and extra features.

```elixir
MDExPure.to_html!("# Hello")
#=> "<h1>Hello</h1>"

MDExPure.to_html!("Hello ~~world~~", extension: [strikethrough: true])
#=> "<p>Hello <del>world</del></p>"

MDExPure.safe_html(~s|<script>alert("xss")</script><p>Hi</p>|, escape: [content: false])
#=> "<p>Hi</p>"
```

`MDEx.Options` lists every option.

Guides:

- [Parsing limits](guides/parsing_limits.md)
- [Sanitization](guides/sanitization.md)
- [Syntax highlighting](guides/syntax_highlighting.md)

## Using it with MDEx

Add it next to `mdex` in your dependencies and MDEx uses it:

```elixir
def deps do
  [
    {:mdex, "~> 0.16"},
    {:mdex_pure, "~> 0.1"}
  ]
end
```

Then add to `config/config.exs`:

```elixir
config :mdex, parser: MDExPure
```

## Syntax highlighting

There are two engines:

- [Lumis](https://hex.pm/packages/lumis) is a NIF and writes the same HTML as `mdex_native`.
- [makeup](https://hex.pm/packages/makeup) is NIF-free with its Elixir lexers.

Lumis:

```elixir
{:lumis, "~> 0.10"},
{:lumis_wasm_elixir, "~> 0.26"}
```

```elixir
MDExPure.to_html!(markdown,
  syntax_highlight: [engine: :lumis, opts: [formatter: {:html_inline, theme: "dracula"}]]
)
```

makeup:

```elixir
{:makeup, "~> 1.2"},
{:makeup_elixir, "~> 1.0"}
```

```elixir
MDExPure.to_html!(markdown, syntax_highlight: [engine: :makeup])
```

## What is missing

- Syntax highlighting with Syntect
- Sanitizing with `url_relative: {:rewrite_with_base, url}` or `url_relative: {:rewrite_with_root, {root, path}}`
- Differences from ammonia in the sanitized HTML
- Budget limits
- Checks of hand-built documents
- Differences from `mdex_native`
- Performance

[MISSING.md](MISSING.md) explains each one.

## Credits

mdex_pure is a port of [comrak](https://github.com/kivikakk/comrak) to Elixir, and it would not exist without comrak and its contributors. Its sanitizer is a port of [ammonia](https://github.com/rust-ammonia/ammonia), with the CSS tokenizer of [cssparser](https://github.com/servo/rust-cssparser), and parses HTML with a copy of [pure_html](https://github.com/mdepolli/pure_html). [NOTICE](NOTICE) keeps their copyright notices and licenses.

## License

Copyright 2026 Leandro Pereira. mdex_pure is licensed under the Apache License, Version 2.0: see [LICENSE.md](LICENSE.md). [priv/README.md](https://github.com/leandrocp/mdex_pure/blob/main/priv/README.md) lists the sources and licenses of the data files it vendors, and [CONTRIBUTING.md](https://github.com/leandrocp/mdex_pure/blob/main/CONTRIBUTING.md) explains the tests and laws.
