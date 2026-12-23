# Syntax highlighting

Syntax highlighting is off by default and turned on with the `:syntax_highlight` option. Two engines are available:

- `:lumis` - uses [Lumis](https://lumis.sh), a precompiled NIF
- `:makeup` - uses [Makeup](https://hex.pm/packages/makeup), whose lexers are written in Elixir

## Lumis

Add Lumis and a parser for every language you highlight:

```elixir
{:lumis, "~> 0.10"},
{:lumis_wasm_elixir, "~> 0.26"}
```

The full list is at [docs.lumis.sh/reference/languages](https://docs.lumis.sh/reference/languages).

Then pass `:syntax_highlight` when rendering:

````elixir
markdown = """
```elixir
IO.puts("Hello from Lumis")
```
"""

MDExPure.to_html!(markdown,
  syntax_highlight: [
    engine: :lumis,
    opts: [formatter: {:html_inline, theme: "dracula"}]
  ]
)
````

`:opts` takes the options of [`Lumis.highlight/2`](https://lumis.hexdocs.pm/Lumis.html#highlight/2).

## Makeup

Add Makeup and a lexer for every language you highlight:

```elixir
{:makeup, "~> 1.2"},
{:makeup_elixir, "~> 1.0"}
```

Then pass `:syntax_highlight` when rendering:

````elixir
markdown = """
```elixir
IO.puts("Hello from Makeup")
```
"""

MDExPure.to_html!(markdown, syntax_highlight: [engine: :makeup])
````

Makeup writes CSS classes and no colors. Write the CSS of one of its styles to a file your page loads:

```elixir
File.write!("priv/static/assets/makeup.css", Makeup.stylesheet(:tango_style))
```

Most styles set no text color. For a dark style on a light page, add a rule such as `.highlight {color: #abb2bf}`.

`:opts` takes the options of `Makeup.highlight/2`:

- `:formatter_options` - the class of `<pre>` and the tag around each token.
  Defaults to `[css_class: "highlight", highlight_tag: "span"]`.
- `:lexer_options` - the options of the lexer. Defaults to `[]`. Makeup adds a random prefix to `data-group-id`,
  and `[group_prefix: "group"]` makes it fixed.

### More languages

[makeup_syntect](https://hex.pm/packages/makeup_syntect) adds over 200 languages in one package, such as Bash,
Python, Rust, TOML and YAML. It is a precompiled NIF:

```elixir
{:makeup_syntect, "~> 0.2"}
```

If you also install the lexer package of one of its languages, such as `makeup_json`, exclude that language from
makeup_syntect:

```elixir
config :makeup_syntect, excluded_languages: ["elixir", "erlang", "html_eex", "json"]
```

## Inline code

Inline code is highlighted when it names a language, with a `{:lang}` suffix or, with
`extension: [inline_code_attributes: true]`, a `language-*` class:

```markdown
Add `{:mdex_pure, "~> 0.1"}{:elixir}` to your deps.

Then call `MDExPure.to_html!(markdown)`{.language-elixir}.
```

Pass `inline_code: false` next to `:engine` to turn it off.

## Missing languages and engines

Code in a language you have not installed renders without highlighting. If the engine itself is not installed,
`MDExPure.to_html/2` returns `{:error, %MDEx.SyntaxHighlightError{}}`.
