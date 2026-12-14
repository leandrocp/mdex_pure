# ex_fuzz needs Elixir 1.16, so mix.exs leaves it out on Elixir 1.15.
if Code.ensure_loaded?(ExFuzz) do
  defmodule MDExPure.FuzzTest do
    # Coverage-guided fuzzing: `mix fuzz test/fuzz_test.exs:"fuzz mdex_pure matches mdex_native"`
    # mutates Markdown toward the branches of the parser that earlier inputs did not reach, and
    # stops at the first document mdex_pure renders or builds differently from mdex_native, or
    # that takes longer than the timeout. It saves that input to test/fixtures/fuzz/, which
    # `mix test` replays with the seeds below.
    use ExUnit.Case, async: true
    use ExFuzz

    alias MDExPure.Test.Fixtures

    # The options test/property_test.exs varies.
    @parse_flags [:smart, :escaped_char_spans, :ignore_setext, :leave_link_reference_definitions, :sourcepos_chars, :relaxed_autolinks]
    @render_flags [:unsafe, :escape, :hardbreaks, :sourcepos, :github_pre_lang, :full_info_string, :gfm_quirks, :compact_html, :escaped_char_spans] ++
                    [:ignore_empty_links, :figure_with_caption]
    @extensions [:strikethrough, :table]

    @none List.duplicate(false, length(@parse_flags ++ @render_flags ++ @extensions))
    @all List.duplicate(true, length(@parse_flags ++ @render_flags ++ @extensions))

    @tag timeout: 2_000
    fuzz "mdex_pure matches mdex_native",
         markdown <- string(),
         flags <- fixed_list(for _ <- @parse_flags ++ @render_flags ++ @extensions, do: boolean()),
         default_info_string <- member_of([nil, "rs", " x y "]),
         seeds: [
           {"# h\n\n> - a *b* [l](/u 't')\n", @none, nil},
           {"[foo]: /url 'title'\n\n[foo] ![i](s) <http://x.y>\n", @none, nil},
           {"```rs\ncode\n```\n\n    indented\n", @all, "rs"},
           {"~~s~~ **x** `c` \"q\" -- ...\n- a\n\n  b\n", @all, nil},
           {"<div>\nx\n</div>\n&amp; a  \nb\\\nc\n", @all, nil},
           {"a\n===\n1. x\n2) y\n***\n", @none, " x y "},
           {"p\\|q\n| a | b |\n|:-|-:|\n| c\\|d | `e\\|f` | g |\n| h\n\n> x\n", @all, nil}
         ] do
      {parse, rest} = Enum.split(flags, length(@parse_flags))
      {render, extension} = Enum.split(rest, length(@render_flags))

      options = [
        extension: Enum.zip(@extensions, extension),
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
end
