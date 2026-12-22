# MDExPure

> [!WARNING]
> MDExPure is experimental. Its API may change in any release.

A port of [comrak](https://crates.io/crates/comrak) for [MDEx](https://hex.pm/packages/mdex) in pure Elixir.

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
```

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

[Lumis](https://hex.pm/packages/lumis) writes the same HTML as `mdex_native`. It is a precompiled NIF, so the
application is no longer only Elixir. Add it and a parser for every language you highlight:

```elixir
{:lumis, "~> 0.10.14"},
{:lumis_wasm_elixir, "~> 0.26"}
```

Then set `syntax_highlight:`:

```elixir
MDExPure.to_html!(markdown, syntax_highlight: [engine: :lumis, opts: [formatter: {:html_inline, theme: "dracula"}]])
```

Or add [makeup](https://hex.pm/packages/makeup) and a lexer for every language you highlight:

```elixir
{:makeup, "~> 1.2"},
{:makeup_elixir, "~> 1.0"}
```

[makeup_syntect](https://hex.pm/packages/makeup_syntect) adds over 200 languages in one package, such as Bash,
Python, Rust, TOML and YAML:

```elixir
{:makeup_syntect, "~> 0.2"}
```

It is a precompiled NIF of the Rust library syntect, so the application is no longer only Elixir. It leaves Elixir, Erlang and
HTML with EEx to `makeup_elixir`, `makeup_erlang` and `makeup_eex`. When another language has its own lexer package
too, such as `makeup_json`, the lexer that registers last highlights it. To always use the dedicated one, exclude
the language:

```elixir
config :makeup_syntect, excluded_languages: ["elixir", "erlang", "html_eex", "json"]
```

A two-line block takes 2 to 4 ms, against less than 0.2 ms for Elixir with `makeup_elixir`.

Then set `syntax_highlight:`:

```elixir
MDExPure.to_html!(markdown, syntax_highlight: [engine: :makeup])
```

Makeup writes CSS classes, so add the CSS of one of its styles to the page:

```elixir
File.write!("priv/static/assets/makeup.css", Makeup.stylesheet(:tango_style))
```

The `MDExPure` module documents the options.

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

Copyright 2026 Leandro Pereira. mdex_pure is licensed under the Apache License, Version 2.0: see [LICENSE.md](LICENSE.md). [priv/README.md](https://github.com/leandrocp/mdex_pure/blob/main/priv/README.md) lists the sources and licenses of the data files it vendors, and [CONTRIBUTING.md](CONTRIBUTING.md) explains the tests and laws.
