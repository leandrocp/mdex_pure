defmodule MDExPure.SanitizerSrcsetTest do
  use ExUnit.Case, async: true

  alias MDExPure.Sanitizer.Srcset
  alias MDExPure.Test.Reference
  alias MDExPure.Test.SanitizerCases

  for {name, srcset, sources} <- [
        {"empty", "", []},
        {"basic", "basic", [{"basic", nil, nil}]},
        {"basic_2x", "basic 2x", [{"basic", nil, "2"}]},
        {"double_2x", "one 2x,two 2x", [{"one", nil, "2"}, {"two", nil, "2"}]},
        {"double_js_2x", "javascript:evil 1x,https://good 2x", [{"javascript:evil", nil, "1"}, {"https://good", nil, "2"}]},
        {"double_js_strange_spacing_2x", "javascript:evil 1x ,https://good 2x", [{"javascript:evil", nil, "1"}, {"https://good", nil, "2"}]},
        {"double_good_strange_spacing_2x", " https://good, https://good2  2x", [{"https://good", nil, nil}, {"https://good2", nil, "2"}]},
        {"double_good_stranger_spacing_2x", "https://good , https://good2 2x", [{"https://good", nil, nil}, {"https://good2", nil, "2"}]},
        {"weird_commas", "one,two 1x,three 3x", [{"one,two", nil, "1"}, {"three", nil, "3"}]},
        {"parens_example", "data:,a ((( , data:,b 1x, ), data:,c", [{"data:,c", nil, nil}]},
        {"backslashes_example", ~S"data:,a \,data:;\,b, data:,c", [{~S"data:;\,b", nil, nil}, {"data:,c", nil, nil}]}
      ] do
    test "parse/1 on ammonia's #{name}" do
      assert Srcset.parse(unquote(srcset)) == unquote(Macro.escape(sources))
    end
  end

  @values [
    "a 100w",
    "a 100w 50h",
    "a 50h",
    "a 0w",
    "a +7w",
    "a 007w",
    "a -1w",
    "a 1.5w",
    "a 18446744073709551615w",
    "a 18446744073709551616w",
    "a 100w 2x",
    "a 2x 100w",
    "a 1x 2x",
    "a 2.0x",
    "a 2.50x",
    "a .5x",
    "a 5.x",
    "a .x",
    "a x",
    "a 1e3x",
    "a 1E-7x",
    "a 1e21x",
    "a 1e999x",
    "a 1e-999x",
    "a 0.1x",
    "a 123456789.125x",
    "a 0x",
    "a -0x",
    "a -1x",
    "a +3x",
    "a infx",
    "a -infx",
    "a InFiNiTyx",
    "a nanx",
    "a NaNx",
    "a 1e5000000000x",
    "a 0e5000000000x",
    "a 1e-5000000000x",
    "a 2y",
    "a 2X",
    "a (2x), b",
    "a (, b 2x",
    "a,,, b",
    ",,a",
    "a\t2x\n,\fb\r3x",
    "é 2x, ü 100w",
    "a 2x b 3x",
    "  ",
    "a 1ex",
    "a 1e+x",
    "a 1_0x",
    "a 0x10x"
  ]

  for value <- @values do
    test "srcset=#{inspect(value)} is rewritten to the bytes ammonia writes" do
      options = SanitizerCases.clean(add_tags: ["img"], add_generic_attributes: ["srcset"])
      html = ~s|<img srcset="#{unquote(value)}">|
      assert SanitizerCases.sanitize(html, options) == Reference.sanitized(html, options)
    end
  end

  test "a srcset with a relative URL is dropped under url_relative: :deny" do
    options = SanitizerCases.clean(add_generic_attributes: ["srcset"], url_relative: :deny)
    assert SanitizerCases.sanitize(~s|<img srcset="https://a/1 1x, two 2x">|, options) == "<img>"
  end

  test "a srcset without a relative URL is kept under url_relative: :deny" do
    options = SanitizerCases.clean(add_generic_attributes: ["srcset"], url_relative: :deny)

    assert SanitizerCases.sanitize(~s|<img srcset="https://a/1 1x, https://a/2 2x">|, options) ==
             ~s|<img srcset="https://a/1 1x, https://a/2 2x">|
  end

  for html <- [~s|<img srcset="https://a/1 1x, two 2x">|, ~s|<img srcset="https://a/1 1x, https://a/2 2x">|, ~s|<img srcset="javascript:x 1x">|] do
    test "#{html} under url_relative: :deny gives ammonia's bytes" do
      options = SanitizerCases.clean(add_generic_attributes: ["srcset"], url_relative: :deny)
      assert SanitizerCases.sanitize(unquote(html), options) == Reference.sanitized(unquote(html), options)
    end
  end
end
