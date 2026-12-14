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
                 ["1.  ", "   1. ", "- > ", "> - "] ++
                 ["-\v", "*\f", "1.\v", "2)\f", "\v", "\f", ">\v", "- \v", "#\v"] ++
                 ["-# ", "-#", "-#\t", "   -# ", ">-# ", ">>", "> >", ">>>", ">>>", ">>>>", ">>> ", "   >>>", ">>> [!NOTE]", ">>>> [!tip] "] ++
                 [": ", ": ", ": ", "~ ", ":", ":\t", ":   ", ":     ", "  : ", "    : "]

  # For the four math options.
  @math_lines ["$$", "$$", "$$ ", "$$\t", "$$a", "a$$", "$$$", "$a$ $$b$$", "\\[", "x\\]", "\\(a", "b\\) c", "$`a", "b`$", "$x", "y$ z"] ++
                ["```math", "``` math m", "~~~math"]
  @math_pieces ["$", "$", "$", "$$", "$$", "$$$", "\\$", "\\\\", "\\(", "\\(", "\\)", "\\)", "\\[", "\\]", "$`", "`$", "$``", "``$"] ++
                 ["1", "2", "\t", "x^2"]

  # Halves of inlines that span lines: their source positions depend on what each line lost at its start.
  # A vertical tab and a form feed are in the pieces because comrak's `isspace` has neither.
  @line_contents ["a", "b c", "", " ", "# h", "## h ##", "#", "###### x", "####### x", "===", "---", "***", "_ _ _", "- - -", "* * *", "```", "````"] ++
                   ["~~~", "``` rs", "    code", "\tcode", "<div>", "</div>", "<!-- c", "-->", "<?p", "?>", "<pre>", "</pre>", "<a b>", "<x"] ++
                   ["[r]: /u", "[r]: /u 't'", "[r]:", "/u2 \"t2\"", "[r]", "[x][r]", "*e*", "**s**", "`c`", "a  ", "a\\", "&amp;", "<b>"] ++
                   ["http://x.y", "1.", "2.", "-", "+", "=", "--", "==", "a\r", "\\# no", "![i](s)", "[l](d 't')", "<http://a.b>", "a|b"] ++
                   ["\u00A0x", "é"] ++
                   ["`a", "b`", "``x", "y``", "[l](", "/u)", "[l](/u", "'t')", "<a", "b>", "href='x'", "*a", "b*", "**a", "b**", "_é", "é_"] ++
                   ["[r][", "r]", "![i", "](s)", "a  \t", "\tb", "é `c", "d` é", "\\", "<!--", "x -->", "x #", "*a  ", "[a *b", "c* d]"] ++
                   ["é*é*é", "[é](é)"] ++
                   ["a\v", "\fb", "# h #\v", "## h\f", "```\vrs\f", "``` rs\vm", "~~~\f", "===\v", "---\f", "[r]:\v/u", "[r]: /u\f't'", "<div\v>"] ++
                   ["| a | b |", "|a|b", "a | b", "-|-", "| - | - |", ":-|-:", "|-", "| c", "a\\|b", "| `x\\|y` |"] ++
                   [
                     "[x] a",
                     "[ ] b",
                     "[x]",
                     "[ ]",
                     "[X] *c*",
                     "[~] d",
                     "[é]",
                     "[x]e",
                     "[x]\\. f",
                     "[x] \\. g",
                     "\\[x] h",
                     "[xx] i",
                     "[x] a@b.cc",
                     "[ ] x\\|y"
                   ] ++
                   ["| [x] | [ ] |", "[&#120;] j", "[x] [x] k"] ++
                   ["<title>", "</script>", "<xmp/>", "<style a='b'>", "<TEXTAREA>x</textarea><b><iframe>", "<plaintext", "a <noembed> <noframes/> b"] ++
                   [
                     "[^a]: n",
                     "[^b]:",
                     "[^a]: [^b] m",
                     "[^A]:\to",
                     "[^c d]: no",
                     "[^é]: [^é]",
                     "x[^a] y[^b]",
                     "[^a][^a] [^é]",
                     "    [^b]: nested",
                     "    more [^a]"
                   ] ++
                   ["[^a]: | t |", "[^w]: www.a.b"] ++
                   ["---", "---", "--- ", "+++", "+++\t", "a: b"] ++
                   [
                     "# a",
                     "# a",
                     "## A",
                     "# a-1",
                     "a\n===",
                     "a  \nb\\\nc\n---",
                     "#",
                     "# fn-a",
                     "# fnref-a",
                     "# fnref-a-2",
                     "# ΑΣ ΣΑ Σ",
                     "# a [^a] `c`  ",
                     "# <b>x</b> &amp; \"q\" 'r'",
                     "# é_1 İ"
                   ] ++
                   [
                     "> [!NOTE]",
                     "> [!NOTE]",
                     "> [!tip] Title &amp; \\*x*  ",
                     ">[!WARNING]",
                     ">> [!caution]",
                     ">>> [!note]",
                     ">     [!note]",
                     ">      [!note]"
                   ] ++
                   [
                     ">\t[!note]",
                     "> [!important]x",
                     "> [!note",
                     "> [!NOTE] ",
                     "- > [!tip]",
                     "   > [!Note]",
                     "    > [!note]",
                     "> > [!note]",
                     "> [!NOTE]\n> - a\n>\n> b"
                   ] ++
                   ["# h {#a .b c=d}", "# h {#a}{.b}", "h {.x}\n===", "# h{#no}", "# {#only}", "# a {#fn-a} #", "# b {#a} ", "## c {.k}\t{#a"] ++
                   ["```rs {#c .d k=\"v w\"}", "~~~ {.x lang=q data-sourcepos=1}", "``` rs x {#c}", "```{#c}", "```"] ++
                   ["<.a>", "</.a>", "<.a b={c}>", "<A.B x=\"y\"/>", "<%= @a %>", "<% a", "%>", "<%!-- m", "--%>", "{@a}", "{a", "b}"] ++
                   ["<code>{x}", "</code>", "`{c}` {d}", "<pre><code>", "<textarea>{t}", "<script>{s}</script>", "<title x=><code>{q}"]

  @line_endings ["\n", "\n", "\n", "\r\n", "\r\n", "\r", "\n\n", ""]

  # For `parse: [smart: true]`.
  # For the extensions.
  @inline_pieces ~w(* * * _ _ ** __ *** [ [ ] ] \( \) ! ![ ` ` `` ``` \\ \\ < > & " ' : / ; # - = ? @ . a b c foo é £ „ ¡ € 　) ++
                   ["{@a}", "{\"}\"}", "<.a>", "</.a>", "<A.b c={d} />", "<%= e %>", "<%", "%>", "<code>", "</code>", "<CODE x='{'>"] ++
                   ["&lbrace;", "&amp;rbrace;", "<title x=>", "<svg>", "<select>", "<script>", "</script>"] ++
                   [" ", " ", " ", "\n", "\n", "  \n", "\\\n", " \n ", "\r\n", "  \r\n", "\\\r\n", "\n\t", "\n> ", "\u00A0", "\0", "&amp;"] ++
                   ["&#35;", "&#x22;", "&copy", "&nbsp;", "&ThisIsNotDefined;", "http://x.y", "<http://x.y>", "<a@b.c>", "<!--", "-->", "<!-->"] ++
                   ["<!--->", "<![CDATA[", "]]>", "<?", "?>", "<!X ", "<a href=\"x\">", "<a b='c'", "</a>", "<b>", "[foo]", "[bar]", "[Foo]"] ++
                   ["[]", "[foo][bar]", "(/u)", "(/u \"t\")", "(</u v> 't')", "(/u (t))", "](", "](<", "\\]", "\\[", "\\*", "\\\"", "\\(", "\\)"] ++
                   ["[ẞ]", "[ss]", "]: /u\n", "[x]: <y> 'z'\n"] ++
                   ["\"", "'", "'", "--", "---", "..", "...", "<<", ">>", "\\'", "\\-"] ++
                   [
                     ":+1:",
                     ":rocket:",
                     ":tada:",
                     ":-1:",
                     ":e-mail:",
                     ":t-rex:",
                     ":TADA:",
                     ":tada",
                     "tada:",
                     "::",
                     ":x:",
                     ":smile:http://x.y",
                     "http://x.y:100:",
                     ":100",
                     "+1:"
                   ] ++
                   ["~", "~", "~~", "~~", "~~~", "\\~"] ++
                   ["\v", "\f", " \v", "\f ", "\v\n", "\n\f", "(\v/u)", "(/u\f't')", "<a\vb='c'>", "[\vfoo\f]"] ++
                   ["www.", "www.a.b", "http", "ftp", "://", "//", "x.y", "a@b.cc", "x@y.zz", "@", "@", ".", "mailto:", "xmpp:", "+", "{", "}", ","] ++
                   ["&#64;", "&commat;", "\\.", "\u2069", "/p?q=1&r"] ++
                   ["[x]", "[ ]", "[x] ", "[~]\t", "[*]", "[_] "] ++
                   [
                     "`c`{#i .k}",
                     "[l](/u){target=_blank}",
                     "![i](/s 't'){.c width=10 title=q}",
                     "{#x}",
                     "{.a}{.b}",
                     "{k=\"q \\\" r\"}",
                     "{k=&amp;v e=\"&lt;\"}"
                   ] ++
                   ["{k={x ", "{", "}", "{.a\n.b}", "{ID=a class=b K=1 k=2}", "{#\"sp ace\" .\"\" href=/e}", "{k=[foo](/u){ }", "{#é}", "{p=é}"] ++
                   ["<title>", "</title>", "<script src='x'>", "<xmp/>", "<Style>", "<iframe\n>", "<titles>", "<plaintext/ >"] ++
                   [
                     "[^a]",
                     "[^a]",
                     "[^b]",
                     "[^B]",
                     "[^c]",
                     "![^a]",
                     "[^a][b]",
                     "[x][^a]",
                     "[^a](/u)",
                     "[[^a]]",
                     "\\[^a]",
                     "[^]",
                     "[^ a]",
                     "*[^b]*",
                     "[^w]"
                   ]

  # What the paragraph starts with: nothing, a container or link reference definitions.
  @paragraph_starts [
                      "",
                      "",
                      "> ",
                      "- ",
                      "  ",
                      "# ",
                      "---\na: b\n---\n",
                      "\uFEFF---\n---\n\n",
                      "+++\n[foo]: /in\n+++\n",
                      "[foo]: /url 'title'\n\n",
                      "[foo]: /url\n[bar]: <b ar> (ti\\)tle)\n\n"
                    ] ++
                      ["[SS]: /sharp\n\n[fOO]: </first>\n[foo]: /second\n\n"] ++
                      ["[^a]: n\n\n", "[^a]: n [^b]\n[^b]: m [^a]\n[^w]: o\n\n", "[^b]: m\n    [^a]: nested\n[^b]: again\n\n", "[^a]: "]

  # The options that change how CommonMark is parsed and rendered, each on in one document out of four.
  @parse_flags [:smart, :escaped_char_spans, :ignore_setext, :leave_link_reference_definitions, :sourcepos_chars, :relaxed_autolinks] ++
                 [:relaxed_tasklist_matching, :tasklist_in_table, :leave_footnote_definitions]
  @render_flags [:unsafe, :escape, :hardbreaks, :sourcepos, :github_pre_lang, :full_info_string, :gfm_quirks, :compact_html, :escaped_char_spans] ++
                  [:ignore_empty_links, :figure_with_caption, :tasklist_classes, :attributes]

  # The extensions that are ported, each on in one document out of two.
  @extensions [:strikethrough, :table, :autolink, :tasklist, :tagfilter, :footnotes, :header_id_prefix_in_href, :alerts, :shortcodes] ++
                [:header_attributes, :fenced_code_attributes, :inline_code_attributes, :link_attributes, :phoenix_heex] ++
                [:subscript, :superscript, :highlight, :insert, :spoiler, :underline, :cjk_friendly_emphasis, :greentext, :subtext] ++
                [:multiline_block_quotes, :description_lists, :math_dollars, :math_dollars_block, :math_latex, :math_code]

  # For `extension: [table: true]`: the cells of a row, what separates them, and the cells of a delimiter row.
  @table_cells ["a", "b c", "", "", " ", "\\|", "`x\\|y`", "*e*", "**s\\|t**", "é", "\\", "\\\\", "`", "[l](/u)", "<b>", "&amp;", "a\\", "~~d~~"] ++
                 ["\t", "  ", "[r]", "é\\|é", "x\\|", "\\|\\|", "_e\\|_", "\\\\|", ":-", "---"] ++
                 ["a@b.cc", "x\\|y@z.ww", "x@y.zz ''--\\|a&#64;b.cc", "www.a.b\\|c", "http://a.b\\|", "*a@b.cc\\|*", "\\.a@b.cc\\|c@d.ee"] ++
                 ["[x]", "[ ]", "[X]", "[~]", "[x] a", "*[x]*", "[ ]\\|", "\\[x]"]
  @table_separators ["|", "|", " | ", " | ", "| ", " |", "||", "\t|", "|\t"]
  @table_delimiters ["-", "-", "--", "---", ":-", "-:", ":-:", " - ", " :-: ", "-\t"]
  @table_row_starts ["", "|", "| "]
  @table_row_ends ["", "|", " |", "| ", " "]
  @table_line_starts ["", "", "", "", "> ", "- ", "  ", "   ", "    ", "1. ", "\t", ">", "  - "]
  @table_other_lines [
    "",
    "text",
    "a\\|b",
    "[r]: /u",
    "# h",
    "===",
    "---",
    "```",
    "<div>",
    "\\|",
    "x | y",
    "|",
    "||",
    "| |",
    "a  ",
    "c\\",
    "-|-",
    ":-"
  ]

  defp options do
    gen all(
          extension <- fixed_list(for key <- @extensions, do: tuple({constant(key), boolean()})),
          front_matter_delimiter <- member_of([nil, nil, "---", "+++"]),
          header_id_prefix <- member_of([nil, nil, "", "user-content-", "fn-", "fnref-", "<&\"'"]),
          parse <- flags(@parse_flags),
          default_info_string <- member_of([nil, nil, "rs", " x y ", " "]),
          render <- flags(@render_flags),
          alert_style <- member_of([:specific, :specific, :semantic])
        ) do
      [
        extension: [front_matter_delimiter: front_matter_delimiter, header_id_prefix: header_id_prefix] ++ extension,
        parse: [default_info_string: default_info_string] ++ parse,
        render: [alert_style: alert_style] ++ render
      ]
    end
  end

  defp flags(keys), do: fixed_list(for key <- keys, do: tuple({constant(key), frequency([{3, constant(false)}, {1, constant(true)}])}))

  property "documents made of block starts" do
    line =
      gen all(
            starts <- list_of(member_of(@line_starts), max_length: 3),
            content <- member_of(@line_contents ++ @math_lines),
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
            pieces <- list_of(member_of(@inline_pieces ++ @math_pieces), min_length: 1, max_length: 30),
            ending <- member_of(["", "\n"]),
            options <- options(),
            max_runs: 1_000
          ) do
      assert_same_as_reference(IO.iodata_to_binary([start, pieces, ending]), options)
    end
  end

  # A header row and a delimiter row with as many cells, under an optional
  # line of paragraph, then rows with any number of cells and other lines.
  property "tables" do
    row = fn cells, count ->
      gen all(
            start <- member_of(@table_row_starts),
            cells <- list_of(member_of(cells), length: count),
            separators <- list_of(member_of(@table_separators), length: count),
            stop <- member_of(@table_row_ends)
          ) do
        IO.iodata_to_binary([start, cells |> Enum.zip_with(separators, &[&1, &2]) |> List.flatten() |> Enum.drop(-1), stop])
      end
    end

    check all(
            columns <- integer(1..4),
            {container, indent} <- member_of([{"", ""}, {"", ""}, {"> ", "> "}, {"- ", "  "}, {"1. ", "   "}, {"  ", "  "}]),
            preface <- member_of(["", "", "", "text\n", "a\\|b\n", "[r]: /u\n", "x | y\n", "c\\\\\n", "a\\|b@c.dd ''--\\|a&#64;b.cc\n"]),
            header <- row.(@table_cells, columns),
            delimiter <- row.(@table_delimiters, columns),
            header_ending <- member_of(["\n", "\n", "\r\n", "\r"]),
            lines <-
              list_of(
                gen all(
                      start <- member_of(@table_line_starts),
                      content <- one_of([bind(integer(1..5), &row.(@table_cells, &1)), member_of(@table_other_lines)]),
                      ending <- member_of(@line_endings)
                    ) do
                  start <> content <> ending
                end,
                max_length: 6
              ),
            options <- options(),
            max_runs: 1_000
          ) do
      preface = if preface == "", do: "", else: preface <> indent
      assert_same_as_reference(IO.iodata_to_binary([container, preface, header, header_ending, indent, delimiter, "\n", lines]), options)
    end
  end

  @heex_names [".a", ".a", ".button", "A", "A", "A.B", "A.b", "Mod.Sub.fun", ".a-b", ".é", "A.", ".A", "a", "div", ":slot", ".a.b", "Aé"]
  @heex_attributes ["", "", "", " x", " x=\"y\"", " x='>'", " x={@y}", " x={%{a: \"}\"}}", " x=\"\\\"\"", " y='it''s'", "\n  for={@f}", " {@rest}"] ++
                     [" x=\"/>\"", " -", " %"]
  @heex_expressions ["{@a}", "{a}", "{", "}", "{{a}}", "{\"}\"}", "{'}'}", "{a\nb}", "{\"\\\"}\"}", "{ %{a: 1} }", "{a > b}", "{-}", "{%}"]
  @heex_directives ["<%= @a %>", "<% a %>", "<%", "%>", "<%# c %>", "<%#", "<%!-- m --%>", "<%!--", "--%>", "<%!", "<%!-", "<%= \"%>\" %>"] ++
                     ["<%= if a do %>", "<% end %>", "<%=\n a\n%>", "<%-", "<%%", "<%>", "<%# a\nb %>", "<%!-- a\n\nb --%>", "-%>", "--", "-"]
  @heex_text ["text", "a", " ", " ", "*e*", "`c {x}`", "[l](/u)", "<b>", "<a@b.c>", "<http://x.y>", "\\{", "\\<", "&lt;", "é", "\"", "'", ">", "<"] ++
               ["<<", "\\", "|", "www.a.b", "![i](/s)", "<code>", "</code>", "<pre>{p}</pre>", "&amp;lbrace;"]
  @heex_line_starts ["", "", "", "", "  ", "\t", " \t", "    ", "> ", "- ", "  - ", "# ", "1. ", "\uFEFF"]
  @heex_line_endings ["\n", "\n", "\n", "\n\n", "\r\n", " \n", "  \n", "\\\n"]
  @heex_other_lines [
                      "\n",
                      "text\n",
                      "  indented\n",
                      "\ttab\n",
                      "| a | {b} |\n| - | - |\n| <.c> | <%= d %> |\n",
                      "```\n{x}\n```\n",
                      "- item\n",
                      "> quote\n"
                    ] ++
                      ["===\n", "---\n", "<div>\n", "[r]: /u\n"]

  @delimiter_runs ["~", "~", "~~", "~~", "~~~", "^", "^", "^^", "^^^", "=", "==", "==", "===", "====", "+", "++", "++", "+++", "|", "||", "||"] ++
                    ["|||", "||||", "_", "__", "__", "___", "____", "*", "**", "***"]
  @delimiter_texts ["a", "b", "c d", "é", "1", " ", " ", " ", "\n", ".", ",", "!", "(", ")", "\"", "'", "[", "]", "](/u)", "![", "`", "`x`", "\\"] ++
                     ["\\~", "\\^", "\\|", "\\=", "\\+", "<b>", "&amp;", "好", "日本", "。", "「", "」", "\u2018", "\u201C", "\u201D", "\uFE00", "\uFE01"] ++
                     ["\uFE0E", "\uFE0F", "\u{E0100}", "\u3000", "\u00A0", "한", "ｱ", "www.a.b", "a@b.cc", ":x:", "--", "..."]
  @delimiter_starts ["", "", "", "> ", "- ", "# ", "| a | b |\n| - | - |\n| ", "x | y\n- | -\n", "a | b\n-|-\n| c ", "![", "["]
  @delimiter_extensions [:strikethrough, :subscript, :superscript, :highlight, :insert, :spoiler, :underline, :cjk_friendly_emphasis]

  property "delimiter runs of the inline extensions" do
    text = list_of(frequency([{2, member_of(@delimiter_runs)}, {3, member_of(@delimiter_texts)}]), min_length: 1, max_length: 24)

    check all(
            start <- member_of(@delimiter_starts),
            first <- text,
            ending <- one_of([member_of(["", "\n", "](/u)\n"]), map(text, &[" |\n| ", &1, " |\n"])]),
            enabled <-
              fixed_list(for key <- @delimiter_extensions, do: tuple({constant(key), frequency([{1, constant(false)}, {3, constant(true)}])})),
            options <- options(),
            max_runs: 1_000
          ) do
      options = Keyword.update!(options, :extension, &Keyword.merge(&1, enabled))
      assert_same_as_reference(IO.iodata_to_binary([start, first, ending]), options)
    end
  end

  property "HEEx templates" do
    opening =
      gen all(
            name <- member_of(@heex_names),
            attributes <- list_of(member_of(@heex_attributes), length: 2),
            ending <- member_of([">", ">", ">", "/>", " />", "", "\n>"])
          ) do
        IO.iodata_to_binary(["<", name, attributes, ending])
      end

    closing = gen(all(name <- member_of(@heex_names), ending <- member_of([">", ">", ">", "", " >"]), do: "</" <> name <> ending))
    piece = one_of([opening, closing, member_of(@heex_expressions), member_of(@heex_directives), member_of(@heex_text)])

    line =
      gen all(
            start <- member_of(@heex_line_starts),
            pieces <- list_of(piece, min_length: 1, max_length: 5),
            separator <- member_of(["", "", " "]),
            ending <- member_of(@heex_line_endings)
          ) do
        start <> Enum.join(pieces, separator) <> ending
      end

    check all(
            lines <- list_of(frequency([{4, line}, {1, member_of(@heex_other_lines)}]), min_length: 1, max_length: 7),
            options <- options(),
            phoenix_heex <- frequency([{9, constant(true)}, {1, constant(false)}]),
            max_runs: 1_000
          ) do
      assert_same_as_reference(Enum.join(lines), put_in(options, [:extension, :phoenix_heex], phoenix_heex))
    end
  end

  @html_names ~w(code CODE Code pre b a div span li br img input select textarea title plaintext script style iframe xmp noembed noframes) ++
                ~w(noscript svg math desc foreignObject mi mo annotation-xml font p template frameset keygen option code7 x-y table)
  @html_attributes ["", "", "", " x", " x=", " x=>", " x=1", " x='a>{b}'", " x=\"{q}\"", " color=red", " SIZE", " encoding=text/html", " encoding"] ++
                     [" encoding='application/xhtml+xml'", "/", " /", " x/", " =", " a b", " a = b", " a='", " x=y/"]
  @html_text ["{a}", "}", "{", " ", "t", "&amp;lbrace;", "&amp;rbrace;", "&lbrace;", "\n", "-", "--", "!", ">", "<", "</", "<!", "<?", "]]>", "]"] ++
               ["\"", "'", "=", "/", "<!--", "-->", "--!>", "<!-->", "<!--->", "<![CDATA[", "<!DOCTYPE html>", "<!doctype", "<?php", "</>", "</ x>"] ++
               ["<script", "</script", "<!--<script>", "</script >", "</script/>", "</SCRIPT>", "</title>", "</textarea>", "</style>", "</tit"] ++
               [
                 "</code>",
                 "</code",
                 "<code>",
                 "<code",
                 "<code >",
                 "<code/>",
                 "<svg><desc>",
                 "<math><mi>",
                 "<xmp x=>",
                 "<script x=>",
                 "<plaintext x=>"
               ]

  property "braces of code elements in raw HTML under phoenix_heex" do
    start_tag =
      gen all(name <- member_of(@html_names), attributes <- member_of(@html_attributes), ending <- member_of([">", ">", ">", "", " "])) do
        "<" <> name <> attributes <> ending
      end

    end_tag =
      gen all(name <- member_of(@html_names), attributes <- member_of(["", "", " ", " x", "/"]), ending <- member_of([">", ">", ">", ""])) do
        "</" <> name <> attributes <> ending
      end

    check all(
            pieces <- list_of(frequency([{3, start_tag}, {2, end_tag}, {4, member_of(@html_text)}]), min_length: 1, max_length: 24),
            phoenix_heex <- frequency([{9, constant(true)}, {1, constant(false)}]),
            max_runs: 2_000
          ) do
      html = Enum.join(pieces)
      options = [extension: [phoenix_heex: phoenix_heex]]
      reference = MDExNative.Comrak.document_to_html(%MDExNative.Comrak.Document{nodes: [%MDExNative.Comrak.Raw{literal: html}]}, options)

      assert {html, MDExPure.document_to_html(%MDExPure.Document{nodes: [%MDExPure.Raw{literal: html}]}, options)} == {html, reference}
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
