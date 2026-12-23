# Sanitization

Raw HTML in Markdown is omitted by default. You can also escape it, sanitize it or render it as it is.

## Omit raw HTML

```elixir
MDExPure.to_html!("Hello <b>world</b>")
#=> "<p>Hello <!-- raw HTML omitted -->world<!-- raw HTML omitted --></p>"
```

## Escape raw HTML

```elixir
MDExPure.to_html!("<h1>Hello</h1>", render: [escape: true])
#=> "&lt;h1&gt;Hello&lt;/h1&gt;"
```

## Sanitize raw HTML

Render the raw HTML with `render: [unsafe: true]` and clean it with `:sanitize`:

```elixir
MDExPure.to_html!(
  "<p>Hello</p><script>trackPageView()</script>",
  render: [unsafe: true],
  sanitize: []
)
#=> "<p>Hello</p>"
```

`sanitize: []` uses `MDEx.Options.default_sanitize_options/0`. `sanitize: :clean` uses the defaults of
[ammonia](https://docs.rs/ammonia/latest/ammonia/fn.clean.html).

## Render raw HTML

Only do this when you trust the input:

```elixir
MDExPure.to_html!("<script>hello</script>", render: [unsafe: true])
#=> "<script>hello</script>"
```

## Sanitize an HTML string

`MDExPure.safe_html/2` sanitizes HTML that does not come from Markdown. It also escapes the result, unless you pass
`escape: [content: false]`:

```elixir
MDExPure.safe_html("<p>Hello</p><script>trackPageView()</script>")
#=> "&lt;p&gt;Hello&lt;&#x2f;p&gt;"

MDExPure.safe_html("<p>Hello</p><script>trackPageView()</script>", escape: [content: false])
#=> "<p>Hello</p>"
```

## Change what is allowed

The same `:sanitize` options work in `MDExPure.to_html/2` and `MDExPure.safe_html/2`. An option such as `:tags`
replaces the default list, `:add_tags` adds to it and `:rm_tags` removes from it.

Set the allowed tags:

```elixir
MDExPure.safe_html(
  "<h1>Title</h1><p>Content</p>",
  sanitize: [tags: ["p"]],
  escape: [content: false]
)
#=> "Title<p>Content</p>"
```

Allow one more tag:

```elixir
MDExPure.safe_html(
  "<custom>Intro</custom>",
  sanitize: [add_tags: ["custom"]],
  escape: [content: false]
)
#=> "<custom>Intro</custom>"
```

Remove a tag:

```elixir
MDExPure.safe_html(
  "<h1>Title</h1><p>Content</p>",
  sanitize: [rm_tags: ["h1"]],
  escape: [content: false]
)
#=> "Title<p>Content</p>"
```

Combine options:

```elixir
MDExPure.safe_html(
  ~s|<h1>Title</h1><section data-kind="note" onclick="x">Content</section>|,
  sanitize: [
    add_tags: ["section"],
    add_tag_attributes: %{"section" => ["data-kind"]},
    rm_tags: ["h1"]
  ],
  escape: [content: false]
)
#=> ~s|Title<section data-kind="note">Content</section>|
```

`MDEx.Options` lists every sanitize option. `:url_relative` cannot rewrite URLs yet, only keep or remove them.
