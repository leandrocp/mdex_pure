defmodule MDExPure.DifferentialTest do
  # mdex_pure builds the document mdex_native builds, for the same Markdown and options.
  use ExUnit.Case, async: true

  alias MDExPure.Test.Fixtures

  @known_failures Fixtures.known_failures()

  test "MDExPure defines every struct MDExNative.Comrak defines, with the same fields and defaults" do
    natives =
      for module <- Application.spec(:mdex_native, :modules),
          match?(["MDExNative", "Comrak", _name], Module.split(module)),
          Code.ensure_loaded?(module) and function_exported?(module, :__struct__, 0),
          do: module

    assert length(natives) == 61

    for native <- natives do
      assert %pure{} = converted = Fixtures.to_pure(native.__struct__())
      assert pure.__struct__() == converted
    end
  end

  # Documents that neither the fixtures nor test/property_test.exs reach often enough.
  @documents [
    # A quote opened inside emphasis is not closed by a quote after it.
    {"'x *'a* b'\n", parse: [smart: true]},
    {"\"x **\"a** b\" c\"\n", parse: [smart: true]},
    {"'x [a 'b](/u) c' d'\n", parse: [smart: true]},
    {"a--b---c----d-----e------f-------g <<h>> i... j..\n", parse: [smart: true]},
    # Definitions that are kept end the blocks around them.
    {"- x\n\n  [a]: /u\n", parse: [leave_link_reference_definitions: true]},
    {"> - x\n>\n>   [a]: /u\n>   [b]: /v\n\ny\n", parse: [leave_link_reference_definitions: true]},
    {"- x\n\n  [a]: /u\n- y\n\n[b]: /v\n", parse: [leave_link_reference_definitions: true]},
    {"[a]: /u\ntext\n===\n\n> [b]:\n> /v\n\n[c]: /w\n\n[d]: /x\n", parse: [leave_link_reference_definitions: true]},
    {"1. [a]: /u\n2. [ b\n   c ]: <v w> (t)\n   [d]: x\n", parse: [leave_link_reference_definitions: true, sourcepos_chars: true]},
    # Columns in characters, on lines that end in CR LF and in CR.
    {"好 *a*\r\n好`b\r\nc`好\r", parse: [sourcepos_chars: true]},
    {"> 好 [a\n> 好](好 \"好\")好\n", parse: [sourcepos_chars: true]},
    # `compact_html` keeps the line ending between an HTML block and a paragraph of a tight list.
    {"- a\n  <!-- c -->\n- <!-- d -->\n  b\n- e\n\n> <p>\n\nx\n", render: [compact_html: true]},
    {"- a\n\n  <div>\n  b\n\n- c\n- <b>\n- d\n  <i>\n  e\n", render: [compact_html: true, unsafe: true]},
    # comrak's `isspace` is space, tab, line feed and carriage return: a vertical tab or a form feed is a character like any
    # other. After a list marker it makes the line a paragraph (found by ex_fuzz).
    {"*\v", []},
    {"-\va", []},
    {"1.\va", []},
    {"*\f", []},
    {"1)\f\v\n", []},
    {"2)\f\t", []},
    {"2)\v\ta\n3)\tb\n", []},
    {"- a\n-\vb\n", []},
    {"a\n+\fb\n", []},
    {"> -\fa\n", []},
    {"- \va\n", []},
    # Neither ends the info string of a code block, nor is trimmed off it or off a heading.
    {"```\vrs\v\na\n```\n", []},
    {"~~~ rs\fm \vn\f\n~~~\n", render: [full_info_string: true]},
    {"``` rs \vm\n```\n", render: [full_info_string: true, github_pre_lang: true]},
    {"```\n```\n", parse: [default_info_string: "\vd\f e"], render: [full_info_string: true]},
    {"# h #\v\n## h\f\n# h ##\v \n# \vh\f\n", []},
    # The source positions of comrak's `escaped_pipe_sourcepos` tests: no node covers the backslash of `\\|`.
    {"| a\\|b *c* |\n| - |\n", extension: [table: true]},
    {"| `x\\|y` |\n| - |\n", extension: [table: true]},
    {"| \\|a |\n| - |\n", extension: [table: true]},
    {"| a\\|b\\|c | d |\n| - | - |\n| é\\|f | g |\n", extension: [table: true]},
    # The lines above the header row stay a paragraph, which keeps its link reference definition as text.
    {"a\\|b\n  c\\|d\n| h |\n| - |\n", extension: [table: true]},
    {"[r]: /u\nx | y\n-|-\n1\n\n[r]\n", extension: [table: true]},
    # A row with fewer cells than the header row is filled, one with more is cut, and another block ends the table.
    {"| a | b | c |\n|:-|-:|:-:|\n| 1\n| 1 | 2 | 3 | 4 |\n> q\n| not | a | row |\n", extension: [table: true], render: [sourcepos: true]},
    {"- | a | b |\n  | - | - |\n  | c | d |\n | e |\nf\n", extension: [table: true], render: [sourcepos: true]},
    {"| a |\r\n| - |\r\n| b |\r\n\r\n|x|\n|-|-|\n", extension: [table: true], parse: [sourcepos_chars: true]},
    {"www.a.b(c) www.a.b(c)) (www.a.b) http://a.b/c_(d)_e. http://a.b&amp;. www.a.b&x;; www.a.b\u2069.\n", extension: [autolink: true]},
    {"http://a_b.c http://a.b_c hTTp://é.b ws://a.b ://a.b www._a.b www.a.b.c.d.e.f.g.h.i.j.k_.l awww.a.b\n", extension: [autolink: true]},
    {"[www.a.b] [http://a.b](x) http://a.b](c) www.a.b{c}] ws://a.b ://a.b\n", extension: [autolink: true], parse: [relaxed_autolinks: true]},
    {"mailto:a@b.cc x.mailto:a@b.cc xmailto:a@b.cc xmpp:a@b.cc/d/e. a@b.cc+d@e.ff a@b.c1 [a@b.cc] ]x@y.zz\n", extension: [autolink: true]},
    {"a\\.b@c.dd \\.a@b.cc\\. \\.\\.a@b.cc\\.\\.x *\\.a@b.cc* [\\.a@b.cc](/u)\n", extension: [autolink: true]},
    {"a\\.b@c.dd \\.a@b.cc\\.\n", extension: [autolink: true], parse: [escaped_char_spans: true]},
    {"x@y.zz ''a&#64;b.cc ''c&#64;d.ee q@r.ss ''''e&#64;f.gg&#64;\n", extension: [autolink: true], parse: [smart: true]},
    {"| a |\n| - |\n| a\\|b@c.dd x@y.zz \\| e@f.gg |\n", extension: [autolink: true, table: true]},
    {"| a |\n| - |\n| x@y.zz ''--\\|a&#64;b.cc\\.c@d.ee *''--\\|a&#64;b.cc\\|www.a.b* |\n",
     extension: [autolink: true, table: true], parse: [smart: true]},
    {"a\\|b@c.dd ''--\\|a&#64;b.cc\nq\\|www.a.b\\|c\n| a |\n| - |\n", extension: [autolink: true, table: true], parse: [smart: true]},
    {"- [x] a\n- [ ] b\n- [X]\n- [x]\n  c\n- [ ]*d*\n- [x]e\n- [~] f\n- [xx] g\n1. [x] h\n\n   [ ] i\n",
     extension: [tasklist: true], render: [sourcepos: true]},
    {"- [~] a\n- [é] b\n- [\t] c\n- [*] d\n- [_] e_\n",
     extension: [tasklist: true], parse: [relaxed_tasklist_matching: true], render: [tasklist_classes: true]},
    {"- \\[x] a\n- [x]\\. b\n- [x] \\. c\n- [&#120;] d\n- [x] [x] e\n- [r]: /u\n  [x] f\n",
     extension: [tasklist: true], parse: [leave_link_reference_definitions: true]},
    {"- [x] a@b.cc\n- [ ] www.a.b x@y.zz\n- [x]\n  c@d.ee\n", extension: [tasklist: true, autolink: true], render: [sourcepos: true]},
    {"| [x] | [ ] | [~] |\n| - | - | - |\n| [x] a | *[x]* | [ ]\\| |\n| [X] |  [ ]  | \\[x] |\n",
     extension: [tasklist: true, table: true], parse: [tasklist_in_table: true], render: [sourcepos: true, tasklist_classes: true]},
    {"| [x] |\n| - |\n| [ ] |\n", extension: [tasklist: true, table: true]},
    {"- [x] a\\|b\n  | h |\n  | - |\n> - [ ] c\n>   - [x] d\n", extension: [tasklist: true, table: true], render: [sourcepos: true]},
    {"<title>a</TITLE> <b> <script/> <xmp > <titles> <style\n> <iframe/ > </noembed\t> <plaintext\n",
     extension: [tagfilter: true], render: [unsafe: true]},
    {"<div>\n<style>x</style><b><iframe src='y'><noframes/>< title>\n</div>\n\n- a\n  <textarea>\n- <xmp>\n  b\n",
     extension: [tagfilter: true], render: [unsafe: true]},
    {"- a\n  <script>\n- <title>\n  b\n", extension: [tagfilter: true], render: [unsafe: true, compact_html: true]},
    {"<title> a\n\n<script>\n", extension: [tagfilter: true]},
    {"<title> a\n\n<script>\n", extension: [tagfilter: true], render: [unsafe: true, escape: true]},
    {"a[^1] b[^x] c[^1] d[^X]\n\n[^x]: X[^1]\n\n[^1]: one\n\n    two\n[^unused]: u [^x]\n[^1]: dup\n",
     extension: [footnotes: true], render: [sourcepos: true]},
    {"a[^1] b[^x] c[^1]\n\n[^x]: X[^1]\n\n[^1]: one\n\n    two\n[^unused]: u [^x]\n[^1]: dup\n",
     extension: [footnotes: true], parse: [leave_footnote_definitions: true]},
    {"![^a] [^a][b] [x][^a] \\[^a] [^A] [[^a]] [^a](/u) *[^a]* [^] [^ a] [^b]\n\n[b]: /u\n[^a]: d\n",
     extension: [footnotes: true], render: [sourcepos: true]},
    {"[^a]: [^b]\n[^b]: [^a]\n    [^c]: nested [^c]\n[^b]: x\n    [^d]: in a duplicate\n\nx[^b] y[^d]\n", extension: [footnotes: true]},
    {"[^a]: [^b]\n[^b]: [^a]\n    [^c]: nested [^c]\n[^b]: x\n    [^d]: in a duplicate\n\nx[^b] y[^d]\n",
     extension: [footnotes: true], parse: [leave_footnote_definitions: true]},
    {"> [^q]: quoted\n\n- [^i]: in an item\n\n   [^s]: three spaces\n    [^n]: indented\n\nx[^q][^i][^s][^n]\n\n[^t]:\ttab\n\n    ```\n    code\n    ```\n\n    - list\n\ny[^t]\n",
     extension: [footnotes: true], render: [sourcepos: true]},
    {"| a |\n| - |\n| f [^1] \\| [^w] |\n\n- [ ] t[^1]\n\n[^1]: n www.a.b c@d.ee\n[^w]: | t |\n    | - |\n",
     extension: [footnotes: true, table: true, tasklist: true, autolink: true]},
    {"x[^é] y[^a b] z[^<&\"]\n\n[^é]: e\n[^a b]: no\n[^<&\"]: escaped\n", extension: [footnotes: true], render: [compact_html: true]},
    {"[^a]: x\n\n   three\n\n[^b]: y\n\n    four\n   - item\n\n[^c]: z\n     five\n\nt[^a][^b][^c]\n",
     extension: [footnotes: true], render: [sourcepos: true]},
    {"---\na: b\n[r]: /in\n--- \t\n\n# h [r]\n", extension: [front_matter_delimiter: "---"], render: [sourcepos: true]},
    {"\uFEFF---\r\né: 好\r\n---\r\n好 *a*\r\n", extension: [front_matter_delimiter: "---"], parse: [sourcepos_chars: true], render: [sourcepos: true]},
    {"---\na\n---\n\n\nb\n", extension: [front_matter_delimiter: "---"], render: [sourcepos: true]},
    {"---\na\n---", extension: [front_matter_delimiter: "---"]},
    {"---\na\n", extension: [front_matter_delimiter: "---"]},
    {"---", extension: [front_matter_delimiter: "---"]},
    {" ---\na\n---\n", extension: [front_matter_delimiter: "---"]},
    {"---x\na\n---\n", extension: [front_matter_delimiter: "---"]},
    {"+++\na\n+++\nb\n", extension: [front_matter_delimiter: "---"]},
    {"+++\r+++\r\rb\r", extension: [front_matter_delimiter: "+++"], render: [sourcepos: true]},
    {"---\na\n---\n", extension: [front_matter_delimiter: ""]},
    {"---\n| a |\n| - |\n---\n| a |\n| - |\n| b | c |\n", extension: [front_matter_delimiter: "---", table: true]},
    {"# A b\n\n## a b\n\na b\n===\n\n# a-b-1\n\n# a b\n\n#\n\n# !\n", extension: [header_id_prefix: ""], render: [sourcepos: true]},
    {"# <b>x</b> &amp; \"q\" 'r' *e*  \ns `c d`\nt ![i_1](/u)\n", extension: [header_id_prefix: "p\"<&'-"], render: [unsafe: true]},
    {"# <b>x</b> &amp; \"q\"\n", extension: [header_id_prefix: "p\"<&'-", header_id_prefix_in_href: true]},
    {"# a\n", extension: [header_id_prefix_in_href: true]},
    {"a  \nb\\\nc\nd\n===\n", extension: [header_id_prefix: ""]},
    {"# ΟΔΥΣΣΕΎΣ ΑΣ. Σ ΑΣ'Α İ ǅ 好_é\n", extension: [header_id_prefix: "user-content-"]},
    {"# a\n\n# a-2\n\n# é\n\n# x\n\nt[^a] u[^a] v[^é] w[^x y]\n\n[^a]: n\n[^é]: m\n", extension: [header_id_prefix: "fn-", footnotes: true]},
    {"# a\n\n# a-2 [^a]\n\n# é\n\nt[^a] u[^a] v[^é]\n\n[^a]: n\n[^é]: m\n", extension: [header_id_prefix: "fnref-", footnotes: true]},
    {"# a\n\n# [^a]\n\n[^a]: # a\n", extension: [header_id_prefix: "fn-", footnotes: true], render: [compact_html: true]},
    {"# [1::2]\n\nt[^[1::2]/]\n\n[^[1::2]/]: n\n", extension: [header_id_prefix: "fn-[1::2]", footnotes: true], parse: [relaxed_autolinks: true]},
    {"> [!NOTE]\n> a\n\n> [!TIP]\n\n> [!important]\nlazy\n\n>[!Warning]\n>b\n\n> [!cAUTION]\n> - i\n>\n> c\n",
     extension: [alerts: true], render: [sourcepos: true]},
    {"> [!NOTE]\n> a\n\n> [!warning] W\n", extension: [alerts: true], render: [alert_style: :semantic, sourcepos: true]},
    {"> [!NOTE]\n> a\n", extension: [alerts: true], render: [alert_style: :specific, compact_html: true]},
    {"> [!note]  T &amp; \\* \\a <b> \"q\" *e* \t\n> a\n\n> [!note]&#32;\n\n> [!note] \\\n", extension: [alerts: true]},
    {">> [!note]\n\n>>> [!tip]\n\n> > [!warning]\n> > a\n\n>>>> [!caution]\n", extension: [alerts: true], render: [sourcepos: true]},
    {">    [!note]\n\n>     [!tip]\n\n>      [!tip]\n\n>\t[!warning]\n\n> \t[!caution]\n\n>  \t [!note]\n\n>\t\t[!note]\n",
     extension: [alerts: true]},
    {"   > [!note]\n   > a\n\n    > [!note]\n\n- > [!tip] in item\n  > b\n\n1. > [!tip]\n", extension: [alerts: true], render: [sourcepos: true]},
    {"> [!note]x\n\n> [!note\n\n> [! note]\n\n> [!NOTE]]\n\n> ![!note]\n\n> [!info]\n\n> [!ΝΟΤΕ]\n\n> [!noteſ]\n", extension: [alerts: true]},
    {"> [!note]\n\n\n> a\n\n> [!tip]\n>\n> b\n\n- a\n\n  > [!note]\n\n- b\n", extension: [alerts: true]},
    {"> [!note]\r\n> a\r\n\r> [!tip] T\r> b", extension: [alerts: true], render: [sourcepos: true]},
    {"> [!note]\n> a\n", []},
    {"a :tada: b:+1::-1:c ::tada:: :tada :tada:x: :TADA: :ta da: :: : :nope: :é:\n:rocket:\n",
     extension: [shortcodes: true], render: [sourcepos: true]},
    {"![:tada: <&> *:x:*](/u \":x:\") [:tada:](/:tada:) `:tada:` <a:tada:> \\:tada: :tada\\: &#58;tada: *:tada:* **a:tada:**\n",
     extension: [shortcodes: true]},
    {"# :tada: Party :x:\n\n# :tada:\n\n# :tada:\n", extension: [shortcodes: true, header_id_prefix: ""]},
    {"http://a.b:tada: :tada:http://a.b x:tada:://a.b www.a.b:100: a@b.cc:x: :x:a@b.cc mailto:a@b.cc:x: [http://a.b:x:] [:x:http://a.b]\n",
     extension: [shortcodes: true, autolink: true], render: [sourcepos: true]},
    {"[a:tada:](/u) [http://a.b:tada:c](/u)\n", extension: [shortcodes: true, autolink: true], parse: [relaxed_autolinks: true]},
    {"| :tada: | a\\|:x: |\n|-|-|\n| ~~:+1:~~ | \":x:\" -- :x:... |\n\n- [ ] :x:\n\n:x:[^a]\n\n[^a]: :x:\n",
     extension: [shortcodes: true, table: true, strikethrough: true, tasklist: true, footnotes: true], parse: [smart: true], render: [sourcepos: true]},
    {"a :tada: b ![:x:](/u)\n", []},
    {"# h {#a .b k=v}\n\n## h2 ## {.c}  \n\nt {#p}\n===\n\nu\nv {.w}\n---\n\n# x{#no}\n\n# {#only}\n\n#\t{#tab}\n\n# y {#a} z\n\n# q\u00A0{#nbsp}\n",
     extension: [header_attributes: true], render: [attributes: true, unsafe: true, sourcepos: true]},
    {"# h {#a .b k=v}\n\n# i {.c}\n\n# a\n\n# j {#\"x y\" id=z ID=w}\n\n# k {#fn-n}\n\nt[^n] `c`{#a-1} [l](/u){#p-l}\n\n[^n]: n\n",
     extension: [header_attributes: true, inline_code_attributes: true, link_attributes: true, header_id_prefix: "p-", footnotes: true],
     render: [attributes: true, unsafe: true]},
    {"# h {#a .b k=v}\n\n# a\n\n`c`{#a-1}\n",
     extension: [header_attributes: true, inline_code_attributes: true, header_id_prefix: ""], render: [attributes: true]},
    {"# h {#a .b k=v}\n\n# a\n\n`c`{#a-1} [l](/u){#a-2 .k}\n",
     extension: [header_attributes: true, inline_code_attributes: true, link_attributes: true, header_id_prefix: ""], render: [unsafe: true]},
    {"```rs {#f .k lang=q data-sourcepos=1 class=m Lang=r}\nx\n```\n\n~~~ {.only}\n~~~\n\n``` rs meta {#g data-meta=z}\n```\n\n```{#h}\n```\n\n``` {#i} x\n```\n\n    {#j}\n",
     extension: [fenced_code_attributes: true], render: [attributes: true, unsafe: true, sourcepos: true, full_info_string: true]},
    {"```rs {#f .k lang=q data-sourcepos=1 class=m}\nx\n```\n\n``` {.only}\n```\n",
     extension: [fenced_code_attributes: true],
     parse: [default_info_string: "dflt"],
     render: [attributes: true, unsafe: true, github_pre_lang: true, sourcepos: true]},
    {"```rs {#f .k}\nx\n```\n", extension: [fenced_code_attributes: true], render: [unsafe: true]},
    {"`c`{#i .j k=v} `d` {#no} ``e``{.a}{.b}{#x}{#y k=1}{K=2} `f`{\n#g\n.h\n} z `g`{.a\n",
     extension: [inline_code_attributes: true], render: [attributes: true, unsafe: true, sourcepos: true]},
    {"[l](/u){target=_blank title=x href=/e HREF=/f} [m](/u 'T'){title=x .c}{#i} ![i](/s){src=x alt=y title=z width=1} ![j](/s \"T\"){title=z .k data-sourcepos=q}\n\n[r]{.a} [r][]{.b} [t][r]{.c} <http://a.b>{.no} [n](/u) {.no}\n\n[r]: /ref\n",
     extension: [link_attributes: true], render: [unsafe: true, sourcepos: true]},
    {"[l](/u){target=_blank} ![i](/s){.k}\n", extension: [link_attributes: true], render: [attributes: true]},
    {"[l](/u){target=_blank} ![i](/s){.k}\n",
     extension: [link_attributes: true], render: [attributes: true, unsafe: true, figure_with_caption: true]},
    {"`c`{k=\"q \\\" r\" e=&amp; f=\"&lt;&#65;&nope;\" g=a&b; h=3% i=[x] j={y} l=é m=\"é\\é\"} `d`{k=a'b} `e`{k=a\u00A0b} `f`{k= } `g`{#} `h`{.} `i`{#a.b} `j`{1=2} `k`{_a=1 :b=2 c.d-e:f=3}\n",
     extension: [inline_code_attributes: true], render: [attributes: true, unsafe: true]},
    {"`c`{#\"\" .\"\" .a} `d`{k=\"v\"x} `e`{k=\"v\" } `f`{k=\"v\"\tl=w} `g`{k=\"unclosed} `h`{#a #b .c .c}\n",
     extension: [inline_code_attributes: true], render: [attributes: true, unsafe: true]},
    {"| `c`{.a} | [l](/u){.b\\|c} |\n|-|-|\n| `d\\|e`{#f} | x |\n\n- [ ] `g`{.h}\n\n*`i`{.j}* [`k`{.l}](/u){.m}\n",
     extension: [inline_code_attributes: true, link_attributes: true, table: true, tasklist: true],
     render: [attributes: true, unsafe: true, sourcepos: true]},
    {"# h {#a}\n\n`c`{.b} [l](/u){.c}\n\n```rs {.d}\n```\n", render: [attributes: true, unsafe: true]},
    {"# q\u00A0{#nbsp}\u3000\n\n# r\u2003\u00A0{.em}\n\n``` rs\u00A0{#c}\u2003\n```\n\n# s {k=a\u00A0b}\n\n# t {k=\"a\u00A0b\"}\n\n# u {k=\"a\\\\\" .b}\n\n# v {k=\"a\\\" {.c}\"}\n",
     extension: [header_attributes: true, fenced_code_attributes: true], render: [attributes: true, unsafe: true]},
    {"`c`{.a}{#b}{#d .e k=1}{k=2 K=3} `f`{#g}{.h `i`{#j}{ `k`{k=a'b} `l`{:m=1 n:o=2 :=3} `m`{#a%b .c%d-e_f:g.h} `n`{#a&b} `o`{.c&amp;}\n",
     extension: [inline_code_attributes: true], render: [attributes: true, unsafe: true, sourcepos: true]}
  ]

  test "documents and HTML of hand-written documents" do
    for {markdown, options} <- @documents do
      {:ok, reference_document} = MDExNative.Comrak.parse_document(markdown, options)

      assert {markdown, MDExPure.parse_document(markdown, options)} == {markdown, {:ok, Fixtures.to_pure(reference_document)}}
      assert {markdown, MDExPure.markdown_to_html(markdown, options)} == {markdown, MDExNative.Comrak.markdown_to_html(markdown, options)}
    end
  end

  # comrak's limits on tables. A row holds at most 65,535 cells, and rows stop
  # being added once more than 500,000 cells were made up for rows that are
  # shorter than their header row: the lines after that are a paragraph.
  # 4 seconds: run it with `mix test --include exhaustive` after a change to tables.
  @tag :exhaustive
  test "HTML of tables at comrak's limits" do
    documents = [
      String.duplicate("|a", 65_535) <> "|\n" <> String.duplicate("|-", 65_535) <> "|\na\n",
      String.duplicate("|a", 65_536) <> "|\n" <> String.duplicate("|-", 65_536) <> "|\na\n",
      String.duplicate("|", 1_001) <> "\n" <> String.duplicate("|-", 1_000) <> "|\n" <> String.duplicate("|a\n", 510),
      "---\n" <>
        String.duplicate("a", 600_000) <>
        "\n---\n" <> String.duplicate("|", 1_001) <> "\n" <> String.duplicate("|-", 1_000) <> "|\n" <> String.duplicate("|a\n", 510)
    ]

    for markdown <- documents do
      options = [extension: [table: true, front_matter_delimiter: "---"], render: [sourcepos: true]]
      {:ok, reference_html} = MDExNative.Comrak.markdown_to_html(markdown, options)
      {:ok, html} = MDExPure.markdown_to_html(markdown, options)

      assert html == reference_html
    end
  end

  test "reference expansion limit counts the bytes after the front matter" do
    markdown =
      "---\n" <> String.duplicate("a", 200_000) <> "\n---\n[a]: /" <> String.duplicate("u", 1_000) <> "\n\n" <> String.duplicate("[a] ", 150) <> "\n"

    options = [extension: [front_matter_delimiter: "---"]]
    {:ok, reference_html} = MDExNative.Comrak.markdown_to_html(markdown, options)
    {:ok, html} = MDExPure.markdown_to_html(markdown, options)

    assert html == reference_html
    assert length(String.split(html, "<a ")) == 100
  end

  test "document_to_html/2 drops the attributes that are not attribute names" do
    attrs = %{
      id: "a\"b",
      classes: ["c", "d\"e"],
      pairs: [{"k", "v\"w"}, {"x\" onclick=\"y", "1"}, {"1a", "2"}, {"", "3"}, {"_a:b.c-d", "4"}, {"é", "5"}, {"ID", "6"}]
    }

    nodes = fn namespace ->
      attrs = struct!(Module.concat(namespace, Attributes), attrs)
      text = struct!(Module.concat(namespace, Text), literal: "t")

      [
        struct!(Module.concat(namespace, Heading), level: 1, nodes: [text], attrs: attrs),
        struct!(Module.concat(namespace, CodeBlock), fenced: true, info: "rs", literal: "x\n", attrs: attrs),
        struct!(Module.concat(namespace, Paragraph),
          nodes: [
            struct!(Module.concat(namespace, Code), literal: "c", attrs: attrs),
            struct!(Module.concat(namespace, Link), url: "/u", title: "", nodes: [text], attrs: attrs),
            struct!(Module.concat(namespace, Image), url: "/s", title: "T", nodes: [text], attrs: attrs)
          ]
        )
      ]
    end

    for render <- [[attributes: true, unsafe: true], [unsafe: true], [attributes: true], [attributes: true, unsafe: true, sourcepos: true]],
        extension <- [[], [header_id_prefix: "p-"]] do
      options = [render: render, extension: extension]
      reference = MDExNative.Comrak.document_to_html(%MDExNative.Comrak.Document{nodes: nodes.(MDExNative.Comrak)}, options)

      assert {options, MDExPure.document_to_html(%MDExPure.Document{nodes: nodes.(MDExPure)}, options)} == {options, reference}
    end
  end

  test "every shortcode of priv/emoji_shortcodes.tsv" do
    shortcodes = for line <- File.stream!("priv/emoji_shortcodes.tsv"), do: line |> String.split("\t") |> hd()
    markdown = Enum.map_join(shortcodes, &"a :#{&1}: ![:#{&1}:](/u) :#{&1}x: :#{String.upcase(&1)}:\n\n")
    options = [extension: [shortcodes: true], render: [sourcepos: true]]
    {:ok, reference_document} = MDExNative.Comrak.parse_document(markdown, options)

    assert length(shortcodes) > 1_900
    assert MDExPure.markdown_to_html(markdown, options) == MDExNative.Comrak.markdown_to_html(markdown, options)
    assert MDExPure.parse_document(markdown, options) == {:ok, Fixtures.to_pure(reference_document)}
  end

  test "anchorize/1 returns the first id comrak gives a heading" do
    for text <- ["Hello World", "", " ", "Ticks aren't in", "ΟΔΥΣΣΕΎΣ ΑΣ. Σ", "a-b_c 1²½ é́ 好", "İstanbul ǅ ẞ", "<b> &amp; \t\n"] do
      assert {text, MDExPure.anchorize(text)} == {text, MDExNative.Comrak.anchorize(text)}
    end
  end

  for file <- Fixtures.files() do
    @fixture file
    test "documents of #{file}" do
      Fixtures.check(@fixture, :ast, @known_failures, &Fixtures.ast_result/2)
    end
  end
end
