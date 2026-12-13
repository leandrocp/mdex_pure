defmodule MDExPure.PropertyTest do
  # Random documents: mdex_pure renders the HTML and builds the document mdex_native does.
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

  @inline_pieces ~w(* * * _ _ ** __ *** [ [ ] ] \( \) ! ![ ` ` `` ``` \\ \\ < > & " ' : / ; # - = ? @ . a b c foo é £ „ ¡ € 　) ++
                   [" ", " ", " ", "\n", "\n", "  \n", "\\\n", " \n ", "\r\n", "  \r\n", "\\\r\n", "\n\t", "\n> ", "\u00A0", "\0", "&amp;"] ++
                   ["&#35;", "&#x22;", "&copy", "&nbsp;", "&ThisIsNotDefined;", "http://x.y", "<http://x.y>", "<a@b.c>", "<!--", "-->", "<!-->"] ++
                   ["<!--->", "<![CDATA[", "]]>", "<?", "?>", "<!X ", "<a href=\"x\">", "<a b='c'", "</a>", "<b>", "[foo]", "[bar]", "[Foo]"] ++
                   ["[]", "[foo][bar]", "(/u)", "(/u \"t\")", "(</u v> 't')", "(/u (t))", "](", "](<", "\\]", "\\[", "\\*", "\\\"", "\\(", "\\)"] ++
                   ["[ẞ]", "[ss]", "]: /u\n", "[x]: <y> 'z'\n"]

  # What the paragraph starts with: nothing, a container or link reference definitions.
  @paragraph_starts ["", "", "> ", "- ", "  ", "# ", "[foo]: /url 'title'\n\n", "[foo]: /url\n[bar]: <b ar> (ti\\)tle)\n\n"] ++
                      ["[SS]: /sharp\n\n[fOO]: </first>\n[foo]: /second\n\n"]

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
            unsafe <- boolean(),
            max_runs: 1_000
          ) do
      assert_same_as_reference(Enum.join(lines), render: [unsafe: unsafe])
    end
  end

  property "paragraphs made of inline delimiters" do
    check all(
            start <- member_of(@paragraph_starts),
            pieces <- list_of(member_of(@inline_pieces), min_length: 1, max_length: 30),
            ending <- member_of(["", "\n"]),
            unsafe <- boolean(),
            max_runs: 1_000
          ) do
      assert_same_as_reference(IO.iodata_to_binary([start, pieces, ending]), render: [unsafe: unsafe])
    end
  end

  defp assert_same_as_reference(markdown, options) do
    {:ok, reference_html} = MDExNative.Comrak.markdown_to_html(markdown, options)
    {:ok, reference_document} = MDExNative.Comrak.parse_document(markdown, options)

    assert MDExPure.markdown_to_html(markdown, options) == {:ok, reference_html}
    assert MDExPure.parse_document(markdown, options) == {:ok, Fixtures.to_pure(reference_document)}
  end
end
