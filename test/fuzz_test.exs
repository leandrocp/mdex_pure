defmodule MDExPure.FuzzTest do
  use ExUnit.Case, async: true
  use ExFuzz

  alias MDExPure.Test.Fixtures

  @parse_flags [:smart, :escaped_char_spans, :ignore_setext, :leave_link_reference_definitions, :sourcepos_chars, :relaxed_autolinks] ++
                 [:relaxed_tasklist_matching, :tasklist_in_table, :leave_footnote_definitions]
  @render_flags [:unsafe, :escape, :hardbreaks, :sourcepos, :github_pre_lang, :full_info_string, :gfm_quirks, :compact_html, :escaped_char_spans] ++
                  [:ignore_empty_links, :figure_with_caption, :tasklist_classes]
  @extensions [:strikethrough, :table, :autolink, :tasklist, :tagfilter, :footnotes]

  @none List.duplicate(false, length(@parse_flags ++ @render_flags ++ @extensions))
  @all List.duplicate(true, length(@parse_flags ++ @render_flags ++ @extensions))

  @tag timeout: 2_000
  fuzz "mdex_pure matches mdex_native",
       markdown <- string(),
       flags <- fixed_list(for _ <- @parse_flags ++ @render_flags ++ @extensions, do: boolean()),
       default_info_string <- member_of([nil, "rs", " x y "]),
       front_matter_delimiter <- member_of([nil, "---"]),
       seeds: [
         {"# h\n\n> - a *b* [l](/u 't')\n", @none, nil, nil},
         {"[foo]: /url 'title'\n\n[foo] ![i](s) <http://x.y>\n", @none, nil, nil},
         {"```rs\ncode\n```\n\n    indented\n", @all, "rs", nil},
         {"~~s~~ **x** `c` \"q\" -- ...\n- a\n\n  b\n", @all, nil, nil},
         {"<div>\nx\n</div>\n&amp; a  \nb\\\nc\n", @all, nil, nil},
         {"a\n===\n1. x\n2) y\n***\n", @none, " x y ", nil},
         {"p\\|q\n| a | b |\n|:-|-:|\n| c\\|d | `e\\|f` | g |\n| h\n\n> x\n", @all, nil, nil},
         {"www.a.b/c_(d). http://x.y&amp; mailto:a@b.cc \\.x@y.zz ''q&#64;r.ss\n| a\\|b@c.dd |\n|-|\n", @all, nil, nil},
         {"- [x] a\n- [ ] b@c.dd\n- [~]\n  d\n1. [X]\n\n| [x] | [ ] |\n|-|-|\n| [é] | [x] e |\n", @all, nil, nil},
         {"<title>a</title> <b> <script/> <xmp >\n\n<div>\n<style>x</style><iframe src='y'>\n</div>\n- <textarea>\n", @all, nil, nil},
         {"a[^1] b[^x] c[^1] ![^1]\n\n[^x]: X[^1]\n    [^n]: nested[^x]\n\n[^1]: one\n\n    two\n[^1]: dup\n> [^q]: q\n", @all, nil, nil},
         {"a[^1] b[^x] c[^1]\n\n[^x]: X[^1]\n\n[^1]: one\n\n    two\n[^unused]: u\n", @none, nil, nil},
         {"---\na: b\n[r]: /u\n---\n\n# h [r]\n\n---\n", @none, nil, "---"}
       ] do
    {parse, rest} = Enum.split(flags, length(@parse_flags))
    {render, extension} = Enum.split(rest, length(@render_flags))

    options = [
      extension: [front_matter_delimiter: front_matter_delimiter] ++ Enum.zip(@extensions, extension),
      parse: [default_info_string: default_info_string] ++ Enum.zip(@parse_flags, parse),
      render: Enum.zip(@render_flags, render)
    ]

    {:ok, reference_html} = MDExNative.Comrak.markdown_to_html(markdown, options)
    {:ok, reference_document} = MDExNative.Comrak.parse_document(markdown, options)

    assert MDExPure.markdown_to_html(markdown, options) == {:ok, reference_html}
    assert {:ok, document} = MDExPure.parse_document(markdown, options)
    assert document == Fixtures.to_pure(reference_document)
    assert MDExPure.document_to_html(document, options) == {:ok, reference_html}
  end
end
