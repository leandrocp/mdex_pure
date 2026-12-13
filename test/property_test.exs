defmodule MDExPure.PropertyTest do
  # Random documents under random options: mdex_pure renders the HTML and builds
  # the document mdex_native does, with every source position.
  #
  # The documents are made of the pieces that decide how CommonMark reads a
  # line and a paragraph, so that most of them are valid in more than one way
  # until the next piece settles it, which the spec examples cover thinly.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias MDExPure.Test.Fixtures

  @line_starts ["", " ", "  ", "   ", "    ", "\t", "> ", ">", ">  ", " > ", ">\t", "- ", "* ", "+ ", "-\t", "  - ", "    - ", "1. ", "2) ", "10. "] ++
                 ["1.  ", "   1. ", "- > ", "> - "]

  # Halves of inlines that span lines: their source positions depend on what each line lost at its start.
  @line_contents ["a", "b c", "", " ", "# h", "## h ##", "#", "###### x", "####### x", "===", "---", "***", "_ _ _", "- - -", "* * *", "```", "````"] ++
                   ["~~~", "``` rs", "    code", "\tcode", "<div>", "</div>", "<!-- c", "-->", "<?p", "?>", "<pre>", "</pre>", "<a b>", "<x"] ++
                   ["[r]: /u", "[r]: /u 't'", "[r]:", "/u2 \"t2\"", "[r]", "[x][r]", "*e*", "**s**", "`c`", "a  ", "a\\", "&amp;", "<b>"] ++
                   ["http://x.y", "1.", "2.", "-", "+", "=", "--", "==", "a\r", "\\# no", "![i](s)", "[l](d 't')", "<http://a.b>", "a|b"] ++
                   ["\u00A0x", "é"] ++
                   ["`a", "b`", "``x", "y``", "[l](", "/u)", "[l](/u", "'t')", "<a", "b>", "href='x'", "*a", "b*", "**a", "b**", "_é", "é_"] ++
                   ["[r][", "r]", "![i", "](s)", "a  \t", "\tb", "é `c", "d` é", "\\", "<!--", "x -->", "x #", "*a  ", "[a *b", "c* d]"] ++
                   ["é*é*é", "[é](é)"]

  @line_endings ["\n", "\n", "\n", "\r\n", "\r\n", "\r", "\n\n", ""]

  # For `parse: [smart: true]`.
  # For the extensions.
  @inline_pieces ~w(* * * _ _ ** __ *** [ [ ] ] \( \) ! ![ ` ` `` ``` \\ \\ < > & " ' : / ; # - = ? @ . a b c foo é £ „ ¡ € 　) ++
                   [" ", " ", " ", "\n", "\n", "  \n", "\\\n", " \n ", "\r\n", "  \r\n", "\\\r\n", "\n\t", "\n> ", "\u00A0", "\0", "&amp;"] ++
                   ["&#35;", "&#x22;", "&copy", "&nbsp;", "&ThisIsNotDefined;", "http://x.y", "<http://x.y>", "<a@b.c>", "<!--", "-->", "<!-->"] ++
                   ["<!--->", "<![CDATA[", "]]>", "<?", "?>", "<!X ", "<a href=\"x\">", "<a b='c'", "</a>", "<b>", "[foo]", "[bar]", "[Foo]"] ++
                   ["[]", "[foo][bar]", "(/u)", "(/u \"t\")", "(</u v> 't')", "(/u (t))", "](", "](<", "\\]", "\\[", "\\*", "\\\"", "\\(", "\\)"] ++
                   ["[ẞ]", "[ss]", "]: /u\n", "[x]: <y> 'z'\n"] ++
                   ["\"", "'", "'", "--", "---", "..", "...", "<<", ">>", "\\'", "\\-"] ++
                   ["~", "~", "~~", "~~", "~~~", "\\~"]

  # What the paragraph starts with: nothing, a container or link reference definitions.
  @paragraph_starts ["", "", "> ", "- ", "  ", "# ", "[foo]: /url 'title'\n\n", "[foo]: /url\n[bar]: <b ar> (ti\\)tle)\n\n"] ++
                      ["[SS]: /sharp\n\n[fOO]: </first>\n[foo]: /second\n\n"]

  # The options that change how CommonMark is parsed and rendered, each on in one document out of four.
  @parse_flags [:smart, :escaped_char_spans, :ignore_setext, :leave_link_reference_definitions, :sourcepos_chars, :relaxed_autolinks]
  @render_flags [:unsafe, :escape, :hardbreaks, :sourcepos, :github_pre_lang, :full_info_string, :gfm_quirks, :compact_html, :escaped_char_spans] ++
                  [:ignore_empty_links, :figure_with_caption]

  # The extensions that are ported, each on in one document out of two.
  @extensions [:strikethrough]

  defp options do
    gen all(
          extension <- fixed_list(for key <- @extensions, do: tuple({constant(key), boolean()})),
          parse <- flags(@parse_flags),
          default_info_string <- member_of([nil, nil, "rs", " x y ", " "]),
          render <- flags(@render_flags)
        ) do
      [extension: extension, parse: [default_info_string: default_info_string] ++ parse, render: render]
    end
  end

  defp flags(keys), do: fixed_list(for key <- keys, do: tuple({constant(key), frequency([{3, constant(false)}, {1, constant(true)}])}))

  property "documents made of block starts" do
    line =
      gen all(
            starts <- list_of(member_of(@line_starts), max_length: 3),
            content <- member_of(@line_contents),
            ending <- member_of(@line_endings)
          ) do
        IO.iodata_to_binary([starts, content, ending])
      end

    check all(
            lines <- list_of(line, min_length: 1, max_length: 9),
            options <- options(),
            max_runs: 1_000
          ) do
      assert_same_as_reference(Enum.join(lines), options)
    end
  end

  property "paragraphs made of inline delimiters" do
    check all(
            start <- member_of(@paragraph_starts),
            pieces <- list_of(member_of(@inline_pieces), min_length: 1, max_length: 30),
            ending <- member_of(["", "\n"]),
            options <- options(),
            max_runs: 1_000
          ) do
      assert_same_as_reference(IO.iodata_to_binary([start, pieces, ending]), options)
    end
  end

  defp assert_same_as_reference(markdown, options) do
    {:ok, reference_html} = MDExNative.Comrak.markdown_to_html(markdown, options)
    {:ok, reference_document} = MDExNative.Comrak.parse_document(markdown, options)

    assert MDExPure.markdown_to_html(markdown, options) == {:ok, reference_html}
    assert {:ok, document} = MDExPure.parse_document(markdown, options)
    assert document == Fixtures.to_pure(reference_document)
    assert MDExPure.document_to_html(document, options) == {:ok, reference_html}
  end
end
