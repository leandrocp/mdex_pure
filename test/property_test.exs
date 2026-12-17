defmodule MDExPure.PropertyTest do
  # Random documents under random options: mdex_pure renders the HTML and builds
  # the document mdex_native does, with every source position.
  #
  # The documents are made of the pieces that decide how CommonMark reads a
  # line and a paragraph, so that most of them are valid in more than one way
  # until the next piece settles it, which the spec examples cover thinly.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias MDExPure.Test.Reference

  @seed 1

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
                  [:ignore_empty_links, :figure_with_caption, :tasklist_classes, :attributes, :grid_table_widths, :prefer_fenced] ++
                  [:experimental_minimize_commonmark]

  # The extensions that are ported, each on in one document out of two.
  @extensions [:strikethrough, :table, :autolink, :tasklist, :tagfilter, :footnotes, :header_id_prefix_in_href, :alerts, :shortcodes] ++
                [:header_attributes, :fenced_code_attributes, :inline_code_attributes, :link_attributes, :phoenix_heex] ++
                [:subscript, :superscript, :highlight, :insert, :spoiler, :underline, :cjk_friendly_emphasis, :greentext, :subtext] ++
                [:multiline_block_quotes, :description_lists, :math_dollars, :math_dollars_block, :math_latex, :math_code, :grid_table] ++
                [
                  :wikilinks_title_after_pipe,
                  :wikilinks_title_before_pipe,
                  :wikilinks_ignore_embeds,
                  :ofm_callouts,
                  :ofm_comments,
                  :inline_footnotes,
                  :ofm_block_ids,
                  :block_directive
                ]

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
          image_url_rewriter <- member_of([nil, nil, nil, "{@url}", "https://r.example/?u={@url}", "<&\"' {@url}{@url}", ""]),
          link_url_rewriter <- member_of([nil, nil, nil, "{@url}", "https://r.example/?u={@url}", "<&\"' {@url}{@url}", ""]),
          parse <- flags(@parse_flags),
          default_info_string <- member_of([nil, nil, "rs", " x y ", " "]),
          render <- flags(@render_flags),
          alert_style <- member_of([:specific, :specific, :semantic]),
          grid_table_width_unit <- member_of([:percent, :percent, :ch]),
          width <- member_of([0, 0, 0, 1, 12, 40, 80]),
          list_style <- member_of([:dash, :dash, :plus, :star]),
          ol_width <- member_of([0, 0, 3, 6, 20])
        ) do
      [
        extension:
          [front_matter_delimiter: front_matter_delimiter, header_id_prefix: header_id_prefix] ++
            [image_url_rewriter: image_url_rewriter, link_url_rewriter: link_url_rewriter] ++ extension,
        parse: [default_info_string: default_info_string] ++ parse,
        render:
          [alert_style: alert_style, grid_table_width_unit: grid_table_width_unit, width: width, list_style: list_style, ol_width: ol_width] ++
            render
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
            max_runs: 1_000,
            initial_seed: @seed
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
            max_runs: 1_000,
            initial_seed: @seed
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
            max_runs: 1_000,
            initial_seed: @seed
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
            max_runs: 1_000,
            initial_seed: @seed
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
            max_runs: 1_000,
            initial_seed: @seed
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
            max_runs: 2_000,
            initial_seed: @seed
          ) do
      html = Enum.join(pieces)
      options = [extension: [phoenix_heex: phoenix_heex]]
      reference = Reference.document_to_html(%MDExPure.Document{nodes: [%MDEx.Raw{literal: html}]}, options)

      assert {html, MDExPure.document_to_html(%MDExPure.Document{nodes: [%MDEx.Raw{literal: html}]}, options)} == {html, reference}
    end
  end

  # For `extension: [grid_table: true]`: what a cell holds on one line, the
  # lines of a cell that holds a block of two lines or more, and what is around a table.
  @grid_cell_lines ["a", "b", "c", "", "", " ", "*e*", "**s**", "`c`", "- x", "- y", "1. z", "> q", "# h", "[r]", "[r]: /u", "x\\", "é", "日", "日本"] ++
                     [
                       "e\u0301",
                       "---",
                       "===",
                       "+",
                       "|",
                       "+-+",
                       "|x|",
                       "<b>",
                       "```",
                       "~~~",
                       "[^1]",
                       "[^1]: n",
                       ": d",
                       "$$",
                       "|a|b|",
                       "|-|-|",
                       "  i",
                       "    c"
                     ] ++
                     ["- [x] t", ">", "-", "a  ", "&amp;", "<div>", "T", ">>>", "www.a.b"]
  @grid_cell_blocks [["+-+", "|x|", "+-+"], ["+--+", "|a |", "+==+", "|b |", "+--+"], ["```", "x", "```"], ["- a", "  b"], ["- a", "", "- b"]] ++
                      [["a", "b"], ["a\\", "b"], ["a  ", "b"], ["> a", "> b"], ["[r]: /u", "", "[r]"], ["1. a", "2. b"], ["a", "==="]] ++
                      [["|a|b|", "|-|-|", "|c|d|"], ["T", ": d"], ["[^1]: n", "", "x[^1]"], ["<div>", "x", "</div>"], ["a", "", "b"], ["*a", "b*"]] ++
                      [["`a", "b`"], ["- [x] t", "- [ ] u"], ["$$", "x", "$$"], ["**a", "b\\", "c**"], ["[a", "b](u)"], ["  a", "  b"], ["日", "本"]] ++
                      [["- a", "- +-+", "  |b|", "  +-+"], ["+---+", "| a |", "+---+", "", "x"]]
  @grid_containers [
                     {"", ""},
                     {"", ""},
                     {"", ""},
                     {"", ""},
                     {"> ", "> "},
                     {"- ", "  "},
                     {"1. ", "   "},
                     {"  ", "  "},
                     {"   ", "   "},
                     {"    ", "    "}
                   ] ++
                     [{"> - ", ">   "}, {">", ">"}, {"\t", "\t"}, {"- ", "- "}, {"> ", ""}, {"- ", ""}, {"", " "}]
  @grid_before [
    "",
    "",
    "",
    "para\n",
    "\n",
    "| a | b |\n|---|---|\n",
    "- item\n",
    "[r]: /u\n",
    "# h\n",
    "```\n",
    "> q\n",
    "p\n\n",
    "[^1]: n\n\n",
    "T\n"
  ]
  @grid_after [
                "",
                "",
                "",
                "para\n",
                "\npara\n",
                "+---+\n",
                "| x |\n",
                "[r] [l] [^1]\n",
                "  \n",
                "> q\n",
                "- i\n",
                "===\n",
                "---\n",
                ": d\n",
                "\n[l]: /v\n"
              ] ++
                ["+ x\n", "|---|\n"]

  # A grid of one to four columns and rows, drawn as comrak expects it, with
  # cells that span and, in one table out of six, one character that is
  # changed, removed or added, which makes most of those tables invalid.
  property "grid tables" do
    cell = fn width, height ->
      lines =
        one_of([
          list_of(member_of(@grid_cell_lines), length: height),
          map(member_of(@grid_cell_blocks), &Enum.take(&1 ++ List.duplicate("", height), height))
        ])

      map(lines, fn lines -> Enum.map(lines, &grid_fit(&1, width)) end)
    end

    border = fn fill, widths ->
      fixed_list(
        for width <- widths do
          frequency([
            {12, constant(String.duplicate(fill, width))},
            {1, constant(":" <> String.duplicate(fill, width - 1))},
            {1, constant(String.duplicate(fill, width - 1) <> ":")},
            {1, constant(grid_fit(":" <> String.duplicate(fill, max(width - 2, 0)) <> ":", width))},
            {2, map(member_of(@grid_cell_lines), &grid_fit(&1, width))}
          ])
        end
      )
    end

    table =
      gen all(
            widths <- list_of(member_of([1, 2, 3, 3, 4, 5, 5, 7, 9]), min_length: 1, max_length: 4),
            heights <- list_of(member_of([0, 1, 1, 1, 2, 2, 3, 3, 4, 5]), min_length: 1, max_length: 4),
            cells <- fixed_list(for height <- heights, do: fixed_list(for width <- widths, do: cell.(width, height))),
            top <- border.("-", widths),
            borders <- fixed_list(for _ <- heights, do: bind(frequency([{4, constant("-")}, {1, constant("=")}]), &border.(&1, widths))),
            joints <- fixed_list(for _ <- heights, do: list_of(frequency([{9, constant("|")}, {1, constant(" ")}]), length: length(widths))),
            edit <-
              frequency([
                {5, constant(nil)},
                {1,
                 tuple(
                   {integer(0..40), integer(0..40), member_of([:replace, :delete, :insert]),
                    member_of(["+", "-", "|", "=", ":", " ", "\t", "x", "日"])}
                 )}
              ]),
            unfinished <- frequency([{11, constant(false)}, {1, constant(true)}]),
            trailing <- member_of(["", "", "", "", "", " ", "\t"])
          ) do
        rule = fn segments -> "+" <> Enum.join(segments, "+") <> "+" end

        rows =
          for {row, below, row_joints} <- Enum.zip([cells, borders, joints]) do
            content =
              for line <- Enum.zip_with(row, & &1) do
                [first | others] = Enum.zip_with(line, ["|" | row_joints], &(&2 <> &1))
                IO.iodata_to_binary([first, others, "|"])
              end

            content ++ [rule.(below)]
          end

        lines = [rule.(top) | List.flatten(rows)]
        lines = if unfinished, do: Enum.drop(lines, -1), else: lines

        lines =
          case edit do
            nil ->
              lines

            {line, at, edit, char} ->
              List.update_at(lines, rem(line, length(lines)), fn text ->
                chars = String.graphemes(text)
                at = rem(at, length(chars))

                Enum.join(
                  case edit do
                    :replace -> List.replace_at(chars, at, char)
                    :delete -> List.delete_at(chars, at)
                    :insert -> List.insert_at(chars, at, char)
                  end
                )
              end)
          end

        Enum.map(lines, &(&1 <> trailing))
      end

    check all(
            tables <- list_of(table, min_length: 1, max_length: 2),
            {first, others} <- member_of(@grid_containers),
            before <- member_of(@grid_before),
            between <- member_of(["", "\n", "x\n", "\n\n"]),
            following <- member_of(@grid_after),
            ending <- member_of(["\n", "\n", "\n", "\n", "\r\n", "\r"]),
            enabled <- frequency([{11, constant(true)}, {1, constant(false)}]),
            options <- options(),
            max_runs: 1_000,
            initial_seed: @seed
          ) do
      tables =
        for [top | lines] <- tables do
          IO.iodata_to_binary([first, top, ending, Enum.map(lines, &[others, &1, ending])])
        end

      options = Keyword.update!(options, :extension, &Keyword.put(&1, :grid_table, enabled))
      assert_same_as_reference(IO.iodata_to_binary([before, Enum.intersperse(tables, between), following]), options)
    end
  end

  @wikilink_pieces [
                     "[[",
                     "[[",
                     "[[",
                     "[[",
                     "]]",
                     "]]",
                     "]]",
                     "]]",
                     "|",
                     "|",
                     "|",
                     "![[",
                     "![[",
                     "[",
                     "]",
                     "![",
                     "!",
                     "\\",
                     "\\\\",
                     "\\|",
                     "\\[",
                     "\\]",
                     "\\*"
                   ] ++
                     [
                       "a",
                       "b",
                       "c",
                       "Home",
                       " ",
                       " ",
                       " ",
                       "\n",
                       "\n",
                       "\t",
                       "é",
                       "日",
                       "*",
                       "_",
                       "**",
                       "`",
                       "(/u)",
                       "[r]",
                       "[^f]",
                       "<b>",
                       "&amp;",
                       "&#35;",
                       "&"
                     ] ++
                     [
                       ";",
                       "~",
                       "\"",
                       "'",
                       "--",
                       "www.a.b",
                       "a@b.cc",
                       "http://a.b",
                       "javascript:x",
                       "\n> ",
                       "\n- ",
                       "\n  ",
                       "\n\n",
                       "\r\n",
                       "{.c}",
                       ":smile:"
                     ] ++
                     ["||", "^", "$", "[ ]", "[x]", "  \n", "\\\n"]
  @wikilink_parts [
                    "a",
                    "b c",
                    " ",
                    " ",
                    "\n",
                    "\\|",
                    "\\]",
                    "\\[",
                    "\\*",
                    "\\\\",
                    "&amp;",
                    "&#x41;",
                    "é",
                    "*e*",
                    "`c`",
                    "\t",
                    "http://a.b/c d",
                    "x@y.zz",
                    "\\"
                  ] ++
                    ["\"q\"", "<i>", "", "", "\n  ", "日本"]
  @wikilink_texts ["x ", " y", "\n", "\nz ", "*", "**", "[", "]", "](/u)", "[r]", "!", "\\", "`", " ", " ", "", "", "|", "  \n", "é"]
  @wikilink_starts [
    "",
    "",
    "",
    "> ",
    "- ",
    "# ",
    "- [ ] ",
    "- [x] ",
    "1. ",
    "| a |\n|---|\n| ",
    "[r]: /r\n\n",
    "[^f]: n\n\n",
    "T\n: ",
    "   ",
    "x\ny "
  ]

  property "wikilinks" do
    part = map(list_of(member_of(@wikilink_parts), min_length: 1, max_length: 4), &Enum.join/1)

    link =
      gen all(
            bang <- member_of(["", "", "", "!"]),
            parts <- list_of(part, min_length: 1, max_length: 3)
          ) do
        bang <> "[[" <> Enum.join(parts, "|") <> "]]"
      end

    body =
      one_of([
        list_of(member_of(@wikilink_pieces), min_length: 1, max_length: 22),
        list_of(fixed_list([member_of(@wikilink_texts), link, member_of(@wikilink_texts)]), min_length: 1, max_length: 5)
      ])

    check all(
            start <- member_of(@wikilink_starts),
            body <- body,
            ending <- member_of(["", "\n", "\n", " |\n"]),
            line_ending <- member_of(["\n", "\n", "\n", "\n", "\n", "\n", "\n", "\r\n"]),
            enabled <-
              fixed_list(
                for key <- [:wikilinks_title_after_pipe, :wikilinks_title_before_pipe],
                    do: tuple({constant(key), frequency([{2, constant(false)}, {3, constant(true)}])})
              ),
            options <- options(),
            max_runs: 1_000,
            initial_seed: @seed
          ) do
      options = Keyword.update!(options, :extension, &Keyword.merge(&1, enabled))
      assert_same_as_reference([start, body, ending] |> IO.iodata_to_binary() |> String.replace("\n", line_ending), options)
    end
  end

  @callout_types ["note", "note", "tip", "NOTE", "Important", "warning", "my type", " a  b ", "a-b", "é", "ΣΑΣ", "ß", "x|m", "x|", "|m", "a|b|c"] ++
                   ["", " ", "a\\]", "*a*", "a\tb", "a\u00A0b", "&amp;", "<b>", "\"q\"", "𝒜", "[a", "!"]
  @callout_folds ["", "", "", "+", "-", "++", "x", "]"]
  @callout_separators [" ", " ", " ", "", "", "\t", "  ", "   ", "     ", " \t", "\u00A0", "\u3000", "\v"]
  @callout_titles ["", "", "T", "T", "*T* x", "# H", "## H #", "- a", "1. a", "- [ ] a", "- [x] a", "> q", "> [!tip] U", "> [!tip]", "```", "```rust"] ++
                    ["~~~", "    code", "<div>", "<!-- c -->", "<a>", "[a]: /u", "[a]: /u 't'", "[^f]: n", "[^f]: n[^f]", "| a | b |", "+---+", "$$"] ++
                    ["---", "***", "===", ">>>", "-# s", ": d", "[a] [^f]", "T  ", "T\\", "`c", "é 日", " ", "  ", "\t", "[!x]", "x {#i}", "<%= a %>"] ++
                    ["{@a}", "T\n: d", "- > [!b] V"]
  @callout_bodies [
                    "b",
                    "b",
                    "",
                    "",
                    " ",
                    "lazy",
                    "- a",
                    "# h",
                    "> q",
                    "> [!tip] U",
                    "[!note] x",
                    "```",
                    "    code",
                    "[a]: /u",
                    "[^f]: n",
                    "[a]",
                    "x[^f]"
                  ] ++
                    ["| a |", "|---|", "+---+", "| x |", "$$", "===", "---", ": d", "<div>", ">>>", "*e*", "T\\", "\tb"]
  @callout_quotes ["> ", "> ", "> ", "> ", ">", ">  ", " > ", "   > ", "    > ", ">\t", "> > ", ">> ", "- > ", "1. > ", "> - ", ""]
  @callout_continuations ["> ", "> ", "> ", "> ", ">", "", "", "", "  ", "    ", "> > ", ">> ", "  > ", "   ", "\t", ">  ", "- ", ">\t"]
  @callout_other_lines ["", "", "> ", ">", "x", "[a]: /u", "[^f]: n", "x[^f] [a]", "- a", "# h", ">>>"]

  property "Obsidian callouts" do
    header =
      gen all(
            type <- member_of(@callout_types),
            fold <- member_of(@callout_folds),
            separator <- member_of(@callout_separators),
            title <- member_of(@callout_titles)
          ) do
        ["[!", type, "]", fold, separator, title]
      end

    line =
      frequency([
        {4, fixed_list([member_of(@callout_quotes), header])},
        {4, fixed_list([member_of(@callout_continuations), member_of(@callout_bodies)])},
        {1, fixed_list([member_of(@callout_quotes), header, member_of([" ", ""]), member_of(@callout_quotes), header])},
        {1, member_of(@callout_other_lines)}
      ])

    check all(
            lines <- list_of(line, min_length: 1, max_length: 7),
            ending <- member_of(["", "\n", "\n", "\n\n[^f]: m\n\ny[^f] [a]\n"]),
            line_ending <- member_of(["\n", "\n", "\n", "\n", "\n", "\n", "\n", "\r\n"]),
            enabled <- frequency([{11, constant(true)}, {1, constant(false)}]),
            options <- options(),
            max_runs: 1_000,
            initial_seed: @seed
          ) do
      options = Keyword.update!(options, :extension, &Keyword.put(&1, :ofm_callouts, enabled))
      markdown = [Enum.intersperse(lines, "\n"), ending] |> IO.iodata_to_binary() |> String.replace("\n", line_ending)
      assert_same_as_reference(markdown, options)
    end
  end

  @comment_prefixes [
    "",
    "",
    "",
    "",
    "",
    " ",
    "  ",
    "   ",
    "    ",
    "\t",
    "> ",
    "> ",
    ">",
    "> > ",
    "- ",
    "- ",
    "1. ",
    "- - ",
    "> - ",
    "[^f]: ",
    ": ",
    ">\t"
  ]
  @comment_closer_tails ["", "", "y", " z", "# h", "- i", "> q", "%%", " %%", "```", "<div>", "[r]: /u", "| a |", "    c", "\tc", "*e*", "===", "---"]
  @comment_pieces [
                    "%%",
                    "%%",
                    "%%",
                    "%%",
                    "%",
                    "%%%",
                    "a",
                    "b",
                    " ",
                    " ",
                    "  ",
                    "*",
                    "**",
                    "_",
                    "`",
                    "\\",
                    "# ",
                    "- ",
                    "> ",
                    "```",
                    "<div>",
                    "</div>"
                  ] ++
                    ["<!--", "-->", "[r]", "[r]: /u", "[^f]", "[^f]: n", "| a | b |", "|---|---|", "+---+", "$$", "---", "===", ">>>", "-# ", ": "] ++
                    [
                      "x",
                      "é",
                      "日",
                      "\t",
                      "[!note]",
                      "[a](u)",
                      "![a](u)",
                      "<b>",
                      "&amp;",
                      "www.a.com",
                      "{",
                      "}",
                      "<%= a %>",
                      "~",
                      "==",
                      "||",
                      "'",
                      "--"
                    ]

  property "Obsidian comments" do
    body =
      frequency([
        {3, constant("%%")},
        {2, fixed_list([member_of(["a", "b c", "x"]), constant("%%"), member_of(@comment_closer_tails)])},
        {2, fixed_list([constant("%%"), member_of(["a", " b ", "", "é"]), member_of(["%%", "%%", "", "%"]), member_of(["", " t", "%%", "x%%"])])},
        {1, constant("")},
        {4, list_of(member_of(@comment_pieces), min_length: 1, max_length: 5)}
      ])

    line = fixed_list([member_of(@comment_prefixes), body, member_of(["", "", "", "", " ", "  ", "\\"])])

    check all(
            lines <- list_of(line, min_length: 1, max_length: 8),
            ending <- member_of(["", "\n", "\n", "\n\n[^f]: m\n\ny[^f] [r]\n"]),
            line_ending <- member_of(["\n", "\n", "\n", "\n", "\n", "\n", "\n", "\r\n"]),
            enabled <- frequency([{11, constant(true)}, {1, constant(false)}]),
            options <- options(),
            max_runs: 1_000,
            initial_seed: @seed
          ) do
      options = Keyword.update!(options, :extension, &Keyword.put(&1, :ofm_comments, enabled))
      markdown = [Enum.intersperse(lines, "\n"), ending] |> IO.iodata_to_binary() |> String.replace("\n", line_ending)
      assert_same_as_reference(markdown, options)
    end
  end

  @inline_footnote_prefixes ["", "", "", "", "", "", " ", "  ", "   ", "    ", "\t", "> ", "> ", "> > ", "- ", "- ", "1. ", "- - ", "> - "] ++
                              ["[^f]: ", ": ", "# ", "| ", "- [ ] "]
  @inline_footnote_contents ["n", "a b", "*e*", " ", "", "a ^[b] c", "é", "\\|", "[r]", "`c`", "&nbsp;", "a@b.cc", "\\]"]
  @inline_footnote_lines ["|---|", "| - | - |", "+---+", "===", "---", "[r]: /u", "[^g]: gn ^[in g]", "```"]
  @inline_footnote_pieces ["^[", "^[", "^[", "^[", "]", "]", "]", "^", "[", "a", "b", " ", " ", "  ", "*", "**", "_", "`", "\\", "\\]", "\\[", "\\|"] ++
                            ["|", "| ", " |", "[r]", "[^f]", "[^g]", "](u)", "![", "<b>", "&amp;", "&nbsp;", "www.a.com", "a@b.cc", "http://a.com"] ++
                            ["{", "}", "~", "==", "||", "x", "é", "日", "\t", "[a](u)", "![a](u)", "'", "\"", "--", "...", "$", "%%", ":x:", "[[a]]"] ++
                            ["<!--", "-->", "^[n]", "^[ ]", "^[]", "^[*e*]"]

  property "inline footnotes" do
    body =
      frequency([
        {3,
         fixed_list([
           member_of(["a", "", "x "]),
           constant("^["),
           member_of(@inline_footnote_contents),
           member_of(["]", "]", "]", "", "\\]"]),
           member_of(["", " t", "^[m]", "^"])
         ])},
        {2, fixed_list([constant("^["), member_of(["a", "b c", ""])])},
        {1, fixed_list([member_of(["a", "b", ""]), constant("]"), member_of(["", " t", "^[z]"])])},
        {1, constant("")},
        {1, member_of(@inline_footnote_lines)},
        {4, list_of(member_of(@inline_footnote_pieces), min_length: 1, max_length: 6)}
      ])

    line = fixed_list([member_of(@inline_footnote_prefixes), body, member_of(["", "", "", "", " ", "  ", "\\", " |"])])

    check all(
            lines <- list_of(line, min_length: 1, max_length: 8),
            ending <- member_of(["", "\n", "\n", "\n\n[^f]: m\n\ny[^f] [r]\n"]),
            line_ending <- member_of(["\n", "\n", "\n", "\n", "\n", "\n", "\n", "\r\n"]),
            enabled <- frequency([{11, constant(true)}, {1, constant(false)}]),
            options <- options(),
            max_runs: 1_000,
            initial_seed: @seed
          ) do
      options = Keyword.update!(options, :extension, &(&1 |> Keyword.put(:inline_footnotes, enabled) |> Keyword.put(:footnotes, true)))
      markdown = [Enum.intersperse(lines, "\n"), ending] |> IO.iodata_to_binary() |> String.replace("\n", line_ending)
      assert_same_as_reference(markdown, options)
    end
  end

  @block_id_prefixes [
                       "",
                       "",
                       "",
                       "",
                       "",
                       "",
                       " ",
                       "  ",
                       "   ",
                       "    ",
                       "\t",
                       "> ",
                       "> ",
                       "> > ",
                       "- ",
                       "- ",
                       "1. ",
                       "- - ",
                       "> - ",
                       "[^f]: ",
                       ": ",
                       "# ",
                       "## "
                     ] ++
                       ["| ", "- [ ] ", "- [x] ", "-# ", "> [!note] ", "> [!NOTE]", ">>>", "| a | "]
  @block_ids ["^a", "^a", "^a", "^b", "^b", "^c", "^a-1", "^-", "^A", "^a_b", "^é", "^", "^^a", "^a^", "\\^a", "^a b", "^h-a"]
  @block_id_texts ["x", "a b", "*e*", "", "x ", "`c`", "[r]", "é", "| c | d", "c \\| d", "[x]", "x #", "x {#i}"]
  @block_id_lines [
    "|---|",
    "| - | - |",
    "+---+",
    "===",
    "---",
    "[r]: /u",
    "[^g]: gn ^b",
    "```",
    ">>>",
    "+=====+",
    "+-----+",
    "| x ^a |",
    "%%",
    "$$",
    "<div>"
  ]
  @block_id_pieces [
                     "^a",
                     "^b",
                     "^",
                     " ",
                     " ",
                     "  ",
                     "a",
                     "b",
                     "x",
                     "*",
                     "**",
                     "_",
                     "`",
                     "\\",
                     "|",
                     " |",
                     "| ",
                     "[r]",
                     "[^f]",
                     "](u)",
                     "![",
                     "<b>",
                     "&nbsp;"
                   ] ++
                     ["www.a.com", "{", "}", "~", "é", "日", "\t", "[a](u)", "'", "\"", "--", "$", "%%", ":x:", "[[a]]", "^[n]", "{#i}", "{.c}", "#"] ++
                     ["\u00a0", "\ufeff", "\u3000", "[x]", "[ ]"]

  @directive_fences [":::", ":::", ":::", "::::", ":::::", "::", ":::a", "::: a b", ":::a&amp;b", ":::\\*x", "::::x ^a", "::: :x", ":::  \t"]
  @directive_prefixes ["", "", "", "", "", " ", "  ", "   ", "    ", "\t", "> ", "> > ", "- ", "  ", "1. ", "[^f]: ", ": ", ">>>"]
  @directive_bodies [
    "x",
    "a b",
    "",
    "",
    "- y",
    "> q",
    "```",
    "$$",
    "%%",
    "| c |",
    "|-|",
    "+---+",
    "[r]: /u",
    "# h",
    "---",
    "t ^a",
    "<div>",
    "    code"
  ]

  property "block directives" do
    line =
      frequency([
        {3, fixed_list([member_of(@directive_prefixes), member_of(@directive_fences)])},
        {4, fixed_list([member_of(@directive_prefixes), member_of(@directive_bodies)])}
      ])

    check all(
            lines <- list_of(line, min_length: 1, max_length: 10),
            ending <- member_of(["", "\n", "\n", "\n\n[^f]: m\n\ny[^f] [r]\n"]),
            line_ending <- member_of(["\n", "\n", "\n", "\n", "\n", "\n", "\n", "\r\n"]),
            enabled <- frequency([{11, constant(true)}, {1, constant(false)}]),
            options <- options(),
            max_runs: 1_000,
            initial_seed: @seed
          ) do
      options = Keyword.update!(options, :extension, &Keyword.put(&1, :block_directive, enabled))
      markdown = [Enum.intersperse(lines, "\n"), ending] |> IO.iodata_to_binary() |> String.replace("\n", line_ending)
      assert_same_as_reference(markdown, options)
    end
  end

  property "Obsidian block identifiers" do
    body =
      frequency([
        {5, fixed_list([member_of(@block_id_texts), member_of([" ", " ", " ", "", "  ", "\t", "\u00a0"]), member_of(@block_ids)])},
        {1, member_of(@block_ids)},
        {1, constant("")},
        {1, member_of(@block_id_lines)},
        {4, list_of(member_of(@block_id_pieces), min_length: 1, max_length: 6)}
      ])

    line = fixed_list([member_of(@block_id_prefixes), body, member_of(["", "", "", "", "", "", " ", "  ", "\\", " |", " #", " {#j}"])])

    check all(
            lines <- list_of(line, min_length: 1, max_length: 8),
            ending <- member_of(["", "\n", "\n", "\n\n[^f]: m\n\ny[^f] [r]\n"]),
            line_ending <- member_of(["\n", "\n", "\n", "\n", "\n", "\n", "\n", "\r\n"]),
            enabled <- frequency([{11, constant(true)}, {1, constant(false)}]),
            prefix <- member_of([nil, nil, "", "^", "h-", "^a"]),
            options <- options(),
            max_runs: 1_000,
            initial_seed: @seed
          ) do
      options = Keyword.update!(options, :extension, &(&1 |> Keyword.put(:ofm_block_ids, enabled) |> Keyword.put(:header_id_prefix, prefix)))
      markdown = [Enum.intersperse(lines, "\n"), ending] |> IO.iodata_to_binary() |> String.replace("\n", line_ending)
      assert_same_as_reference(markdown, options)
    end
  end

  # `text` padded to `width` columns, or spaces when it is wider.
  property "Markdown of random bytes is refused or parsed as in mdex_native" do
    check all(
            parts <-
              list_of(one_of([string(:printable, max_length: 6), binary(max_length: 4), member_of(["*", "\n", "[", "`", "<"])]), max_length: 12),
            initial_seed: @seed
          ) do
      markdown = IO.iodata_to_binary(parts)

      if String.valid?(markdown) do
        assert_same_as_reference(markdown, [])
      else
        for function <- [:parse_document, :markdown_to_html, :markdown_to_xml] do
          assert {:error, %{reason: :invalid_utf8}} = apply(Reference, function, [markdown, []])

          assert {markdown, {:error, MDEx.InvalidInputError.exception(reason: :invalid_utf8, found: markdown)}} ==
                   {markdown, apply(MDExPure, function, [markdown, []])}
        end
      end
    end
  end

  defp grid_fit(text, width) do
    columns =
      text
      |> String.to_charlist()
      |> Enum.map(fn
        char when char in [?日, ?本] -> 2
        0x0301 -> 0
        _ -> 1
      end)
      |> Enum.sum()

    if columns <= width, do: text <> String.duplicate(" ", width - columns), else: String.duplicate(" ", width)
  end

  defp assert_same_as_reference(markdown, options) do
    {:ok, reference_html} = Reference.markdown_to_html(markdown, options)
    {:ok, reference_document} = Reference.parse_document(markdown, options)

    assert MDExPure.markdown_to_html(markdown, options) == {:ok, reference_html}
    assert {:ok, document} = MDExPure.parse_document(markdown, options)
    assert document == reference_document
    assert MDExPure.document_to_html(document, options) == {:ok, reference_html}
    assert MDExPure.document_to_xml(document, options) == Reference.markdown_to_xml(markdown, options)
    assert MDExPure.document_to_commonmark(document, options) == Reference.document_to_commonmark(reference_document, options)
  end
end
