defmodule MDExPure.SanitizerStyleTest do
  use ExUnit.Case, async: true

  alias MDExPure.Sanitizer.Style
  alias MDExPure.Test.Reference
  alias MDExPure.Test.SanitizerCases

  @options SanitizerCases.clean(add_generic_attributes: ["style"], filter_style_properties: ["foo", "color", "--x"], url_schemes: [])

  for {name, style, names, url_relative, filtered} <- [
        {"single_declaration", "font-style: italic", ["font-style"], :passthrough, "font-style:italic"},
        {"terminated_declaration", "font-style: italic;", ["font-style"], :passthrough, "font-style:italic"},
        {"complex", ~s|background: no-repeat center/80% url("../img/image.png");|, ["background"], :passthrough,
         ~s|background:no-repeat center / 80% url("../img/image.png")|},
        {"at_rule", "@unsupported { splines: reticulating } color: green", ["color", "splines"], :passthrough, "color:green"},
        {"invalid_at_rules with @charset", "@charset 'utf-8'; color: green", ["color"], :passthrough, "color:green"},
        {"invalid_at_rules with @foo", "@foo url(https://example.org); color: green", ["color"], :passthrough, "color:green"},
        {"invalid_at_rules with @media", "@media screen { color: red }; color: green", ["color"], :passthrough, "color:green"},
        {"invalid_at_rules with @scope", "@scope (main) { div { color: red } }; color: green", ["color"], :passthrough, "color:green"},
        {"invalid_at_rules with @import", "@import url(https://tracker.example/a.css); color: green", ["color"], :passthrough, "color:green"},
        {"empty_value", "content: ''", ["content"], :passthrough, ~s|content:""|},
        {"multiple", "foo: 1; color: green", ["color", "foo"], :passthrough, "foo:1;color:green"},
        {"malformed_declarations with one declaration", "color:green", ["color"], :passthrough, "color:green"},
        {"malformed_declarations with a name alone", "color:green; color", ["color"], :passthrough, "color:green"},
        {"malformed_declarations with a name and a colon", "color:green; color:", ["color"], :passthrough, "color:green"},
        {"malformed_declarations with a block", "color:green; color{;color:maroon}", ["color"], :passthrough, "color:green"},
        {"malformed_declarations with a name alone in the middle", "color:red;   color; color:green", ["color"], :passthrough,
         "color:red;color:green"},
        {"malformed_declarations with a name and a colon in the middle", "color:red;   color:; color:green", ["color"], :passthrough,
         "color:red;color:green"},
        {"malformed_declarations with a block in the middle", "color:red;   color{;color:maroon}; color:green", ["color"], :passthrough,
         "color:red;color:green"},
        {"bad_url", "foo: url(x'y); color: green", ["color", "foo"], :passthrough, "color:green"},
        {"nested_relative_url", "foo: image-set(url(x)); color: green", ["color", "foo"], :passthrough, ~s|foo:image-set(url("x"));color:green|},
        {"nested_relative_url under UrlRelative::Deny", "foo: image-set(url(x)); color: green", ["color", "foo"], :deny, "color:green"}
      ] do
    test "filter_style_attribute/4 on ammonia's #{name}" do
      assert Style.filter_style_attribute(unquote(style), MapSet.new(unquote(names)), unquote(url_relative), MapSet.new()) == unquote(filtered)
    end
  end

  @values [
    "foo: '\n'; color: green",
    "foo: 'a\\\nb' \"c\\22 d\" 'e\\0 f' 'g\\",
    "foo: 'unterminated",
    "foo: \"a'b\" 'c\"d' '\\\\'",
    "foo: 'a\u0001b\u007Fc'",
    "foo: 0; foo: -0; foo: +0; foo: 0.0; foo: -0.0; foo: +0.0",
    "foo: 1; foo: +1; foo: -1; foo: 1.0; foo: 1.5; foo: .5; foo: -.5; foo: +.5",
    "foo: 10.5px; foo: 100%; foo: 33.3333333%; foo: -0%; foo: 1e3px; foo: 1E+3; foo: 1e-3",
    "foo: 2147483647; foo: 2147483648; foo: -2147483648; foo: -2147483649; foo: 12345678901234567890",
    "foo: 16777217.0; foo: 0.1234567891; foo: 9.9999996; foo: 99999.95; foo: 999999.5; foo: 1234567.5",
    "foo: 0.000001; foo: 0.0000001; foo: 1e21; foo: 1e22; foo: 123456789e20; foo: 1.4e-45; foo: 7e-46",
    "foo: 3.4028235e38; foo: 3.4028236e38; foo: 1e39; foo: -1e39; foo: 1e999; foo: 1e-999; foo: 0e999; foo: +0e999",
    "foo: 1#{String.duplicate("0", 400)}; foo: 0.#{String.duplicate("0", 400)}1; foo: 1e#{String.duplicate("9", 400)}",
    "foo: 1e; foo: 1E; foo: 1e-x; foo: 1E-x; foo: 1e-2x; foo: 5-x; foo: 1\\65",
    "foo: \\31 23; foo: -\\31; foo: --x; foo: -; foo: -\\\n; foo: a\\\nb",
    "foo: \\0; foo: \\110000; foo: \\d800 x; foo: \\41 B; foo: \\41\tB; foo: \\zz; foo: a\\",
    "foo: é → 𝒳; foo: a\u00A0b; foo: \u00A0; foo: \u2028; foo: \v; foo: \u0001",
    "foo: #fff #123 #-a #- # #\\31; foo: @x @ @1",
    "foo: a,b , c ! important; foo: a/b; foo: a+b a + b a-b a - b",
    "foo: ~= |= ^= $= *= <!-- --> < > = & | ~ ^ $ *",
    "foo: calc(1px + (2 * 3em)) [x] {y} z; color: red",
    "foo: rgb(1,2 , 3) x(y(z(url(q)),w)); foo: a(b]c); color: blue",
    "foo: a(b}c); color: red",
    "foo: a(b;c); color: red",
    "foo: a( b ; color: red",
    "foo: ) ] }; color: red",
    "foo: url( x ) url(  ) url() url(a b); foo: URL(x); foo: url(\\29 ) u\\rl(z)",
    "foo: url(x; color: red",
    "foo: url('x' y); color: red",
    "foo: url('x'; color: red",
    "foo: url(a\\\nb); color: red",
    "foo: url(a(b); color: red",
    "foo: url(a\u0001b) x; color: red",
    "foo: url('a\\\nb') url(\"c d\") url( 'e' )",
    "foo: url(https://example.com); color: red",
    "foo: url(//example.com/a) url(?q) url(#f) url(a:b)",
    "foo: x /* a */ y /* unterminated",
    "/* a */ foo /* b */ : /* c */ 1 /* d */; color: red",
    "FOO: 1; Color: red; --x: 1; --X: 2",
    "foo 1; color: red",
    "foo: ; color: red",
    "foo:;;; color: red;;",
    "bar: a(b; foo: 1); foo: 2",
    "bar: {a; foo: 1}; foo: 2",
    "bar: [a; foo: 1]; foo: 2",
    "{ foo: 1 } foo: 2",
    "( foo: 1 ; foo: 2 ) ; foo: 3",
    "foo: 1 }; foo: 2",
    "; ; foo: 1",
    "foo: 1;\u00A0",
    "!foo: 1;\u00A0foo: 2",
    ""
  ]

  for {value, index} <- Enum.with_index(@values, 1) do
    test "style value #{index}, #{value |> String.replace(~r/[^\x20-\x7E]/, "?") |> String.slice(0, 70)}, is filtered to the bytes ammonia writes" do
      html = ~s|<p style="#{unquote(value) |> String.replace("&", "&amp;") |> String.replace("\"", "&quot;")}">x</p>|
      assert SanitizerCases.sanitize(html, @options) == Reference.sanitized(html, @options)
    end
  end

  for {name, html} <- [
        {"values", ~s|<svg><a><animate attributeName="style" values="foo: 1; bar: 2;color : red;bar:3"></animate></a></svg>|},
        {"from and to", ~s|<svg><a><animate attributeName="style" from="foo: 1; bar: 2" to="bar: 3; color: red"></animate></a></svg>|},
        {"from alone", ~s|<svg><a><animate attributeName="style" from="bar: 2"></animate></a></svg>|}
      ] do
    test "an animation of style has its #{name} filtered to the bytes ammonia writes" do
      options = [add_tags: ~w(svg animate), add_tag_attributes: %{"animate" => ~w(attributeName values from to), "a" => ["style"]}]
      options = SanitizerCases.clean(options ++ [filter_style_properties: ["foo", "color"]])
      assert SanitizerCases.sanitize(unquote(html), options) == Reference.sanitized(unquote(html), options)
    end
  end

  test "75 nested functions are kept, as ammonia keeps them" do
    html = ~s|<p style="foo: #{String.duplicate("a(", 75)}x#{String.duplicate(")", 75)}; color: red">x</p>|
    assert SanitizerCases.sanitize(html, @options) == Reference.sanitized(html, @options)
  end

  test "ammonia panics on 76 nested functions" do
    html = ~s|<p style="foo: #{String.duplicate("a(", 76)}x#{String.duplicate(")", 76)}; color: red">x</p>|
    assert catch_error(Reference.sanitized(html, @options)) == :nif_panicked
  end

  test "a declaration with 76 nested functions is dropped" do
    html = ~s|<p style="foo: #{String.duplicate("a(", 76)}x#{String.duplicate(")", 76)}; color: red">x</p>|
    assert SanitizerCases.sanitize(html, @options) == ~s|<p style="color:red">x</p>|
  end

  test "an absolute URL with an allowed scheme is kept as written, where ammonia writes it as the url crate serializes it" do
    html = ~s|<p style="foo: url(HTTPS://Example.com)">x</p>|
    options = SanitizerCases.clean(add_generic_attributes: ["style"], filter_style_properties: ["foo"])
    assert Reference.sanitized(html, options) == ~s|<p style="foo:url(&quot;https://example.com/&quot;)">x</p>|
    assert SanitizerCases.sanitize(html, options) == ~s|<p style="foo:url(&quot;HTTPS://Example.com&quot;)">x</p>|
  end

  test "an absolute URL with a scheme that is not allowed drops its declaration" do
    html = ~s|<p style="foo: url(javascript:alert(1)); color: red">x</p>|
    options = SanitizerCases.clean(add_generic_attributes: ["style"], filter_style_properties: ["foo", "color"])
    assert SanitizerCases.sanitize(html, options) == ~s|<p style="color:red">x</p>|
  end
end
