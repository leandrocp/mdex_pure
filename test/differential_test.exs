defmodule MDExPure.DifferentialTest do
  use ExUnit.Case, async: true

  alias MDExPure.Test.Fixtures
  alias MDExPure.Test.Reference

  @known_failures Fixtures.known_failures()

  test "MDExNative.Comrak defines 61 structs" do
    assert length(Reference.structs()) == 61
  end

  test "every struct MDExNative.Comrak defines, but a link or image, has an MDEx struct with the same fields and defaults" do
    for %module{} = struct <- Reference.structs(), module not in [MDEx.Link, MDEx.Image] do
      assert module.__struct__() == struct
    end
  end

  test "MDEx.Link and MDEx.Image have the fields and defaults of MDExNative.Comrak, with an empty title" do
    for %module{} = struct <- Reference.structs(), module in [MDEx.Link, MDEx.Image] do
      assert module.__struct__() == %{struct | title: ""}
    end
  end

  @documents [
    {"'x *'a* b'\n", parse: [smart: true]},
    {"\"x **\"a** b\" c\"\n", parse: [smart: true]},
    {"'x [a 'b](/u) c' d'\n", parse: [smart: true]},
    {"a--b---c----d-----e------f-------g <<h>> i... j..\n", parse: [smart: true]},
    {"- x\n\n  [a]: /u\n", parse: [leave_link_reference_definitions: true]},
    {"> - x\n>\n>   [a]: /u\n>   [b]: /v\n\ny\n", parse: [leave_link_reference_definitions: true]},
    {"- x\n\n  [a]: /u\n- y\n\n[b]: /v\n", parse: [leave_link_reference_definitions: true]},
    {"[a]: /u\ntext\n===\n\n> [b]:\n> /v\n\n[c]: /w\n\n[d]: /x\n", parse: [leave_link_reference_definitions: true]},
    {"1. [a]: /u\n2. [ b\n   c ]: <v w> (t)\n   [d]: x\n", parse: [leave_link_reference_definitions: true, sourcepos_chars: true]},
    {"好 *a*\r\n好`b\r\nc`好\r", parse: [sourcepos_chars: true]},
    {"> 好 [a\n> 好](好 \"好\")好\n", parse: [sourcepos_chars: true]},
    {"- a\n  <!-- c -->\n- <!-- d -->\n  b\n- e\n\n> <p>\n\nx\n", render: [compact_html: true]},
    {"- a\n\n  <div>\n  b\n\n- c\n- <b>\n- d\n  <i>\n  e\n", render: [compact_html: true, unsafe: true]},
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
    {"```\vrs\v\na\n```\n", []},
    {"~~~ rs\fm \vn\f\n~~~\n", render: [full_info_string: true]},
    {"``` rs \vm\n```\n", render: [full_info_string: true, github_pre_lang: true]},
    {"```\n```\n", parse: [default_info_string: "\vd\f e"], render: [full_info_string: true]},
    {"# h #\v\n## h\f\n# h ##\v \n# \vh\f\n", []},
    {"| a\\|b *c* |\n| - |\n", extension: [table: true]},
    {"| `x\\|y` |\n| - |\n", extension: [table: true]},
    {"| \\|a |\n| - |\n", extension: [table: true]},
    {"| a\\|b\\|c | d |\n| - | - |\n| é\\|f | g |\n", extension: [table: true]},
    {"a\\|b\n  c\\|d\n| h |\n| - |\n", extension: [table: true]},
    {"[r]: /u\nx | y\n-|-\n1\n\n[r]\n", extension: [table: true]},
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
     [
       extension: [shortcodes: true, table: true, strikethrough: true, tasklist: true, footnotes: true],
       parse: [smart: true],
       render: [sourcepos: true]
     ]},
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
     extension: [inline_code_attributes: true], render: [attributes: true, unsafe: true, sourcepos: true]},
    {"<.a b={c}>\n\n*x*\n\n</.a>\n\n<%= if a do %>\n  b\n<% end %>\n\n{@c}\n\n{d\n\ne}\n\n<A.B>\ntext\n", extension: [phoenix_heex: true]},
    {"<.a>\n<.a>\n\n</.a>\nx\n\n</.a>\ny\n\n<.a><.b>\n\n</.b>\n\n</.a></.a>\nz\n", extension: [phoenix_heex: true], render: [sourcepos: true]},
    {"<.a />\nx\n\n<A.B c=\"/>\" />\n\n<.a\n  b={c}\n/>\ntext\n\n<.a b='>' c={\">\"} d=\"\n\n\">\n\n</.a>\n", extension: [phoenix_heex: true]},
    {"text\n<.a>\n\ntext\n{@a}\n\ntext\n<%= a %>\n\n- item\n<.b>\n\n> {c}\n> <% d %>\n\n# {e}\n\n    {f}\n\n   {g}\n",
     extension: [phoenix_heex: true]},
    {"<% a\n\tb\n    c\n\n   d %>\n\n<%!-- m\n\n\t n --%>\ntext\n\n<%# o\n\n    p %> q\n\n<%= r\n\n",
     extension: [phoenix_heex: true], render: [sourcepos: true]},
    {"a {\"}\"} b {'}'} c {%{a: %{b: 1}}} d {\"\\\"}\"} e <.b c='>' d=\">\" e={\">\"}>x</.b> <%= \"%>\" %> <%# c %> <%!-- m --%> <% f { g\n",
     extension: [phoenix_heex: true], render: [sourcepos: true]},
    {"*a {*} b* [l {](/u) }] `{` \\{c} &lbrace;d} <.a>*e*</.a> <A.b /> <a.b> <.> <é> <:slot> </:slot> {\n\n{}\n\n{ }\n",
     extension: [phoenix_heex: true]},
    {"`{a}` <code>{b}</code> {c}\n\n```\n{d}\n```\n\n    {e}\n\n<pre><code>{f}\n</code></pre>\n\n&lbrace; &amp;lbrace; `&amp;rbrace;` \\&rbrace;\n",
     extension: [phoenix_heex: true], render: [unsafe: true]},
    {"`{a}` <code>{b}</code> {c}\n\n```\n{d}\n```\n\n<pre><code>{f}\n</code></pre>\n\n&amp;lbrace; `&amp;rbrace;`\n",
     extension: [phoenix_heex: true]},
    {"`{a}` <code>{b}</code>\n\n```\n{d}\n```\n", extension: [phoenix_heex: true], render: [escape: true]},
    {"&amp;lbrace; `&amp;rbrace;` \\&lbrace; &amp;amp;lbrace; `{a}`\n\n    &amp;rbrace;\n", []},
    {"<CODE x='{'>{a}<b>{b}</b><script>{c}</script><!-- {d} --></Code>{e}\n\n<code/>{f}\n\n<textarea><code>{g}</textarea>{h}</code>\n",
     extension: [phoenix_heex: true], render: [unsafe: true]},
    {"<select><title>{a}`{b}`\n\n`{c}`\n", extension: [phoenix_heex: true], render: [unsafe: true]},
    {"<xmp x=><code>{a}</xmp>{b}</code>{c}`{d}`\n", extension: [phoenix_heex: true], render: [unsafe: true]},
    {"<svg><code/>{a}<svg><code/>{b}</svg><desc><code>{c}<![CDATA[{d}]]>\n", extension: [phoenix_heex: true], render: [unsafe: true]},
    {"<title>`{a}`</title>`{b}`<script>`{c}`\n\n`{d}`\n", extension: [phoenix_heex: true, tagfilter: true], render: [unsafe: true]},
    {"<.a>x</.a>\n\n<.a>x</.a> y\n\n<.a>x</.b></.a>\t\n\n<.a b=\"</.a>\">\nz\n</.a>\n", extension: [phoenix_heex: true]},
    {"a <%!x%>\n\nb <%!xy%>\n\nc <%!-%>\n\nd <%!%>\n\ne <%!--%>\n\nf <%#%>\n\ng <%%>\n\nh <%>\n",
     extension: [phoenix_heex: true], render: [sourcepos: true]},
    {"a <%# b %%> c %> d\n\na <%= b %%> c %> d\n\na <%# b %\n", extension: [phoenix_heex: true]},
    {"a <%!-- b --%x --%> c\n\na <%!-- b ---%> c --%> d\n\na <%!-- b -x --%> c -- d\n\na <%!-- b --", extension: [phoenix_heex: true]},
    {"{\"a\\\\\"} \"}\"}\n\n{\"a\\\"} \"}\"}\n\n{'a\\\\\\'} '}'}\n", extension: [phoenix_heex: true]},
    {"> <.a>\n\n<.b>\n\n</.b>\ntext\n\n- <.a>\n  <.a>\n\n<.c>\n</.c>\ntext\n", extension: [phoenix_heex: true], render: [sourcepos: true]},
    {"a <% b %> <% c\n    d\n\te %> f\n      g\n\nh <% i\n    j %> <% k %>\n    l\n", extension: [phoenix_heex: true], render: [sourcepos: true]},
    {"<.a\vb>\n\nx <.c\vd> y <A\v.B> <.e\ff> </.c\vd>\n", extension: [phoenix_heex: true]},
    {"x {\"a\\\\\"} \"}\"}\n\nx {\"a\\\"} \"}\"}\n\nx {'a\\\\\\'} '}'}\n\nx {'a\\\\'} '}'}\n", extension: [phoenix_heex: true]},
    {"<%= a '%>'\nb %>\nc\n\n<%= a \"%>\"\nb %>\nc\n\n{a '}'\nb}\nc\n\n{a \"}\"\nb}\nc\n\n<%!-- '--%>'\n--%>\nc\n", extension: [phoenix_heex: true]},
    {"<.a>", extension: [phoenix_heex: true]},
    {"- <.a>\n- b\n\n> {c}\n\n1. <%= d %>\n\n   e\n\n<.f />\n<.g />", extension: [phoenix_heex: true]},
    {"&amp;rbrace;\n", []},
    {"[r]: /u\n---\n| a | b |\n| - | - |\n\n> x\n>\n> [s]: /v\n> [t]: /w\n> ===\n> c|d\n> -|-\n\n- [u]: /x\n  ---\n  e\n  f|g\n  -|-\n",
     extension: [table: true], parse: [leave_link_reference_definitions: true], render: [sourcepos: true]},
    {"&amp;lbrace;\n", []},
    {">a\n>>b\n> c\nd\n>\n> e\n>f\n\n>\tg\n\n- >h\n  > i\nj\n", extension: [greentext: true], render: [sourcepos: true]},
    {"a\n> b\nc\n\n> d\n> > e\nf\n", extension: [greentext: true]},
    {">[!NOTE]\n>a\n\n> [!NOTE]\n>b\nc\n", extension: [greentext: true, alerts: true]},
    {"-# a *b* #\n-#\n-#\tc\n   -# d\n    -# e\n\nf\n-# g\nh\n\n- -# i\n> -# j\n-#k\n--# l\n-## m\n",
     extension: [subtext: true], render: [sourcepos: true]},
    {"-# a\n===\n\n-# b {#i}\n\n-#\r\n-# c\r", extension: [subtext: true, header_attributes: true], render: [sourcepos: true]},
    {"-# a\n", []},
    {"- -#\n- a\n\n1. -# \n1. b\n", extension: [subtext: true]},
    {"- >>>\n\n- a\n\n1. >>>\n   b\n\n1. c\n\n* >>> [!NOTE]\n\n* d\n", extension: [multiline_block_quotes: true, alerts: true]},
    {">>>\na\n\n- b\n>>>\nc\n\n>>>>\n>>>\nd\n>>>\ne\n>>>>>\nf\n", extension: [multiline_block_quotes: true], render: [sourcepos: true]},
    {">>>\na\n\n>>> \t\nb\n   >>>\n    >>>\n>>>x\n>>> y\n\n  >>>\n  c\n d\n>>>",
     extension: [multiline_block_quotes: true], render: [sourcepos: true]},
    {"- >>>\n  a\n  >>>\n- b\n\n> >>>\n> c\n> >>>\n> d\n\n>>>\n> e\nf\n>>>\n", extension: [multiline_block_quotes: true], render: [sourcepos: true]},
    {">>> [!NOTE] T\na\n\n- b\n>>>\nc\n\n>>>> [!tip]\n>>> [!note]\nd\n>>>\n>>>>\n\n>> [!NOTE]\ne\n\n>>> [!WARNING]\nf",
     extension: [multiline_block_quotes: true, alerts: true], render: [sourcepos: true]},
    {">>> [!NOTE]\na\n>>>\n\n>>>\nb\n>>>\n", extension: [alerts: true]},
    {">>>\na\n>>>\n", []},
    {Enum.map_join(110..3//-1, "\n", &String.duplicate(">", &1)) <> "\na\n", extension: [multiline_block_quotes: true]},
    {Enum.map_join(110..3//-1, "\n", &(String.duplicate(">", &1) <> " [!NOTE]")) <> "\na\n", extension: [multiline_block_quotes: true, alerts: true]},
    {"**a\u2018\uFE00**b **a\u2018\uFE01**b **a\u201D\uFE0E**b __a\u201C\uFE00__b\n", extension: [cjk_friendly_emphasis: true]},
    {"**a\u2019\uFE01**b **a\u201C\uFE01**b **a\u201D\uFE01**b **a\u201A\uFE01**b\n", extension: [cjk_friendly_emphasis: true]},
    {"**a.*~~", extension: [strikethrough: true]},
    {"**a.*==\n\n**b.*++\n\n~~**c.*", extension: [highlight: true, insert: true, strikethrough: true]},
    {"|a| ||b|| |||c||| ||||d|||| ||e| |f|| x||y||z ||g\nh||\n", extension: [spoiler: true], render: [sourcepos: true]},
    {"![|a| ||b|| ~c~ ~~d~~](/u)\n", extension: [spoiler: true, subscript: true]},
    {"~a~ ~~b~~ ~~~c~~~ ~~d~ ~e~~ H~2~O a~b c~ ~.x~\n", extension: [subscript: true], render: [sourcepos: true]},
    {"~a~ ~~b~~ ~~~c~~~ ~~d~ ~e~~ H~2~O ~.x~\n", extension: [subscript: true, strikethrough: true], render: [sourcepos: true]},
    {"~a~ ~~b~~ ~~~c~~~\n", extension: [strikethrough: true]},
    {"x^2^ ^^a^^ ^^^b^^^ ^c ^d^^ ^.e^ f^(g)^\n", extension: [superscript: true], render: [sourcepos: true]},
    {"=a= ==b== ===c=== ====d==== ==e=f== x==y==z == g ==\n", extension: [highlight: true], render: [sourcepos: true]},
    {"+a+ ++b++ +++c+++ ++++d++++ ++e+f++ x++y++z\n- ++i++\n", extension: [insert: true], render: [sourcepos: true]},
    {"_a_ __b__ ___c___ ____d____ **e** __f_g__\n", extension: [underline: true], render: [sourcepos: true]},
    {"==a~~b==c~~ ++d==e++f== ~~g++h~~i++ *==j*==\n", extension: [highlight: true, insert: true, strikethrough: true]},
    {"a~~==b==~~c d==~x~==e ++~~f~~++\n", extension: [highlight: true, insert: true, strikethrough: true, subscript: true]},
    {"| a | b |\n| - | - |\n| ||c|d|| | e'|f | g||\n| '' | |' | '|h |\n| x\\||y|| |\n",
     extension: [table: true, spoiler: true], render: [sourcepos: true]},
    {"| a | b |\n| - | - |\n| ||c|d|| | e'|f | g||\n| '' | |' | '|h |\n", extension: [table: true]},
    {"a||\n-|-\nb|||c\n", extension: [table: true, spoiler: true]},
    {"これは**「強調」**です。**[製品](/u)**と*日本語*の__下線__\n\n**a.**好 好**.a** a**.b** **「x」**y\n", extension: [cjk_friendly_emphasis: true]},
    {"これは**「強調」**です。**[製品](/u)**と\n\n**a.**好 好**.a** **「x」**y\n", []},
    {"\u2018\uFE01**.a** \u201C\uFE01__.b__ \u2018\uFE00**.c** 好\uFE00**.d** .\uFE01**.e** \uFE01**.f** a\uFE0E_.g_ .\uFE0E_h_ \uFE0F**.i**\n",
     extension: [cjk_friendly_emphasis: true]},
    {"**a.\u2018\uFE01**b **c.\uFE01**d **e.好\uFE00**f **g\u{E0100}**h 好\u{E0100}**.i** __j.\u201D\uFE01__k\n",
     extension: [cjk_friendly_emphasis: true]},
    {"- [^a]: n\n\n  [x] t\n\n1. [^b]: m\n   [^c]: o\n\n   [ ] u[^b]\n\n* [^a]: n\n\n  x\n\n  [x] v\n",
     extension: [footnotes: true, tasklist: true], render: [sourcepos: true]},
    {"- [^a]: n\n\n  [x] t\n", extension: [footnotes: true, tasklist: true], parse: [leave_footnote_definitions: true]},
    {"T\n: a\n: b\n\nU\n~ c\n\nV\n\n: d\n\n:\te\n\nW\nX\n: f\n", extension: [description_lists: true], render: [sourcepos: true]},
    {"T\n: a\n\n  b\n: c\n\nU\n: d\n: e\n\n  f\n: g\n\nV\n: h\n: i\n\n: j\n", extension: [description_lists: true], render: [sourcepos: true]},
    {"T\n:\n\n: a\n\nU\n:\n:\n\nV\n\n:\n\n\n: b\n", extension: [description_lists: true], render: [sourcepos: true]},
    {"T\n:a\n\nT\n    : a\n\n: a\n\n# h\n: a\n\n> T\n: a\n\n- T\n: a\n\n<div>\n: a\n",
     extension: [description_lists: true], render: [sourcepos: true]},
    {"T\n   :  a\n      b\n     c\n\nU\n:     code\n\nV\n:      code\n\nW\n:\t\tcode\n",
     extension: [description_lists: true], render: [sourcepos: true]},
    {"T\n: > q\n: - x\n  - y\n: # h\n: ---\n: ```\n  z\n  ```\n: | a |\n  |---|\n: U\n  : n\n\n  V\n\n  : m\n",
     extension: [description_lists: true, table: true], render: [sourcepos: true]},
    {"> T\n> : a\n>\n> : b\n\n1. T\n   : a\n   : b\n\n   U\n   : c\n2. V\n\n   ~ d\n\n[^n]: T\n    : a\n\nx[^n]\n",
     extension: [description_lists: true, footnotes: true], render: [sourcepos: true]},
    {"T\n: a\nlazy\n\nU\n: b\n\nnot lazy\n: c\n\nV\n: d\n- e\n\nW\n: f\n\n- g\n", extension: [description_lists: true], render: [sourcepos: true]},
    {"T\r\n: a\r\n\r\n  b\r\n\r\nU\r: c\r", extension: [description_lists: true], render: [sourcepos: true]},
    {"[r]: /u\n: a\n\n[s]: /v\n\n: b\n\n[t]: /w\nT\n: [r] [s] [t]\n", extension: [description_lists: true], render: [sourcepos: true]},
    {"T\n: a\n\n[a]: /a\n\n[b]: /b\nU\n\n: c\n\n[c]: /c\n\n[d]: /d\n\nV\n: e\n",
     extension: [description_lists: true], parse: [leave_link_reference_definitions: true], render: [sourcepos: true]},
    {"T\n: a\n\n[a]: /a\n\nU\n\n[b]: /b\n\n: c\n\nx\n\n[c]: /c\nV\n\n[d]: /d\n\n: e\n\n[e]: /e\n: f\n",
     extension: [description_lists: true], parse: [leave_link_reference_definitions: true], render: [sourcepos: true]},
    {"T\n: a\n\n  [a]: /a\n: [b]: /b\n\n[c]: /c\n\nU\n: [a] [b] [c]\n",
     extension: [description_lists: true], parse: [leave_link_reference_definitions: true]},
    {"- [ ] T\n  : - [x] a\n\n| a |\n|---|\n: b\n\nT *e*  \n: **s**\n", extension: [description_lists: true, tasklist: true, table: true]},
    {"T\n: <div>\n  x\n: <!-- c -->\n  y\n\nU\n\n: <p>\n\n  z\n", extension: [description_lists: true], render: [unsafe: true, compact_html: true]},
    {"T\n: a\n\nU\n: b\n: c\n: d\n\n  e\n: f\n\nV\n: g\n", extension: [description_lists: true], render: [sourcepos: true]},
    {"[a]: /a\nT\n\n: b\n\nx\n\n[c]: /c\n[d]: /d\nU\n\n~ e\n",
     extension: [description_lists: true], parse: [leave_link_reference_definitions: true], render: [sourcepos: true]},
    {"- T\n  : - x\n\n- y\n\nT\n: U\n  : - x\n\n  y\n: z\n", extension: [description_lists: true]},
    {"T\n: a\n  <div>\n  b\n\nU\n: <!-- c -->\n  d\n  <div>\n", extension: [description_lists: true], render: [unsafe: true, compact_html: true]},
    {"- [^a]: n\n\n  x[^a]\n- [^b]: m\n", extension: [footnotes: true, tasklist: true], render: [sourcepos: true]},
    {"$a$ $$b$$ $ c$ $d $ $e$1 $f\$g$ $h\\$ $$i$j$$$ $$$k$$$ $$ $$ $\n", extension: [math_dollars: true], render: [sourcepos: true]},
    {"> $a\n> b$ c $$d\n>   e\n> f$$ g\n\n- $$h\n\n  i$$\n", extension: [math_dollars: true], render: [sourcepos: true]},
    {"$a\\\\\\$b$ c$ $$d\\$$ $$e\\$$$ \\$f$ $g\\$\n", extension: [math_dollars: true], render: [sourcepos: true]},
    {"$`a`$ $``b`c``$ $` d `$ $`e\nf`$ g $`h` $ $`i $`j`$`k`$ $$`l`$$ $`m``$\n", extension: [math_code: true], render: [sourcepos: true]},
    {"$`a`${.c} `b`{.d} $`e`$ $f$ $$g$$\n", extension: [math_code: true, inline_code_attributes: true], render: [attributes: true, unsafe: true]},
    {"~~~math\va\n~~~\n\n```math\fb\n```\n\n```math c\n```\n\n```math\td\n```\n\n```math\re\n```\n", extension: [math_code: true]},
    {"\\(a\\) \\[b\\] \\(\\) \\[\\] \\(c\nd\\) e \\(f\\\\)g\\) \\(\\\\\\) \\(\\\\\\\\\\) \\(h\\]\\) \\[i\\)\\]\n",
     extension: [math_latex: true], render: [sourcepos: true]},
    {"\\(a \\[b \\(c\n\n\\(d\\) \\[e\\] \\(f \\(g\\) \\[h\n", extension: [math_latex: true], render: [sourcepos: true]},
    {"\\(a\\) $b$ $`c`$\n", extension: [math_latex: false]},
    {"$$\na\n\n b\n$$\nc\n$$ \t\n  d\n   $$\n    $$\n$$e\n$$\nf\n$$ g\n$$$\n$$\n\n$$\nh",
     extension: [math_dollars: true, math_dollars_block: true], render: [sourcepos: true]},
    {"> $$\n> a\nb\n\n- $$\n  c\n\n  d\n  $$\n- e\n\n1. $$\n   f\n2. g\n\n   $$\n\th\n \ti\n",
     extension: [math_dollars: true, math_dollars_block: true], render: [sourcepos: true]},
    {"$$\r\na\r\n$$\r\n\r\n$$\r\rb\r$$", extension: [math_dollars: true, math_dollars_block: true], render: [sourcepos: true]},
    {"$$\na\n$$\n", extension: [math_dollars_block: true]},
    {"p\n$$\n<a> & *b*\n$$\nq\n$$\n", extension: [math_dollars: true, math_dollars_block: true], render: [compact_html: true]},
    {"```math\na < b\n```\n\n``` math x y\nc\n```\n\n~~~mathx\nd\n~~~\n\n``` math {#i .c}\ne\n```\n\n    math\n",
     extension: [math_code: true, fenced_code_attributes: true], render: [sourcepos: true, full_info_string: true, attributes: true, unsafe: true]},
    {"```math m\na\n```\n\n```MATH\nb\n```\n",
     extension: [math_code: true], render: [github_pre_lang: true, full_info_string: true, sourcepos: true]},
    {"```math\na\n```\n", extension: [math_dollars: true]},
    {"$$a$1b$$ c $$d$$2\n", extension: [math_dollars: true], render: [sourcepos: true]},
    {"\\(a \\[b\\] c\n\n\\[d \\(e\\) f\n\n\\(\\\\) x \\[\\\\] y \\(\\\\\\\\) z\n", extension: [math_latex: true], render: [sourcepos: true]},
    {"$$`a`$ b $$`c`$$\n", extension: [math_code: true], render: [sourcepos: true]},
    {"$$\n    $$\n$$\n", extension: [math_dollars: true, math_dollars_block: true], render: [sourcepos: true]},
    {"$$ ", extension: [math_dollars: true, math_dollars_block: true], render: [sourcepos: true]},
    {"> $$ \t", extension: [math_dollars: true, math_dollars_block: true], render: [sourcepos: true]},
    {"# $a$ \\(b\\) $`c`$\n\n# $a$ \\(b\\) $`c`$\n\n![$d$ \\[e\\] $`f`$ <g>](/u)\n\n| $h$ | $`i\\|j`$ |\n|---|---|\n| \\(k\\) | $$l\\|m$$ |\n",
     extension: [math_dollars: true, math_latex: true, math_code: true, table: true, header_id_prefix: "h-"], render: [sourcepos: true]},
    {"$\"a\"--$ \"b\" -- $c$ www.a.b$d$ $e@f.gg$ *$g*$ [$h](/u)$ $<i>$ $&amp;$ é$é$ $$好$$\n",
     extension: [math_dollars: true, autolink: true], parse: [smart: true, sourcepos_chars: true], render: [sourcepos: true]},
    {"+---+---+---+\n| AAAAA | B |\n+---+---+ B +\n| D | E | B |\n+ D +---+---+\n| D | CCCCC |\n+---+---+---+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+:--+--:+:-:+---+\n| a | b | c | d |\n+===+:=:+===+==:+\n| e | f | g | h |\n+---+---+---+---+\n| i | j | k | l |\n+===+===+===+===+\n| m | n | o | p |\n+===+===+===+===+\n",
     extension: [grid_table: true], render: [sourcepos: true, grid_table_widths: true]},
    {"+---+-----+--+\n| a | b   | c|\n+---+-----+--+\n", extension: [grid_table: true], render: [grid_table_widths: true]},
    {"+---+-----+--+\n| a | b   | c|\n+===+=====+==+\n",
     extension: [grid_table: true], render: [grid_table_widths: true, grid_table_width_unit: :ch, compact_html: true]},
    {"+-------+-------+\n| - a   | 1. x  |\n| - b   | 2. y  |\n+-------+-------+\n| > q   | # h   |\n| > r   |       |\n|       | p     |\n+-------+-------+\n|     c |       |\n+-------+-------+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+------+------+\n| a\\   | *c   |\n| b    | d*\\  |\n| e    | f    |\n+------+------+\n" <> "g\\\nh  \ni\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+-----------+\n| +------+  |\n| | a\\   |  |\n| | **b  |  |\n| | c**  |  |\n| +------+  |\n| x\\        |\n| y         |\n+-----------+\n",
     extension: [grid_table: true], parse: [sourcepos_chars: true], render: [sourcepos: true, hardbreaks: true]},
    {Enum.reduce(1..7, "x", fn _depth, inner ->
       [first | _] = lines = String.split(inner, "\n")
       border = "+" <> String.duplicate("-", String.length(first) + 2) <> "+"
       Enum.join([border | Enum.map(lines, &("| " <> &1 <> " |"))] ++ [border], "\n")
     end) <> "\n", extension: [grid_table: true], render: [sourcepos: true]},
    {"+-----------+\n| [r]: /u   |\n|           |\n| [r] [s]   |\n+-----------+\n| x         |\n|           |\n| [t]: /w   |\n+-----------+\n" <>
       "\n[s]: /v\n\n[r] [s] [t]\n", extension: [grid_table: true], parse: [leave_link_reference_definitions: true], render: [sourcepos: true]},
    {"+-------------+\n| x[^1]       |\n|             |\n| [^1]: note  |\n+-------------+\n| - [x] a     |\n| - [ ] b     |\n+-------------+\n" <>
       "\ny[^1] z[^2]\n\n[^2]: other\n", extension: [grid_table: true, footnotes: true, tasklist: true], render: [sourcepos: true]},
    {"+---------------+\n| | a | b |     |\n| |---|---|     |\n| | c\\|d | e |  |\n+---------------+\n| T             |\n| : d           |\n+---------------+\n",
     extension: [grid_table: true, table: true, description_lists: true], render: [sourcepos: true]},
    {"+-----------+\n| <.b>      |\n| x         |\n| </.b>     |\n+-----------+\n" <> "\n+---+\n| <.c>\ny\n</.c>\nz\n",
     extension: [grid_table: true, phoenix_heex: true], render: [sourcepos: true, unsafe: true]},
    {"+----+----+\n| 日 | é  |\n+----+----+\n|本\\ | e\u0301x |\n| 好 | y  |\n+----+----+\n" <> "\n+---+\n| 日 |\n+---+\n",
     extension: [grid_table: true], parse: [sourcepos_chars: true], render: [sourcepos: true]},
    {"+-------+\n|\ta   |\n+-------+\n\n+-------+\n| \ta   |\n+-------+\n\n+--------+\n|a\tb    |\n+--------+\n\n  +-------+\n  |\ta     |\n  +-------+\n\n+---+\n|\ta\n+---+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+-----------+\n| \t\tfoo |\n+-----------+\n\n  +---------+\n  |\t\tfoo |\n  +---------+\n\n+-----------+\n|\t\tfoo |\n+-----------+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+---+--+\n| a | b|\n+===+==|\n| c | d|\n+---+--+\n\n+-----+\n| a\u0001b |\n+-----+\n\n+----+\n| a\u0001b |\n+----+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+---+---+\n| a | b |\n+---|---+\n| c | d |\n+---+---+\n\n+---+---+\n| a |b  |\n|\\  |\\  |\n| b |c  |\n+---+---+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+--------------+\n| +---+        |\n| | a          |\n| -\t\tfoo    |\n+--------------+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+---+\n+ <.b>\n  <.b>\n  x\n  </.b>\n  </.b>\n  y\n",
     extension: [grid_table: true, phoenix_heex: true], render: [sourcepos: true, unsafe: true]},
    {"+-+\n|a|\n+++\n|||\n+++\n", extension: [grid_table: true], render: [grid_table_widths: true]},
    {"+---+\n+ <div>", extension: [grid_table: true], render: [sourcepos: true, unsafe: true]},
    {"- x\n\n  +---+\n  | a |\n  +---+\n\n> +---+\n> | b |\n> +---+\n\n   +---+\n   | c |\n   +---+\n\n    +---+\n    | d |\n    +---+\n\ny\n+---+\n| e |\n+---+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+---+\n| a |\n+---+\n+---+\n| b |\n+---+\nx\n\n+---+\n| c |\n+---+\n# h\n\n+---+ \t\n| d |\t\n+---+  \n- i\n\n+---+\n| e |\n+---+",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+---+\n| a\n| b\nc\n\n+---+\n| a |\n+ b +\n\n+---+\n| a |\n+---+ x\n\n+---+\n| a\n===\n\n  +---+\n  | a |\n   +---+\n\n+---+\n | a |\n+---+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"> +---+\n| a |\n+---+\n\n> +---+\n> | a\nb\n\n- +---+\n  | a\n- b\n\n+---+\n| a |\n+ ```\nx\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+---+\n| [x]: /u\n\n[x]\n\n+-----+\n| a  |\n+-----+\n\n+---+\n| - a\n|   b\nc\n\n+---+\n|     code\nx\n",
     extension: [grid_table: true], parse: [leave_link_reference_definitions: true], render: [sourcepos: true]},
    {"+---+---+\n| a | b |\n|---|---|\n| c | d |\n\n| a |\n|---|\n+---+\n| b |\n+---+\n",
     extension: [grid_table: true, table: true], render: [sourcepos: true]},
    {">>>\n+---+\n| a |\n>>>\nb\n\n>>>\n+---+\n| c |\n+---+\n>>>\n\n> [!NOTE]\n> +---+\n> | d |\n> +---+\n\n[^1]: +---+\n      | e |\n      +---+\n\nT\n: +---+\n  | f |\n  +---+\n\ng[^1]\n",
     extension: [grid_table: true, multiline_block_quotes: true, alerts: true, footnotes: true, description_lists: true], render: [sourcepos: true]},
    {"+---+\r\n| a |\r\n+---+\r\n\r\n+-----+\r| a\\  |\r| b   |\r+-----+\rc\\\r\nd\r\n\r\n+-+\r\nb",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+-+\n|\r\n+\n\n+-+\r| a\rb\r", extension: [grid_table: true], render: [sourcepos: true]},
    {"+-----+\n| a   |\n|     |\n| b   |\n+-----+\n|     |\n+-----+\n+-----+\n| === |\n+-----+\n" <> "\n+-+-+\n+-+-+\n\n+---+\n\n++\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+-------+\n| x     |\n+---+   |\n|   |   |\n+---+---+\n" <>
       "\n" <>
       "+---+---+\n| a | b |\n+---+   |\n| c |   |\n+---+   |\n" <>
       "\n" <> "+:------:+\n| a      |\n+---+----+\n| b | c  |\n+---+----+\n" <> "\n+-:-+\n| a |\n+---+\n",
     extension: [grid_table: true], render: [sourcepos: true]},
    {"+---+\n| a |\n+---+\n", render: [grid_table_widths: true]},
    {"T\n: a\n", []},
    {Enum.map_join(0..110, "\n", &(String.duplicate("  ", &1) <> ": a")) <> "\n", extension: [description_lists: true]}
  ]

  @wikilink_options [
    [extension: [wikilinks_title_after_pipe: true], render: [sourcepos: true]],
    [extension: [wikilinks_title_before_pipe: true], render: [sourcepos: true]],
    [extension: [wikilinks_title_after_pipe: true, wikilinks_title_before_pipe: true]],
    [extension: [wikilinks_title_before_pipe: true, wikilinks_ignore_embeds: true, footnotes: true], render: [sourcepos: true]],
    [extension: [wikilinks_ignore_embeds: true], render: [sourcepos: true]],
    [
      extension: [wikilinks_title_after_pipe: true, table: true, autolink: true, tasklist: true, link_attributes: true],
      parse: [smart: true, sourcepos_chars: true, escaped_char_spans: true],
      render: [sourcepos: true, escaped_char_spans: true, attributes: true]
    ]
  ]

  @wikilink_documents [
    "[[a]] [[a|b]] ![[a]] ![[a|b]] [[]] [[|]] [[ | ]] [[ \t ]] ![[]] [[a|]] [[|b]] [[a|b|c]] [[a|b|]] [[a||b]]\n",
    "[[a\n",
    "[[a]\n",
    "[[a]]]\n",
    "[[[a]]\n",
    "[[[a]]]\n",
    "[[[[a]]]]\n",
    "[[a]b]]\n",
    "[[a[b]]\n",
    "[[a|[b]]]\n",
    "[[a|b]c]]\n",
    "[[a] ]\n",
    "[ [a]]\n",
    "[[",
    "[[a|",
    "[[a|b",
    "![[",
    "[[a\\",
    "[[a|b\\",
    "[[a\\]] [[a\\\\]] [[a\\]]] [[\\[a\\]]] [[a\\|b]] [[a\\|b|c\\|d]] [[a\\\\|b]] [[\\a\\b|\\c\\d]] [[a\\*b|c\\_d\\]]\n",
    "[[\\*|\\*]] [[\\*a|\\*b\\*\\*c\\*]] [[a|\\&amp; &amp; \\&]] [[&amp;|&#35; &copy; &nope; & &;]] [[&lt;a&gt;|&quot;]]\n",
    "[[a&#10;b|c&#10;d]] [[&#0;|&#0;]] [[%20 é|é 日本]] [[a\u0000b|c\u0000d]] [[\u00A0a\u00A0|\u3000b\u3000]]\n",
    "[[ a b  c | d  e ]] [[\ta\t|\tb\t]]\n[[\na\n|\nb\n]] [[a\nb|c\nd]]\n",
    "[[a|b\n\\*c\n&amp;\nd]] [[a|\\*\nb]] [[a  \nb|c  \nd]] [[a\\\nb|c\\\nd]]\n",
    "x\ny [[a|b\nc]] z [[d]] [[e|f\ng\nh]] i\nj [[k]]\n",
    "![[a|b\nc]] ![[d\ne]] f ![[\na]] ![[a\n]]\n",
    "> [[a|b\n> c]] d\n> [[e\n> f]]\n",
    "- x [[a|b\n  \\*c &amp;]] d\n\n  1. ![[e\n     f|g\n     h]]\n",
    "[[a|b\r\nc]] [[d\r\ne]]\r\nf [[g]]\r\n",
    "   [[a|b\n      c]]\n",
    "[[a|é\né]] é [[é|日\n本é]] é[[é]]é ![[日本|é]]é\n",
    "*[[a]]* **[[a|b]]** _[[a_b]]_ *[[a*b]]* [[*a*|**b**]] [[`a`|`b`]] [[<b>|<i>]] `[[a]]` [[`]] `[[a`]]\n",
    "[x [[a]] y](/u) ![x [[a|b]] y](/u) [[a]](/u) [x ![[a]] y](/u) [![[a]]](/u) [[[a]]](/u)\n",
    "[x [[a]] y] [[a]][b] [a][[b]] [x] [[a]] [x]\n\n[x [[a]] y]: /u\n[b]: /u\n[a]: /v\n[x]: /w\n",
    "[x [y] [[a]] [z](/u) [w]\n\n[y]: /y\n[w]: /w\n",
    "![x [[a]] [y](/u)](/v) [[a]] [x](/u) [[b]] [x](/u)[[a]][y](/v)\n",
    "\\[[a]] [\\[a]] \\![[a]] !\\[[a]] ![\\[a]] ![[a]]![[b]][[c]]! !![[a]] ![![[a]]\n",
    "![[^a]] [[^a]] [^a] ![^a] [[a]][^a]\n\n[^a]: [[b|c]]\n",
    "[[javascript:alert(1)]] [[JAVASCRIPT:x|y]] [[data:image/png;base64,x]] ![[file:///x]] [[http://a.b/c?d=e&f=g#h|x]] [[a b\"c'd<e>|x]]\n",
    "[[www.a.com|b@c.dd]] [[a]]www.a.com b@c.dd [[http://a.b]] [[a@b.cc]] http://x.y/[[a]] www.x.y[[a]]\n",
    "| [[a\\|b]] | [[c]] |\n|---|---|\n| [[d|e]] | ![[f\\|g\\*]] |\n| x\\|[[h\\|i\\|j]] | [[k\\\\|l]] |\n| [ ] | [x] [[a]] |\n",
    "- [[x]] a\n- [x] [[a]]\n- [ ] [[a|b\n  c]]\n- [[ ]] b\n- [[ ]\n- [ ]]\n",
    "# [[a|b c]] ![[d]]\n\n# [[a|b c]] ![[d]]\n\n[[a]]\n===\n",
    "[[a]]{.c} ![[a]]{#i} [[a|b]]{k=v} [[a|\"b\" -- 'c' ... d]] \"[[a]]\" --[[a]]--\n",
    "[[" <> String.duplicate("a", 1000) <> "]] [[" <> String.duplicate("a", 1001) <> "]] [[a|" <> String.duplicate("a", 1000) <> "]]\n",
    "[[a|" <> String.duplicate("a", 1001) <> "]] [[ " <> String.duplicate("a", 999) <> " ]]\n",
    "[[" <> String.duplicate("\\*", 500) <> "]] [[" <> String.duplicate("\\*", 500) <> "a]] [[" <> String.duplicate("a", 999) <> "\\]]\n",
    "[[" <> String.duplicate("a", 999) <> "\\*]] [[" <> String.duplicate("a", 999) <> "\\*|b]]\n",
    "[[" <> String.duplicate("é", 500) <> "]] [[" <> String.duplicate("é", 501) <> "]]\n",
    String.duplicate("[", 30) <> "a" <> String.duplicate("]", 30) <> "\n" <> String.duplicate("![", 15) <> "a" <> String.duplicate("]", 30) <> "\n",
    "<div>[[a]]</div>\n\n<span>[[a]]</span>\n\n    [[a]]\n\n```\n[[a]]\n```\n"
  ]

  @documents @documents ++ for(markdown <- @wikilink_documents, options <- @wikilink_options, do: {markdown, options})

  @callout_options [
    [extension: [ofm_callouts: true], render: [sourcepos: true]],
    [extension: [ofm_callouts: true, alerts: true, multiline_block_quotes: true, greentext: true], render: [sourcepos: true]],
    [
      extension: [ofm_callouts: true, footnotes: true, table: true, tasklist: true, grid_table: true, description_lists: true],
      parse: [leave_footnote_definitions: true, leave_link_reference_definitions: true, sourcepos_chars: true],
      render: [sourcepos: true]
    ],
    [extension: [ofm_callouts: true, footnotes: true], render: [compact_html: true]],
    [extension: [alerts: true], render: [sourcepos: true]]
  ]

  @callout_documents [
    "> [!note]\n\n>[!note]\n\n>  [!note]\n\n>\t[!note]\n\n   > [!note]\n\n    > [!note]\n\n> [!note]",
    "> [!]\n\n> [! ]\n\n> [!|m]\n\n> [!a|]\n\n> [!a|b|c]\n\n> [!a\\]b]\n\n> [![a]]\n\n> [!a] ]\n",
    "> [!  My   Type  ]\n\n> [!a\u00A0b\u3000c]\n\n> [!ΣΑΣ]\n\n> [!ß]\n\n> [!ﬁx]\n\n> [!ǅ]\n\n> [!𐐀a]\n\n> [!--a--]\n\n> [!a&b<c>\"d'|&amp; <m>]\n",
    "> [!note]+\n\n> [!note]- T\n\n> [!note]++\n\n> [!note] -\n\n> [!note]x\n\n> [!note]\u00A0T\n\n> [!note]\vT\n\n> [!note]\u200BT\n\n> [!note]+\tT\n",
    "> [!note] \n> b\n\n> [!note] \t \n\n> [!note]\r\n> b\r\n\r\n> [!note] T\r\n> b\r\n",
    "> [!note]     T\n\n> [!note]      code\n> b\n\n> [!note]\tcode\n\n> [!note] \tT\n",
    "> [!note] *T* `c` [l](/u) <b>h</b> &amp;\n> b\n>\n> c\n\n> d\n",
    "> [!note] # H\n> b\n\n> [!note] ---\n\n> [!note] T\n> ===\n\n> [!note] T\n===\n\n> [!note] - a\n> - b\n\n> [!note] - [x] a\n",
    "> [!note] > q\n> > r\n\n> [!note] > [!tip] U\n> > b\n\n> [!note] > [!tip] > [!x] V\n",
    "> [!note] ```rust\n> b\n> ```\n\n> [!note] <div>\n> b\n\n> [!note] | a | b |\n> |---|---|\n> | c | d |\n\n> [!note] +---+\n> | a |\n> +---+\n",
    "> [!note] [a]: /u\n\n[a]\n\n> [!note] [b]: /u\n> c [b]\n\n> [!note] - [d]: /u\n\n[d]\n",
    "> [!note] [^a]: b\n",
    "> [!note] [^a]: b\n\nc[^a]\n",
    "> [!note] [^a]: b\n\n[^a]: c\n\nd[^a]\n",
    "> [!note] [^a]: > [!tip] [^b]: c\n\nd[^a] e[^b]\n",
    "> [!note] T\nlazy\nmore\n\n> [!note]\nlazy\n> b\n\n> [!note] T\n    lazy\n\n> [!note] T\n> b\nlazy\n\n> [!note] T\n\nnot lazy\n",
    "> [!note] T\n- item\n\n> [!note] T\n# h\n\n> [!note] T\n***\n\n> [!note] T\n| a |\n|---|\n\n> [!note] T\n[a]: /u\n\n[a]\n",
    "> > [!note] T\n> lazy\n\n- > [!note] T\nlazy\n\n> [!note] > [!tip] U\nlazy\n\n> [!note] > q\nlazy\n\n> [!note] - a\nlazy\n",
    "> [!a]\n> [!b]\n> [!c]\nlazy\n\n> [!note] T\n> [!tip] U\n\na\n> [!note] T\n\n> a\n> [!note] T\n",
    "> [!important] T\n> b\n\n> [!TIP]\n\n>>> [!note]\nb\n>>>\n\n>>>\n> [!note] T\nb\n>>>\n",
    "> \\[!note]\n\n> [ !note]\n\n> x [!note]\n\n[!note]\n\n> [!note\n> ]\n",
    String.duplicate("> [!a] ", 30) <> "T\nlazy\n",
    "> [!note]\n>     code\n\n> [!note] [^a]: b\n>     c\n\nd[^a]\n",
    "- > [!note]\n  >\n- b\n\n1. > [!note] T\n   >\n2. c\n",
    "x\n\n> [!note] T\n> b\n"
  ]

  @documents @documents ++ for(markdown <- @callout_documents, options <- @callout_options, do: {markdown, options})

  @comment_options [
    [extension: [ofm_comments: true], render: [sourcepos: true]],
    [
      extension: [ofm_comments: true, ofm_callouts: true, multiline_block_quotes: true, footnotes: true, table: true, grid_table: true],
      parse: [leave_link_reference_definitions: true, sourcepos_chars: true],
      render: [sourcepos: true, unsafe: true]
    ],
    [extension: [ofm_comments: true, footnotes: true, description_lists: true, subtext: true], render: [compact_html: true]],
    [extension: [ofm_comments: true, phoenix_heex: true], render: [compact_html: true, unsafe: true]],
    [extension: [table: true], render: [sourcepos: true]]
  ]

  @comment_documents [
    "x %%aa%% tail\n\n%%%%tail\n\n%%aa%%# heading\n\n%%a%b%%tail\n\nx %%aa\nbb%% tail\n\n%%a%b\ncc%%tail\n",
    "% %% %%% a%% a%%% %%%%% b %%%%%% c %%%%%%% d\n",
    "100% %%inline%% \\%\\%text\\%\\% \\%%%hidden%% %\\%a%%\n",
    "*%%a*%%* `%%a`%% %%`a%%` [%%a](b%%) [a %%c%% b](u) ![a %%c%% b](u) <a %%> %% %%<b>%% %%&amp;%%\n",
    "# h %%c%% t\n\n## %%c%% ##\n\nh %%c%%\n===\n\nx %%c%%  \ny %%d%%\\\nz\n",
    "| a %%h%% | b |\n|---|---|\n| %%c%% | d |\n| %%e | f%% |\n",
    "%%é日%% x é%%日%%\n\n日%%本\n語%%\n",
    "x %%a%%\r\ny %%b\r\nz%% w\r\n",
    "`%%inline%%`\n\n```\n%%\n# text\n%%\n```\n\n    %%\n    a%%\n",
    "%%\n# aa\n\n- bb\n%%tail",
    "%%aa\nbb%%_tail_\nnext",
    "before\n%%\naa%%# heading",
    "%%\naa\n\nbb",
    "   %%\r\naa%%bb",
    "%%",
    "%%\n\n",
    "%%\nabc\n\n",
    "* %%\n\n=\n",
    "%%  x\ny %%z\n\n%%x",
    "%%\n%%\n%%\n%%\n",
    "> %%\n> aa%%bb\n\n> %%\naa%%bb\n",
    ">\t%%\n>\tx%%y\n\n%%\n\ta%%\tb\n",
    "- before\n  %%\n  hidden%%\n  after\n- %%\n  hidden%%\n- next",
    "- %%\n  a\n\n  b%%after\n- next",
    "- before\n  %%\n  hidden%%after\n- next",
    "- a\n  %%\n  x%%\n  %%\n  y%%\n  b\n- %%\n  x%%\n  c\n",
    "- %%\n\n  a%%\n- c\n\n1. %%\na%%\n2. b\n",
    "- <div>\n  %%\n  x%%\n  %%\n  y%%\n  para\n- para\n  %%\n  x%%\n  <div>\n  %%\n  z%%\n  para\n",
    "%%\na%%%%\nb%%c %%\nd\n%%e",
    "%%\na%%> q\n> r\n\n%%\na%%- x\n- y\n\n%%\na%%```\ncode\n```\n\n%%\na%%    code\n",
    "%%\na%%b\n===\n\n%%\na%%[r]: /u\n\n[r]\n\n%%\na%%<div>\nb\n",
    "p\n%%\nq%%r\ns\n\n# h\n%%\n",
    "[^f]: %%\n    a%%b\n\nx[^f] y[^g]\n\n[^g]: a\n    %%\n    x%%\n",
    ">>>\n%%\na%%\n>>>\nb\n\n> [!note] %%\n> a%%b\n\n> [!note] T\n> %%\n> a%%b\n",
    "term\n: %%\n  a%%b\n\n-# s %%c%%\n%%\na%%-# t\n",
    "+-----+\n| %%  |\n| a%%b|\n+-----+\n| c   |\n+-----+\n\n| a |\n|---|\n%%\nx%%| b |\n",
    "%%\n\n\n\na%%\n\n\nb\n\n%%\na\\%%b\n\n%%\na%%%\nc%%\n",
    "%%\né日%%é日 *x*\n",
    "- <.a>x</.a>\n  %%\n  c%%\n  %%\n  d%%\n  para\n  %%\n  e%%\n  <.b />\n- b\n",
    "%%\na%%#\n\n%%\na%%# \n\n%%\na%%- \n\n%%\na%%```\n",
    "%%\na%%\t#",
    "%%\na%%\t- b\n\n%%\na%%#\tb\n"
  ]

  @documents @documents ++ for(markdown <- @comment_documents, options <- @comment_options, do: {markdown, options})

  @inline_footnote_options [
    [extension: [footnotes: true, inline_footnotes: true], render: [sourcepos: true]],
    [
      extension: [footnotes: true, inline_footnotes: true, superscript: true, table: true, autolink: true, tasklist: true],
      parse: [tasklist_in_table: true, sourcepos_chars: true, smart: true],
      render: [sourcepos: true, unsafe: true]
    ],
    [
      extension: [footnotes: true, inline_footnotes: true, table: true, grid_table: true, description_lists: true, ofm_callouts: true],
      parse: [leave_footnote_definitions: true, leave_link_reference_definitions: true],
      render: [sourcepos: true]
    ],
    [extension: [inline_footnotes: true, superscript: true], render: [compact_html: true]],
    [extension: [footnotes: true, superscript: true], render: [sourcepos: true]]
  ]

  @inline_footnote_documents [
    "Here is an inline footnote^[This is the footnote content].\n\nText^[With *emphasis*, `code` and [a link](https://example.com)].\n",
    "First^[First note] and second^[Second note].\n\nA^[one]^[two]. word^[tight]word ^[start] ends ^[fin]\n",
    "Regular[^1] and inline^[Inline note] and another regular[^2].\n\n[^1]: First regular footnote.\n[^2]: Second regular footnote.\n",
    "Text^[] a ^[   ] b ^[\t] c ^[&nbsp;] d ^[&#32;] e ^[\\ ] f ^[*] g ^[` `]\n\nText^[\t\n]more.\n",
    "Text^ [not a note]. 2^32 is big. `^[nope]` and yes ^[ok]. \\^[a] ^\\[b] ^[c\\] ^[d\\]e]\n",
    "^[ ^[ ^[ [ ] [ ^[ ] ^[x\n\n^[a]] ^[[a]] ^[[a] ^[a ^[b ^[c ^[d ^[e ^[f ^[g] f] e] d] c] b] a]\n",
    "a^[b\nc] d\n\n> a^[b\n> c] d\n\na^[b ^[c\nd] e\nf] g\n\n  x ^[a\n b] y\n   z ^[c\n d]\n",
    "^[\na] ^[b\n] ^[c  \n] ^[  \nd] ^[e\\\n] ^[\n]\n",
    "ä^[b *c* d] e 日^[é *ü* ñ] 本^[x π ≈ 3.14159 😊]\n",
    "- a ^[note]\n- b\n\n> quote ^[q].\n\n# H ^[note]\n\na ^[s]\n===\n\n- [ ] ^[t]\n- [x] ^[u] v\n",
    "| H ^[h] |\n| - |\n| c ^[cell] |\n| ^[\\|a] |\n| a\\|b ^[c\\|d *e\\|f* \\|] \\| ^[\\|] |\n| [ ] |\n",
    "+---+---+\n| ^[a] | b |\n+===+===+\n| c ^[d\\|e] | f |\n+---+---+\n\nterm ^[t]\n\n: details ^[d]\n\n> [!note] title ^[n]\n> body ^[b]\n",
    "[r]: /u\n\n^[see [r] and [r][] and [x][r]] [^[a]] [^[b]](u) ![^[c]](u) [x ^[d] y](u)\n",
    "[^d]: def ^[in def] x\n\nc[^d] ^[top ^[inner[^d]]] ^[a[^d]b]\n\n[^e]: ^[only]\n",
    "[^__inline_1]: user\n\nx ^[auto] y[^__inline_1] ^[] ^[ ] ^[z]\n",
    "^[a@b.c] ^[www.a.com] ^[ http://a.com ] www.a.com^[n] a@b.c^[n] '^[a]' \"^[b]\" ^[\"q\" -- ...]\n",
    "^[a `b\nc` d] ^[a <b\nc> d] ^[[a](u\n\"t\") b] c ^[`a]` `a ^[b` c] <a ^[b]>\n",
    "^[a]^ ^^[a]^ ^[a^] ^[^a^] ^x^[a]^y^ ^[x^y^z] *^[a*] **^[*a*]**\n",
    "^[a]\r\n^[b\r\nc] d\r\n\r\nx^[a\r\n  b]\r\ny\r\n",
    "```\n^[a]\n```\n\n    ^[a]\n\n<div>^[a]</div>\n\n^[b]\n"
  ]

  @documents @documents ++ for(markdown <- @inline_footnote_documents, options <- @inline_footnote_options, do: {markdown, options})

  @inline_footnote_state_options [
    [
      extension:
        [footnotes: true, inline_footnotes: true, strikethrough: true, highlight: true, table: true, autolink: true] ++
          [link_attributes: true, inline_code_attributes: true, phoenix_heex: true, math_latex: true],
      parse: [relaxed_autolinks: true],
      render: [sourcepos: true, unsafe: true, attributes: true]
    ]
  ]

  @inline_footnote_state_documents [
    "é~~ ^[a ~~*c*~~]",
    " *==  \na^[*e*] t ",
    "- - b]\n- {a b} ^[{a}<? \n%>:x:]| \n",
    "x {a} ^[<% b %> {c}] <% d",
    "[a](u){k={{{ ^[[bcde](v){.c}]",
    "`a`{k={{{ ^[x `bcdefg`{.c}]",
    "[www.aaaaaaaaaaaaaaa.com](u) ^[www.b.com]",
    "www.a.com/xxxxxxxxxxxxxxx ^[www.b.com y] z",
    "a ``` ``x ` y`` ^[zzzzzzzzzzzzzz `a`]",
    "a\\|b\nc ^[\\|d] e\n| h |\n|---|\n| x |\n",
    "<!-- x ^[a <!-- c --> b] <? ^[<? d ?>] <!X ^[<!Y z>] <![CDATA[ ^[<![CDATA[ q ]]>]",
    "\\(a ^[\\(b\\) c] \\[d ^[\\[e\\] f]",
    "[[a](u) ^[[b](v) [c [d](w) e](x)] [f](y) [x ^[[g](v)] y](u)"
  ]

  @documents @documents ++ for(markdown <- @inline_footnote_state_documents, options <- @inline_footnote_state_options, do: {markdown, options})

  @block_id_options [
    [extension: [ofm_block_ids: true], render: [sourcepos: true]],
    [
      extension: [ofm_block_ids: true, ofm_callouts: true, table: true, description_lists: true, superscript: true, tasklist: true, grid_table: true],
      parse: [sourcepos_chars: true, tasklist_in_table: true],
      render: [sourcepos: true, tasklist_classes: true]
    ],
    [
      extension:
        [ofm_block_ids: true, header_id_prefix: "^", header_attributes: true, alerts: true, multiline_block_quotes: true, subtext: true] ++
          [footnotes: true, inline_footnotes: true, table: true],
      render: [sourcepos: true, unsafe: true, attributes: true]
    ],
    [extension: [ofm_block_ids: true, header_id_prefix: "", description_lists: true, autolink: true, table: true], render: [compact_html: true]],
    [extension: [superscript: true, table: true], render: [sourcepos: true]]
  ]

  @block_id_documents [
    "hello ^37066d\n\n# Title ^hdr\n\n> one ^inside\n\n> one ^inside\n>\n> two\n",
    "- a ^x\n- b\n\n1. a ^x\n\n2. b\n\n- outer\n  - inner ^inner\n",
    "*hello ^em*\n\n[hello ^label](https://example.com)\n\none ^first\ntwo ^second\n\nhello\n^next\n\nhello^tight\n\nhello ^trail  \n",
    "hello \\^escaped\n\nhello ^bad_id\n\nhello ^Not-Hex-123\n\n`code ^id` and\n\n^orphan\n\nhello\n\n^abc\n# Heading\n",
    "a^b^\n\ne = mc^2^ and a ^b\n\na ^b^ c ^abc\n\na ^abc^\n",
    "$\nf ^a",
    "$\r\nf ^a\r\n\r\nx\r\ny\rz ^a\r",
    "a ^ b ^- c ^--x-- d ^\n\na ^é\n\na ^a.b\n\na\t^a\n\na\u00a0^a\n\na\u3000^a\n\na\ufeff^a\n\né日 ^a\n",
    " ^a\n\nx\n ^a\n\nx\n\t^a\n\nx  \n ^a\n\nx ^a\ny\n\nx ^^a\n\nx ^a^b\n\nx ^ ^b\n\nx &nbsp;^a\n\nx&#32;^a\n\nx\\ ^a\n",
    "*x* ^a\n\n**x ^a\n\n`x ^a\n\n[x ^a\n\n[x](u) ^a\n\n[x](u ^a\n\n<b> ^a\n\nx <!-- ^a\n\nhttp://a.com/ ^a\n\na@b.cc ^a\n",
    "# h ^a\n\n## h ^a ##\n\n### ^a\n\n#### h ^a #\n\nh ^a\n===\n\nh\ni ^b\n---\n\n# h ^a {#i .c}\n\n# h {#i} ^b\n\n# x  ^a  \n",
    "Para ^abc\n\n# abc\n\n# a\n\nx ^a\n\n# ^a\n\n## a ^b\n\ny ^a-1\n\nz ^-1\n\n#\n",
    "> x ^a\n> y\n\n> x ^a\n\ny ^a\n\n> x ^a\n>\n> y ^a\n\n> > x ^a\n>\n> y ^a\n\n> x\nlazy ^a\n\n> - x ^a\n>\n> y ^a\n",
    "- x ^a\n\n  y ^b\n- x ^a\n\n  y ^a\n- x ^a\n  - y ^a\n- > x ^a\n\n  y ^a\n- # h ^a\n",
    "- [ ] ^a\n- [x] ^a\n- [x] x ^a\n- [ ]  ^c\n- [x]^a\n- [x] x\n  y ^a\n- [ ] *x* ^a\n- [ ] x ^a\n  - [x] y ^a\n",
    "| A | B |\n| - | - |\n| x | y ^cell |\n\n| a ^x | b |\n|---|---|\n| c | d |\n\n| a | b |\n|---|---|\n| c | d ^x |\n| e | f |\n",
    "| a | b |\n|---|---|\n| c | d\\|e ^x |\n\n| a | b |\n|---|---|\n| c\\|d | e \\| ^x |\n\n| a | b |\n|---|---|\n| c | [x] ^x |\n| [ ] ^y |\n\np\\|q ^x\n| a |\n|---|\n",
    "+---+---+\n| a | b ^x |\n+===+===+\n| c | d ^y |\n+---+---+\n\n+-----+\n| a   |\n|     |\n| b ^x|\n+-----+\n\n+--------+\n| > a ^x |\n+--------+\n\nz ^x\n",
    "a ^t\n: b ^d\n: c\n\napple ^fruit\n: red fruit ^red\n\nterm ^t\n\n: d ^d\n\n  e ^t\n\n> a\n> : b ^x\n",
    "> [!note] title ^a\n> body ^b\n\n> [!note] t ^a\n> body ^a\n\n> [!NOTE]\n> body ^a\n\n>>>\nx ^a\n\ny ^a\n>>>\n\n-# sub ^a\n",
    "[^f]: note ^a\n\n    more ^a\n\nx[^f] ^b ^[note ^a] ^c\n\n[r]: /u\nz ^a\n\n[r]: /u ^a\n",
    "a ^a\t\n\nb ^b \t\n\nc ^c\t\n\n",
    "> > x ^q\n>\n> y\n\n# q\n\n# ^q\n"
  ]

  @documents @documents ++ for(markdown <- @block_id_documents, options <- @block_id_options, do: {markdown, options})

  @block_directive_options [
    [extension: [block_directive: true], render: [sourcepos: true]],
    [
      extension: [
        block_directive: true,
        ofm_block_ids: true,
        table: true,
        description_lists: true,
        alerts: true,
        multiline_block_quotes: true,
        ofm_callouts: true
      ],
      render: [sourcepos: true]
    ],
    [
      extension: [
        block_directive: true,
        footnotes: true,
        tasklist: true,
        grid_table: true,
        math_dollars: true,
        math_dollars_block: true,
        ofm_comments: true
      ],
      parse: [sourcepos_chars: true],
      render: [sourcepos: true, unsafe: true]
    ],
    [extension: [block_directive: true, greentext: true, subtext: true, phoenix_heex: true], render: [compact_html: true, escape: true]],
    [extension: [description_lists: true], render: [sourcepos: true]]
  ]

  @block_directive_documents [
    ":::warning\nA paragraph.\n\n- item one\n- item two\n:::\n",
    "::::outer\n:::inner\nParagraph\n:::\n::::\n\n::::\nx\n:::\ny\n::::\n",
    ":::a\nx\n::: b\ny\n:::  \t\nz\n",
    ":::a\nx\n   :::\n:::b\nx\n    :::\n:::\n",
    "  :::a\n  x\n    y\n z\n:::\n\n\t:::b\nc\n:::",
    ":::a &amp; &lt;b&gt; \\* \\: \"q\"\nx\n:::\n\n:::  spaced  \nx\n:::\n\n::: :x\n:::\n\n:::Day 1: at 10:30\n:::\n",
    "> :::a\n> x\nlazy\n> :::\n\n> :::b\n> y\n:::\n",
    "- :::foo\nbar\n\n- :::foo\n  a\n\nbar\n",
    "- item one\n\n  :::foo bar\n  P1\n\n  P2\n  :::\n- item two\n",
    ":::\n- ```rust\n  code\n:::\n\n:::\n- [a]: /u\n:::\n\n[a]\n\n:::\n1. foo\n2. bar\n:::\n",
    "- a\n- :::b\n\n  c\n  :::\n- d\n",
    "- a\n- :::b\n  c\n  :::\n- d\n\n:::e\n\n:::\n",
    ":::\n\n",
    ":::warn\n",
    ":::",
    ":::a\np\n:::\nlazy\n\n:::b\np\n\n:::\n",
    ":::a\r\nx\r\n:::\r\n\r\n:::b\rx\r:::\r",
    ":::a\nx ^b\n:::\n\n:::c\nx ^d\n\n> y ^d\n:::\n\n:::e ^f\ng\n:::\n",
    "::\nx\n::\n\n:::a\n\\:::\n:::\n",
    ":::a\n```\ncode\n:::\n```\n:::\n\n:::b\n| a |\n| - |\n:::\n",
    ":::a\n[^f]: n\n\n    m\n:::\n\nx[^f]\n\nt\n: :::c\n  y\n  :::\n",
    ":::a\n+---+\n| x |\n+---+\n:::\n\n>>>\n:::b\nx\n>>>\n:::\n",
    String.duplicate("::: x\n", 105)
  ]

  @documents @documents ++ for(markdown <- @block_directive_documents, options <- @block_directive_options, do: {markdown, options})

  @url_rewriter_options [
    [extension: [image_url_rewriter: "https://safe.example.com?url={@url}", link_url_rewriter: "https://safe.example.com/norefer?url={@url}"]],
    [
      extension: [
        image_url_rewriter: "{@url}/{@url}",
        link_url_rewriter: "<\"&'> {@url} é %20 %zz",
        autolink: true,
        wikilinks_title_after_pipe: true,
        footnotes: true
      ],
      render: [sourcepos: true]
    ],
    [
      extension: [image_url_rewriter: "", link_url_rewriter: "javascript:{@url}", autolink: true, link_attributes: true],
      render: [unsafe: true, attributes: true, figure_with_caption: true]
    ],
    [extension: [link_url_rewriter: "{@URL}", autolink: true], parse: [relaxed_autolinks: true], render: [unsafe: true]],
    [extension: [image_url_rewriter: "x"], render: [escape: true]]
  ]

  @url_rewriter_documents [
    "![](http://unsafe.example.com/bad.png)\n\n[my link](http://unsafe.example.com/bad)\n",
    "[a](<> \"t\") ![b](u \"t\") [](u) ![](u)\n",
    "[x](javascript:alert(1)) ![y](javascript:x) [z](data:image/png;base64,x) ![w](data:image/png;base64,x)\n",
    "<http://a.com> <a@b.cc> www.a.com http://b.com/{@url}\n",
    "[r] ![r]\n\n[r]: /u?a=b&c=d \"T\"\n",
    "[a ![b](i)](l) ![a [b](l) c](i)\n",
    "[a](u%20v \"t\") [b](</a b>) [c](\\{@url\\})\n",
    "[[w]] [[x|y]] ![[e]] x[^f]\n\n[^f]: n\n",
    "[a](u){.c #i k=v} ![a](u){.c}\n\n<a href=\"x\">raw</a>\n"
  ]

  @documents @documents ++ for(markdown <- @url_rewriter_documents, options <- @url_rewriter_options, do: {markdown, options})

  test "parse_document/2 parses hand-written documents as mdex_native does" do
    for {markdown, options} <- @documents do
      {:ok, reference_document} = Reference.parse_document(markdown, options)

      assert {markdown, MDExPure.parse_document(markdown, options)} == {markdown, {:ok, reference_document}}
    end
  end

  test "to_html/2 renders hand-written documents as mdex_native does" do
    for {markdown, options} <- @documents do
      assert {markdown, MDExPure.to_html(markdown, options)} == {markdown, Reference.to_html(markdown, options)}
    end
  end

  test "to_xml/2 renders hand-written documents as mdex_native does" do
    for {markdown, options} <- @documents do
      assert {markdown, MDExPure.to_xml(markdown, options)} == {markdown, Reference.to_xml(markdown, options)}
    end
  end

  test "to_markdown/2 writes mdex_native's documents of hand-written Markdown as mdex_native does" do
    for {markdown, options} <- @documents do
      {:ok, reference_document} = Reference.parse_document(markdown, options)

      assert {markdown, MDExPure.to_markdown(reference_document, options)} ==
               {markdown, Reference.to_markdown(reference_document, options)}
    end
  end

  @tag :exhaustive
  @tag timeout: 300_000
  test "HTML of tables at comrak's limits" do
    short_rows = fn rows -> String.duplicate("|", 1_001) <> "\n" <> String.duplicate("|-", 1_000) <> "|\n" <> String.duplicate("|a\n", rows) end
    border = "+" <> String.duplicate("-", 2_003) <> "+\n"

    in_a_cell =
      border <> (short_rows.(300) |> String.split("\n", trim: true) |> Enum.map_join(&("| " <> String.pad_trailing(&1, 2_001) <> " |\n"))) <> border

    documents = [
      short_rows.(500) <> "\n" <> in_a_cell,
      in_a_cell <> "\n" <> short_rows.(500),
      String.duplicate("|a", 65_535) <> "|\n" <> String.duplicate("|-", 65_535) <> "|\na\n",
      String.duplicate("|a", 65_536) <> "|\n" <> String.duplicate("|-", 65_536) <> "|\na\n",
      String.duplicate("|", 1_001) <> "\n" <> String.duplicate("|-", 1_000) <> "|\n" <> String.duplicate("|a\n", 510),
      "---\n" <>
        String.duplicate("a", 600_000) <>
        "\n---\n" <> String.duplicate("|", 1_001) <> "\n" <> String.duplicate("|-", 1_000) <> "|\n" <> String.duplicate("|a\n", 510)
    ]

    for markdown <- documents do
      options = [extension: [table: true, grid_table: true, front_matter_delimiter: "---"], render: [sourcepos: true]]
      assert Reference.same?(:markdown_to_html, [[markdown, options]], [MDExPure.to_html(markdown, options)])
    end
  end

  @tag :exhaustive
  test "grid table width of every character" do
    options = [extension: [grid_table: true], render: [sourcepos: true]]
    chars = Enum.concat([1..8, [0x0B, 0x0C], 0x0E..0x1F, 0x7F..0xD7FF, 0xE000..0x10FFFF])

    for chunk <- Enum.chunk_every(chars, 64) do
      rows = for char <- chunk, do: ["|", <<char::utf8>>, String.duplicate(" ", 4 - MDExPure.Unicode.width(char)), "|\n"]
      markdown = IO.iodata_to_binary(["+----+\n", rows, "+----+\n"])
      {:ok, html} = MDExPure.to_html(markdown, options)

      assert String.starts_with?(html, "<table")

      assert Reference.same?(:markdown_to_html, [[markdown, options]], [{:ok, html}]),
             "a character from #{hd(chunk)} to #{List.last(chunk)} has another width in comrak"
    end
  end

  test "HTML of a grid table of 40,000 cells" do
    separator = "+" <> String.duplicate("-+", 200) <> "\n"
    markdown = separator <> String.duplicate("|" <> String.duplicate("a|", 200) <> "\n" <> separator, 200)
    options = [extension: [grid_table: true]]

    assert MDExPure.to_html(markdown, options) == Reference.to_html(markdown, options)
  end

  test "reference expansion limit counts the bytes after the front matter" do
    markdown =
      "---\n" <> String.duplicate("a", 200_000) <> "\n---\n[a]: /" <> String.duplicate("u", 1_000) <> "\n\n" <> String.duplicate("[a] ", 150) <> "\n"

    options = [extension: [front_matter_delimiter: "---"]]
    {:ok, reference_html} = Reference.to_html(markdown, options)
    {:ok, html} = MDExPure.to_html(markdown, options)

    assert html == reference_html
    assert length(String.split(html, "<a ")) == 100
  end

  test "XML of Markdown keeps the space of a link reference label that ends in U+0085" do
    markdown = "[a\u0085]: d"
    options = [parse: [leave_link_reference_definitions: true]]

    assert {:ok, xml} = MDExPure.to_xml(markdown, options)
    assert {:ok, xml} == Reference.to_xml(markdown, options)
    assert xml =~ ~s(label="a ")
  end

  test "XML of a document drops the space of a link reference label that ends in U+0085" do
    markdown = "[a\u0085]: d"
    options = [parse: [leave_link_reference_definitions: true]]
    {:ok, document} = MDExPure.parse_document(markdown, options)

    assert {:ok, document_xml} = MDExPure.to_xml(document, options)
    assert {:ok, document_xml} == Reference.to_xml(document, options)
    assert document_xml =~ ~s(label="a")
  end

  test "to_html/2 drops the attributes that are not attribute names" do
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
      reference = Reference.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)

      assert {options, MDExPure.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)} == {options, reference}
    end
  end

  @raw_html [
    "<code>{a}</code>{b}<CODE>{c}</cOdE>{d}<Code x>{e}",
    "<code/>{a}</code>{b}",
    "<code>{a}<b>{b}</b><br>{c}<br/>{d}</b>{e}</code>{f}",
    "<code><a>{a}<code>{b}</a>{c}</code>{d}</code>{e}",
    "<a><code>{a}</a>{b}",
    "<code x='{a}' y=\"{b}\" z={c}>{d}</code {e}>{f}",
    "<code x='>{a}",
    "<code x=\">{a}",
    "<code>{a}<b x='>{b}",
    "<code>{a}<b",
    "<code>{a}<b{c}",
    "<code>{a}<b x{c}",
    "<code>{a}</b",
    "<code>{a}<",
    "<code>{a}</",
    "<code>{a}<!",
    "<code>{a}< b>{b}</ c>{c}</>{d}<3{e}",
    "<code>{a}<!-- {b} -->{c}<!-->{d}<!--->{e}<!-- {f} --!>{g}<!-- {h} ->{i}",
    "<code>{a}<!--{b}--",
    "<code>{a}<!{b}>{c}<?{d}>{e}</ {f}>{g}<!DOCTYPE {h}>{i}<!doctype",
    "<code>{a}<![CDATA[{b}]]>{c}",
    "<code><svg>{a}<![CDATA[{b}>]{c}]]>{d}<![CDATA[{e}",
    "<code><math>{a}<![CDATA[{b}]]]>{c}</math><![CDATA[{d}]]>{e}",
    "<code><plaintext>{a}</plaintext>{b}</code>{c}",
    "<code><textarea x=>{a}</b>{b}</textarea>{c}",
    "<code><textarea x=><b x='{a}'>{b}",
    "<code><xmp x=><code>{a}</code>{b}</code>{c}</code>{d}",
    "<br><code>{a}</br>{b}",
    "<img><code>{a}</img>{b}<input><code>{c}</input>{d}<wbr><code>{e}</wbr>{f}",
    "<code><a>{a}</a>{b}</a>{c}",
    "<code>{a}<select><select><title>{b}",
    "<code>{a}<select></template><title>{b}",
    "<code>{a}<select><template></select><b>{b}</template></template><title>{c}",
    "<code>{a}<frameset><select><title>{b}",
    "<code>{a}<svg><select><title>{b}",
    "<textarea x=>{a}<code>{b}</textarea>{c}</code>{d}",
    "<script x=>{a}<code x='{b}'>{c}<!--<script>{d}</code>{e}</code>{f}",
    "<plaintext x=>{a}<code>{b}</code>{c}",
    "<xmp x=>{a}<svg>{b}</xmp>{c}<code>{d}",
    "<xmp x=>{a}<svg>{b}</svg>{c}<code>{d}",
    "<code>{a}</code><title x=><math>{b}</math>{c}",
    "<math><mi><title x=></x-y>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></xy>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></h6>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></h7>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></h0>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></abcdefghijkl>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></abcdefghijklm>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></jbcdefghijklm>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></kbcdefghijklm>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></abcdefghijklmn>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></jzzzzzzzzzzzz>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></jzzzzzzzzzzzy>{a}<code>{b}</title>{c}<code>{d}",
    "<math><mi><title x=></Aé>{a}<code>{b}</title>{c}<code>{d}",
    "<svg><desc><title x=></x-y>{a}<code>{b}</title>{c}<code>{d}",
    "<title x=></x-y>{a}<code>{b}</title>{c}<code>{d}",
    "<svg><svg><desc><title x=><code>{a}</code></title><code/>{b}",
    "<svg><svg><desc><title></title><code/>{a}",
    "<textarea x=></textarea><code>{a}",
    "<textarea x=><!-- {a} --><code>{b}</textarea>{c}</code>{d}",
    "<textarea x=><code x",
    "<script x=><code>{a}<!--<script>{b}</code>{c}</script>{d}</code>{e}",
    "<title x=><b><code>{a}</title>{b}",
    "<svg><code/>{a}<svg><code/>{b}<code>{c}",
    "<svg><svg><b/><code/>{a}",
    "<svg><svg><x/><code/>{a}",
    "<svg><svg><x><code/>{a}",
    "<svg><title><textarea>{a}<code>{b}</textarea>{c}</title><textarea>{d}<code>{e}",
    "<svg><desc/><textarea><code>{a}",
    "<svg><svg><desc><code/>{a}",
    "<svg><svg><desc/><code/>{a}",
    "<svg><svg><TITLE><code/>{a}",
    "<svg><svg><mi><code/>{a}",
    "<math><math><mi><code/>{a}",
    "<math><math><mo><code/>{a}",
    "<math><math><mn><code/>{a}",
    "<math><math><ms/><code/>{a}",
    "<math><math><mtext><code/>{a}",
    "<math><math><desc><code/>{a}",
    "<svg><svg><foreignObject><code/>{a}</foreignObject><code/>{b}",
    "<svg><svg><desc></title><code/>{a}",
    "<svg><svg><desc></mi><code/>{a}",
    "<math><math><mi></mtext><code/>{a}",
    "<math><math><mi></desc><code/>{a}",
    "<svg><svg><font><code/>{a}",
    "<svg><svg><font COLOR=red><code/>{a}",
    "<svg><svg><font x Size><code/>{a}",
    "<svg><svg><font x= face><code/>{a}",
    "<svg><svg><font x=color><code/>{a}",
    "<svg><svg><font x = 'color'><code/>{a}",
    "<svg><svg><font x='a' size><code/>{a}",
    "<svg><svg><font x=\"a\"face><code/>{a}",
    "<svg><svg><font x=a/ face><code/>{a}",
    "<svg><svg><font x =a face=1><code/>{a}",
    "<svg><svg><font =color><code/>{a}",
    "<svg><svg><font color=><code/>{a}",
    "<svg><svg><font x/color><code/>{a}",
    "<svg><svg><font x /color><code/>{a}",
    "<svg><svg><font/color><code/>{a}",
    "<svg><svg><font color/><code/>{a}",
    "<svg><svg><font x=a\tcolor\n><code/>{a}",
    "<svg><svg><font colors><code/>{a}",
    "<svg><x><code/>{a}</code><p></p><x><code/>{b}",
    "<svg><svg><x></p><code/>{a}",
    "<svg><svg><x></br><code/>{a}",
    "<svg><svg><x></b><code/>{a}",
    "<svg><x></br><code>{a}<![CDATA[{b}>{c}",
    "<svg><svg><x></svg><code/>{a}",
    "<svg><svg><x></math><code/>{a}",
    "<math><math><x></math><code/>{a}",
    "<math><math><x></svg><code/>{a}",
    "<math><math><svg></svg><code/>{a}",
    "<svg><svg><desc></svg><code/>{a}",
    "<math><mi><code/>{a}</mi><x/><code/>{b}",
    "<math><math><annotation-xml encoding=TEXT/HTML><code/>{a}",
    "<math><math><annotation-xml x encoding='application/xhtml+xml' y><code/>{a}",
    "<math><math><annotation-xml ENCODING=\"Application/XHTML+xml\"><code/>{a}",
    "<math><math><annotation-xml encoding=text/xml><code/>{a}",
    "<math><math><annotation-xml encoding><code/>{a}",
    "<math><math><annotation-xml encoding=text/html/><code/>{a}",
    "<math><math><annotation-xml encoding=text/html /><code/>{a}",
    "<math><math><annotation-xml xencoding=text/html><code/>{a}",
    "<svg><svg><annotation-xml encoding=text/html><code/>{a}",
    "<math><math><annotation-xmls encoding=text/html><code/>{a}",
    "<math><math><annotation-xml encoding=text/html></annotation-xml><code/>{a}",
    "<math><math><annotation-xml encoding=text/html></ANNOTATION-XML x><code/>{a}",
    "<math><math><annotation-xml encoding=text/html></annotation-xmls><code/>{a}",
    "<math><math><mi></annotation-xml><code/>{a}",
    "<svg><svg><desc></annotation-xml><code/>{a}",
    "<code>{a}<select><title>{b}",
    "<code>{a}</code><select><title x",
    "<code>{a}<select><title x",
    "<code>{a}<select><textarea>{b}</textarea><title>{c}</title>{d}",
    "<code>{a}<select><input><script>{b}",
    "<code>{a}<select><keygen><style>{b}",
    "<code>{a}<select></select><title>{b}",
    "<code>{a}<select><script>{b}</script><b>{c}<template><b>{d}</template><xmp>{e}",
    "<code>{a}<select><template><template></template><iframe>{b}",
    "<code>{a}<select><template><template></template></template><noscript>{b}",
    "<code>{a}<select><template></template></select><noscript>{b}",
    "<code>{a}<frameset><noframes>{b}</noframes><b>{c}<noembed>{d}",
    "<code>{a}<frameset></frameset><plaintext>{b}",
    "<code x = y z = 'w' / q=1/>{a}",
    "<code =x>{a}</code = >{b}",
    "<code\f>{a}</code\r>{b}<code\n/>{c}",
    "<codes>{a}<code7>{b}<co-de>{c}<code>{d}</CODES>{e}</code7>{f}",
    "<abcdefghijklmnopq><code>{a}</ABCDEFGHIJKLMNOPQ>{b}",
    "<code><script>{a}</script></code>{y}",
    "<code><script></scripts></code>{y}</script></code>{z}",
    "<code><script></script x='{q}'></code>{y}",
    "<code><script></script/></code>{y}",
    "<code><script></SCRIPT\n></code>{y}",
    "<code><script></script{a}</script></code>{y}",
    "<code><script></ script></code>{y}</script></code>{z}",
    "<code><script><script></code>{y}</script></code>{z}",
    "<code><script><!-<script></script></code>{y}</script></code>{z}",
    "<code><script><! --<script></script></code>{y}</script></code>{z}",
    "<code><script><<!--<script></script></code>{y}</script></code>{z}",
    "<code><script><!--</script></code>{y}",
    "<code><script><!--</scripts></code>{y}</script></code>{z}",
    "<code><script><!--</script {q}",
    "<code><script><!--<script></script></code>{y}</script></code>{z}",
    "<code><script><!--<SCRIPT></script></code>{y}</script></code>{z}",
    "<code><script><!--<script/</script></code>{y}</script></code>{z}",
    "<code><script><!--<script\t</script></code>{y}</script></code>{z}",
    "<code><script><!--<scriptx></script></code>{y}</script></code>{z}",
    "<code><script><!--<abcdef></script></code>{y}</script></code>{z}",
    "<code><script><!--<scrip></script></code>{y}</script></code>{z}",
    "<code><script><!--<script",
    "<code><script><!---><script></script></code>{y}</script></code>{z}",
    "<code><script><!--><script></script></code>{y}</script></code>{z}",
    "<code><script><!--x><script></script></code>{y}</script></code>{z}",
    "<code><script><!--x--><script></script></code>{y}</script></code>{z}",
    "<code><script><!--x---><script></script></code>{y}</script></code>{z}",
    "<code><script><!--x-><script></script></code>{y}</script></code>{z}",
    "<code><script><!--x--y><script></script></code>{y}</script></code>{z}",
    "<code><script><!--x--<script></script></code>{y}</script></code>{z}",
    "<code><script><!--x<</script></code>{y}</script></code>{z}",
    "<code><script><!--<script>--></script></code>{y}</script></code>{z}",
    "<code><script><!--<script>---></script></code>{y}</script></code>{z}",
    "<code><script><!--<script>-></script></code>{y}</script></code>{z}",
    "<code><script><!--<script>--x></script></code>{y}</script></code>{z}",
    "<code><script><!--<script>--</script></code>{y}</script></code>{z}",
    "<code><script><!--<script></SCRIPT></script></code>{y}</script></code>{z}",
    "<code><script><!--<script></scriptx></script></code>{y}</script></code>{z}",
    "<code><script><!--<script></abcdef></script></code>{y}</script></code>{z}",
    "<code><script><!--<script></script/</script></code>{y}</script></code>{z}",
    "<code><script><!--<script></script\f</script></code>{y}</script></code>{z}",
    "<code><script><!--<script><</script></code>{y}</script></code>{z}",
    "<code><script><!--<script></script><script></script></code>{y}</script></code>{z}",
    "<code><title>{a}</title></code>{y}",
    "<code><title></titles></code>{y}</title></code>{z}",
    "<code><title></title{a}</code>{y}</title></code>{z}",
    "<code><title></TITLE\t x='{q}'></code>{y}",
    "<code><title></title/></code>{y}",
    "<code><title></title/ {q}",
    "<code><textarea></title></code>{y}</textarea></code>{z}",
    "<code><title></tit</title></code>{y}",
    "<code><title></</title></code>{y}",
    "<code><title><</title></code>{y}",
    "<code><textarea><b x='{q}'></textarea></code>{y}",
    "<code><title><b x='{q}'></title></code>{y}",
    "<code><style><b x='{q}'></style></code>{y}",
    "<code><iframe><b x='{q}'></iframe></code>{y}",
    "<code><xmp><b x='{q}'></xmp></code>{y}",
    "<code><noembed><b x='{q}'></noembed></code>{y}",
    "<code><noframes><b x='{q}'></noframes></code>{y}",
    "<code><noscript><b x='{q}'></noscript></code>{y}",
    "<code><script><b x='{q}'></script></code>{y}",
    "<code><plaintext><b x='{q}'></plaintext></code>{y}",
    "<code><TEXTAREA><b x='{q}'></TEXTAREA></code>{y}",
    "<code><pre><b x='{q}'></pre></code>{y}",
    "<code><template><b x='{q}'></template></code>{y}",
    "<code><select><b x='{q}'></select></code>{y}",
    "<svg><svg><font x ='>' color><code/>{a}",
    "<svg><svg><font color x><code/>{a}",
    "<code><textarea x=y><b x='{a}'>{b}",
    "<code><textarea x='y'><b x='{a}'>{b}",
    "<code><textarea x><b x='{a}'>{b}",
    "<code><textarea x = ><b x='{a}'>{b}",
    "<code>}</code>}",
    "<code>{</code>{",
    "<code>{a}<select><script>{b}</script></select><title>{c}",
    "<code>{a}<select><template><template></template></select><title>{b}",
    "<code>{a}<select><template><template></template></template></select><title>{b}",
    "<code>{a}<select><template><template><template></template></template></template></select><title>{b}",
    "<code>{a}<select><template><script>{b}",
    "<code>{a}<frameset><noframes>{b}</noframes><b>{c}",
    "<code>{a}<frameset><script>{b}",
    "<code>{a}<select><keygen><style>{b}",
    "<code>{a}<select><input><style>{b}",
    "<code>{a}<select><textarea></textarea><style>{b}",
    "<code>{a}<select><select><style>{b}",
    "<code>{a}<select><b><style>{b}",
    "<code>{a}&amp;lbrace;&amp;rbrace;&lbrace;</code>{b}&amp;lbrace;"
  ]

  test "to_html/2 escapes the braces lol_html reads as text of a code element" do
    for html <- @raw_html, extension <- [[phoenix_heex: true], []] do
      reference =
        Reference.to_html(%MDExPure.Document{nodes: [%MDEx.Raw{literal: html}]}, extension: extension)

      assert {html, MDExPure.to_html(%MDExPure.Document{nodes: [%MDEx.Raw{literal: html}]}, extension: extension)} == {html, reference}
    end
  end

  @shortcode_options [extension: [shortcodes: true], render: [sourcepos: true]]

  test "priv/emoji_shortcodes.tsv has more than 1,900 shortcodes" do
    assert length(shortcodes()) > 1_900
  end

  test "to_html/2 renders every shortcode of priv/emoji_shortcodes.tsv as mdex_native does" do
    markdown = shortcode_markdown()

    assert MDExPure.to_html(markdown, @shortcode_options) == Reference.to_html(markdown, @shortcode_options)
  end

  test "parse_document/2 parses every shortcode of priv/emoji_shortcodes.tsv as mdex_native does" do
    markdown = shortcode_markdown()
    {:ok, reference_document} = Reference.parse_document(markdown, @shortcode_options)

    assert MDExPure.parse_document(markdown, @shortcode_options) == {:ok, reference_document}
  end

  test "dangerous_url?/1 is comrak's dangerous_url" do
    urls =
      ["javascript:alert(1)", "JAVASCRIPT:x", "vbscript:x", "file:///etc/passwd", "data:text/html,x", "data:image/png;base64,AAAA"] ++
        ["DATA:image/gif;x", "data:image/jpeg,", "data:image/webp,", "data:image/svg+xml,x", "data:", "https://elixir-lang.org", "/javascript:x"] ++
        ["", " javascript:x", "java script:x", "mailto:a@b.cc", "javascript", "é"]

    for url <- urls do
      assert {url, MDExPure.dangerous_url?(url)} == {url, Reference.dangerous_url?(url)}
    end
  end

  @unsafe_markdown "<script>attack()</script>"
  @sanitize [[], [rm_tags: ["a"]], :default, :clean]
  @rewrite [[url_relative: {:rewrite_with_base, "https://example.com"}], [url_relative: {:rewrite_with_root, {"https://example.com", "a/b"}}]]

  test "to_html/2 returns MDEx.UnsupportedOptionError for the url_relative: options that rewrite relative URLs" do
    refused = {:error, %MDEx.UnsupportedOptionError{option: :sanitize, parser: MDExPure}}
    {:ok, document} = MDExPure.parse_document(@unsafe_markdown)

    for sanitize <- @rewrite do
      assert MDExPure.to_html(@unsafe_markdown, render: [unsafe: true], sanitize: sanitize) == refused
      assert MDExPure.to_html(document, %{render: %{unsafe: true}, sanitize: sanitize}) == refused
    end
  end

  test "mdex_native rewrites relative URLs with the url_relative: options that to_html/2 refuses" do
    for {sanitize, href} <- Enum.zip(@rewrite, ["https://example.com/b", "https://example.com/a/b"]) do
      assert Reference.to_html("[a](b)", sanitize: Reference.native_sanitize(sanitize)) ==
               {:ok, ~s|<p><a href="#{href}" rel="noopener noreferrer">a</a></p>|}
    end
  end

  test "the functions that write no HTML take sanitize: as mdex_native does" do
    {:ok, document} = MDExPure.parse_document(@unsafe_markdown)

    for sanitize <- @sanitize ++ @rewrite do
      for function <- [:parse_document, :to_xml] do
        options = [render: [unsafe: true], sanitize: sanitize]

        assert {function, apply(MDExPure, function, [@unsafe_markdown, options])} ==
                 {function, apply(Reference, function, [@unsafe_markdown, options])}
      end

      for function <- [:to_xml, :to_markdown] do
        options = [render: [unsafe: true], sanitize: sanitize]
        assert {function, apply(MDExPure, function, [document, options])} == {function, apply(Reference, function, [document, options])}
      end
    end
  end

  test "to_html/2 returns InvalidInputError for Markdown that is not valid UTF-8 before it refuses sanitize:" do
    assert MDExPure.to_html(<<255>>, sanitize: hd(@rewrite)) == {:error, MDEx.InvalidInputError.exception(reason: :invalid_utf8, found: <<255>>)}
  end

  test "to_html/2 returns NimbleOptions.ValidationError for an invalid option before it refuses sanitize:" do
    assert {:error, %NimbleOptions.ValidationError{}} = MDExPure.to_html(<<255>>, sanitize: hd(@rewrite), extension: [table: 1])
  end

  test "mdex_native does not sanitize the HTML with sanitize: nil" do
    options = [render: [unsafe: true], sanitize: nil]
    assert Reference.to_html(@unsafe_markdown, options) == {:ok, "<script>attack()</script>"}
  end

  test "to_html/2 does not sanitize the HTML with sanitize: off" do
    {:ok, document} = MDExPure.parse_document(@unsafe_markdown)

    for sanitize <- [nil, false] do
      options = [render: [unsafe: true], sanitize: sanitize]
      assert MDExPure.to_html(@unsafe_markdown, options) == {:ok, "<script>attack()</script>"}
      assert MDExPure.to_html(document, options) == {:ok, "<script>attack()</script>"}
    end
  end

  test "an option of the wrong type is refused by every function, as mdex_native refuses it" do
    {:ok, document} = MDExPure.parse_document("[a](u)")

    for options <- [
          [extension: [table: 1]],
          [extension: [table: :yes]],
          [parse: [smart: "false"]],
          [render: [unsafe: 0]],
          [parse: [default_info_string: :elixir]],
          [extension: [header_id_prefix: 1]],
          [extension: [front_matter_delimiter: :---]],
          [extension: [link_url_rewriter: :x]],
          [extension: [image_url_rewriter: <<255, "{@url}">>]],
          [extension: [link_url_rewriter: <<255, "{@url}">>]],
          [render: [alert_style: :fancy]],
          [render: [list_style: :dot]],
          [render: [grid_table_width_unit: :px]],
          [render: [width: "80"]],
          [render: [width: -1]],
          [render: [ol_width: -1]],
          %{extension: %{tagfilter: "yes"}, render: %{unsafe: true}}
        ] do
      assert {^options, {:error, %NimbleOptions.ValidationError{}}} = {options, Reference.to_html("no link here", options)}

      for result <- [
            MDExPure.parse_document("no link here", options),
            MDExPure.to_html("no link here", options),
            MDExPure.to_xml("no link here", options),
            MDExPure.to_html(document, options),
            MDExPure.to_xml(document, options),
            MDExPure.to_markdown(document, options)
          ] do
        assert {^options, {:error, %NimbleOptions.ValidationError{}}} = {options, result}
      end
    end
  end

  test "an option value out of mdex_native's range is refused by to_html/2, as mdex_native refuses it" do
    for options <- [
          [render: [width: 2 ** 64]],
          [render: [ol_width: 2 ** 70]],
          [budget: [parse_time: 2 ** 64]],
          [syntax_highlight: [engine: :bogus]]
        ] do
      assert {^options, {:error, %NimbleOptions.ValidationError{}}} = {options, Reference.to_html("x", options)}
      assert {^options, {:error, %NimbleOptions.ValidationError{}}} = {options, MDExPure.to_html("x", options)}
    end
  end

  test "a malformed option is refused by to_html/2" do
    for options <- [
          [extension: [tabel: true]],
          [extension: [table: nil]],
          [extension: "table"],
          [{"extension", []}],
          [extension: [{:strikethrough, true} | :x]],
          [render: [{:unsafe, true} | :x]],
          [sanitize: [{:rm_tags, []} | :x]],
          %{"extension" => %{}},
          [budget: [parse_time: -1]]
        ] do
      assert {^options, {:error, %NimbleOptions.ValidationError{}}} = {options, MDExPure.to_html("x", options)}
    end
  end

  test "Markdown that is not valid UTF-8 returns InvalidInputError, as in mdex_native" do
    functions = [:parse_document, :to_html, :to_xml]

    inputs = [
      <<97, 255, 98>>,
      <<0xE2, 0x82>>,
      <<0xC0, 0x80>>,
      <<0xED, 0xA0, 0x80>>,
      <<0xF4, 0x90, 0x80, 0x80>>,
      "# heading\n\n" <> <<0x80>>,
      "valid" <> <<0xF0, 0x9F, 0x98>>
    ]

    for markdown <- inputs, function <- functions, options <- [[], [sanitize: :default], [budget: [parse_time: 5]]] do
      assert {:error, %{reason: :invalid_utf8}} = apply(Reference, function, [markdown, options])

      assert {markdown, function, options, {:error, MDEx.InvalidInputError.exception(reason: :invalid_utf8, found: markdown)}} ==
               {markdown, function, options, apply(MDExPure, function, [markdown, options])}
    end
  end

  test "an invalid option is refused before Markdown that is not valid UTF-8, as mdex_native refuses it" do
    for function <- [:parse_document, :to_html, :to_xml] do
      assert {:error, %NimbleOptions.ValidationError{}} = apply(Reference, function, [<<255>>, [extension: [table: 1]]])
      assert {:error, %NimbleOptions.ValidationError{}} = apply(MDExPure, function, [<<255>>, [extension: [table: 1]]])
    end
  end

  test "Markdown of noncharacters, a byte order mark and NUL renders, as in mdex_native" do
    for markdown <- ["\uFFFF", "\u{10FFFF}", "\uFEFF", <<0>>] do
      assert {:ok, _html} = Reference.to_html(markdown, [])
      assert {:ok, _html} = MDExPure.to_html(markdown, [])
    end
  end

  test "a key given twice takes its last value, as in mdex_native" do
    markdown = "~~s~~ | a |\n|-|\n"

    for options <- [
          [extension: [strikethrough: true, strikethrough: false]],
          [extension: [strikethrough: false, strikethrough: true]],
          [extension: [table: true], extension: [strikethrough: true]]
        ] do
      assert {options, MDExPure.to_html(markdown, options)} == {options, Reference.to_html(markdown, options)}
    end
  end

  test "a nil group is left out, as in mdex_native" do
    markdown = "~~s~~ | a |\n|-|\n"

    for options <- [
          [extension: nil],
          [extension: nil, parse: nil, render: nil],
          %{extension: nil, parse: %{smart: true}, render: nil}
        ] do
      assert {options, MDExPure.to_html(markdown, options)} == {options, Reference.to_html(markdown, options)}
    end
  end

  test "safe_html/2 without a sanitizer escapes as mdex_native does" do
    pieces = [
      "<code>{a}</code>",
      "<pre><code class=\"x\">{ b }\n}</code></pre>",
      "<p title='{t}'>{p}</p>",
      "&amp;lbrace; &lbrace; &amp;rbrace;",
      "<a href=\"/u?a=1&b=2\">l</a>",
      "<script>{s}</script><code>c</code>",
      "<svg><code>{v}</code></svg>",
      "<textarea><code>{x}</code></textarea>",
      "<!-- {c} --><code>/'\"</code>",
      "é ✓ \u0000 <",
      "<code>a{",
      ""
    ]

    htmls = for a <- pieces, b <- pieces, do: a <> b

    options =
      for braces <- [true, false],
          content <- [true, false],
          do:
            {[sanitize: false, escape: [content: content, curly_braces_in_code: braces]],
             [sanitize: nil, escape_content: content, escape_curly_braces_in_code: braces]}

    calls = for html <- htmls, {option, ammonia} <- options, do: {[html, option], [html, ammonia]}

    assert Reference.same?(:safe_html, Enum.map(calls, &elem(&1, 1)), Enum.map(calls, fn {args, _ammonia} -> apply(MDExPure, :safe_html, args) end))

    for html <- ["<code>{a}</code>/'", ""], {option, ammonia} <- options do
      assert {html, option, MDExPure.safe_html(html, option)} == {html, option, Reference.safe_html(html, ammonia)}
    end
  end

  test "safe_html/2 raises MDEx.UnsupportedOptionError for the url_relative: options that rewrite relative URLs" do
    for sanitize <- @rewrite do
      error = assert_raise MDEx.UnsupportedOptionError, fn -> MDExPure.safe_html("<b>x</b>", sanitize: sanitize) end
      assert {error.option, error.parser} == {:sanitize, MDExPure}
    end
  end

  test "safe_html/2 escapes without sanitizing with sanitize: nil" do
    assert MDExPure.safe_html("<b>x</b>", sanitize: nil) == "&lt;b&gt;x&lt;&#x2f;b&gt;"
  end

  test "safe_html/2 raises NimbleOptions.ValidationError for an invalid option" do
    for {options, key, message} <- [
          {[bogus: 1], :bogus, "unknown option :bogus"},
          {[sanitize: false, escape: [nope: 1]], :nope, "unknown option :nope"},
          {[escape: [:content]], nil, "expected options to be a keyword list, got: [:content]"},
          {[sanitize: false, escape: false], nil, "expected options to be a keyword list, got: false"},
          {[sanitize: false, escape: true], nil, "expected options to be a keyword list, got: true"},
          {:x, nil, "expected options to be a keyword list, got: :x"}
        ] do
      error = assert_raise NimbleOptions.ValidationError, fn -> MDExPure.safe_html("x", options) end
      assert {error.key, Exception.message(error)} == {key, message}
    end

    for options <- [[escape_content: false], [escape: [bogus: true]], [escape: [:curly_braces_in_code]]] do
      assert_raise NimbleOptions.ValidationError, fn -> MDExPure.safe_html("x", [{:sanitize, false} | options]) end
    end
  end

  test "safe_html/2 raises NimbleOptions.ValidationError for a sanitize: value that MDEx.Options refuses" do
    for {sanitize, keys_path, key} <- [{true, [], :sanitize}, {{:custom, %{}}, [], :sanitize}, {[nope: 1], [:sanitize], [:nope]}] do
      error = assert_raise NimbleOptions.ValidationError, fn -> MDExPure.safe_html("x", sanitize: sanitize) end
      assert {sanitize, error.keys_path, error.key} == {sanitize, keys_path, key}
    end
  end

  test "mdex_native's safe_html/2 raises for an unknown option" do
    assert catch_error(Reference.safe_html("x", bogus: 1))
  end

  test "safe_html/2 raises ArgumentError for HTML that is not valid UTF-8, as mdex_native raises" do
    assert_raise ArgumentError, fn -> MDExPure.safe_html(<<255>>, sanitize: false) end
    assert_raise ArgumentError, fn -> MDExPure.safe_html(<<255>>) end
    assert catch_error(Reference.safe_html(<<255>>, sanitize: nil))
    assert catch_error(Reference.safe_html(<<255>>, []))
  end

  test "safe_html/2 raises ArgumentError for an escape flag that is not a boolean, as mdex_native raises" do
    for {flag, ammonia} <- [content: :escape_content, curly_braces_in_code: :escape_curly_braces_in_code], value <- [1, "true"] do
      assert_raise ArgumentError, fn -> MDExPure.safe_html("<code>{a}</code>", sanitize: false, escape: [{flag, value}]) end
      assert catch_error(Reference.safe_html("<code>{a}</code>", [{:sanitize, nil}, {ammonia, value}]))
    end
  end

  test "safe_html/2 escapes the content by default, as mdex_native does with escape_content: true" do
    assert MDExPure.safe_html("<code>{a}</code>/'", sanitize: false) ==
             Reference.safe_html("<code>{a}</code>/'", sanitize: nil, escape_content: true)
  end

  test "safe_html/2 takes the default of an escape setting given as nil" do
    for {escape, same_as} <- [
          {nil, []},
          {[content: nil], [content: true]},
          {[curly_braces_in_code: nil], [curly_braces_in_code: true]},
          {[content: false, curly_braces_in_code: nil], [content: false]}
        ] do
      assert {escape, MDExPure.safe_html("<code>{a}</code>/'", sanitize: false, escape: escape)} ==
               {escape, MDExPure.safe_html("<code>{a}</code>/'", sanitize: false, escape: same_as)}
    end
  end

  @inner_paragraph %MDEx.Paragraph{nodes: [%MDEx.Text{literal: "inner"}]}
  @outer_heading %MDEx.Heading{level: 1, nodes: [%MDEx.Text{literal: "t"}]}
  @nested_document %{
    nodes: [@outer_heading, %{__struct__: MDEx.Document, nodes: [@inner_paragraph], sourcepos: %MDEx.Sourcepos{}}],
    sourcepos: %MDEx.Sourcepos{}
  }

  test "to_html/2 writes a nested MDEx.Document in place of it" do
    assert MDExPure.to_html(@nested_document, []) == {:ok, "<h1>t</h1>\n<p>inner</p>"}
  end

  test "to_markdown/2 writes a nested MDEx.Document in place of it" do
    assert MDExPure.to_markdown(@nested_document, []) == {:ok, "# t\n\ninner"}
  end

  test "to_xml/2 writes a nested MDEx.Document as a document element" do
    assert MDExPure.to_xml(@nested_document, []) ==
             {:ok,
              "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading level=\"1\">\n    <text xml:space=\"preserve\">t</text>\n  </heading>\n  <document xmlns=\"http://commonmark.org/xml/1.0\">\n    <paragraph>\n      <text xml:space=\"preserve\">inner</text>\n    </paragraph>\n  </document>\n</document>"}
  end

  test "a nested bare map returns DecodeError" do
    bare = %{@nested_document | nodes: [@outer_heading, %{nodes: [@inner_paragraph], sourcepos: %MDEx.Sourcepos{}}]}

    for function <- [:to_html, :to_xml, :to_markdown] do
      assert {:error, %MDEx.DecodeError{}} = apply(MDExPure, function, [bare, []])
    end
  end

  test "a document mdex_native cannot read returns DecodeError, for every field of every node" do
    sourcepos = %MDEx.Sourcepos{start: {1, 1}, end: {1, 2}}

    wrong = [
      nil,
      true,
      -1,
      0,
      1,
      7,
      256,
      2 ** 32,
      2 ** 64,
      1.5,
      "",
      "é",
      <<255>>,
      <<1::3>>,
      :bogus,
      :note,
      [],
      ["a"],
      [:x],
      [{"a", "b"}],
      {"a", 1},
      %{},
      sourcepos
    ]

    nodes =
      for %{sourcepos: _} = node <- Reference.structs() do
        node = %{node | sourcepos: sourcepos}
        node = if Map.has_key?(node, :ref_num), do: %{node | ref_num: 1, ix: 1}, else: node

        if Map.has_key?(node, :title) and node.title == nil and node.__struct__ in [MDEx.Link, MDEx.Image],
          do: %{node | title: ""},
          else: node
      end

    assert length(nodes) == 58

    variants =
      Enum.flat_map(nodes, fn node ->
        keys = node |> Map.keys() |> List.delete(:__struct__) |> Enum.sort()

        [node, Map.put(node, :extra, <<255>>)] ++
          Enum.map(keys, &Map.delete(node, &1)) ++
          for(key <- keys, key != :sourcepos, value <- wrong, do: Map.put(node, key, value)) ++
          for(
            value <- [
              nil,
              %{start: {1, 1}, end: {1, 1}},
              %MDEx.Sourcepos{start: {-1, 1}, end: {1, 1}},
              %MDEx.Sourcepos{start: {1, 1, 1}, end: {1, 1}}
            ],
            do: Map.put(node, :sourcepos, value)
          )
      end)

    attributes = %MDEx.Attributes{id: "i", classes: ["c"], pairs: [{"k", "v"}]}
    column = %MDEx.GridTableColumn{alignment: :left, width: 1}

    parts =
      for(
        key <- [:id, :classes, :pairs],
        value <- wrong,
        do: %MDEx.Code{literal: "c", num_backticks: 1, attrs: Map.put(attributes, key, value), sourcepos: sourcepos}
      ) ++
        for(key <- [:alignment, :width], value <- wrong, do: %MDEx.GridTable{columns: [Map.put(column, key, value)], sourcepos: sourcepos}) ++
        [
          %MDEx.Code{literal: "c", attrs: Map.from_struct(attributes), sourcepos: sourcepos},
          %MDEx.GridTable{columns: [Map.from_struct(column)], sourcepos: sourcepos}
        ]

    paragraph = &%MDEx.Paragraph{nodes: &1, sourcepos: sourcepos}
    text = %MDEx.Text{literal: "t", sourcepos: sourcepos}

    nested = [
      paragraph.([Map.put(text, :nodes, [%{text | literal: <<255>>}])]),
      paragraph.([Map.put(text, :nodes, nil)]),
      paragraph.([%MDExPure.Document{nodes: [text], sourcepos: sourcepos}]),
      paragraph.([%{literal: "x"}]),
      paragraph.([:x]),
      paragraph.([[text]]),
      paragraph.([sourcepos])
    ]

    documents =
      Enum.map(variants ++ parts ++ nested, &%MDExPure.Document{nodes: [&1], sourcepos: sourcepos}) ++
        [
          %MDExPure.Document{nodes: [], sourcepos: nil},
          %MDExPure.Document{nodes: nil, sourcepos: sourcepos},
          Map.delete(%MDExPure.Document{}, :nodes)
        ]

    for function <- [:to_html, :to_xml, :to_markdown] do
      args = for document <- documents, do: [document, []]
      expected = Reference.invalid_documents(function, args)

      actual =
        for [document, options] <- args do
          try do
            case apply(MDExPure, function, [document, options]) do
              {:error, %MDEx.DecodeError{}} -> true
              {:ok, _output} -> false
            end
          rescue
            _exception -> :raised
          end
        end

      differ =
        for {document, pure, native} <- Enum.zip([documents, actual, expected]),
            native != :raised and pure == true != native,
            do: {document, pure, native}

      assert {function, Enum.take(differ, 3)} == {function, []}
      assert Enum.count(expected, &(&1 == true)) > 1000
    end
  end

  test "documents mdex_native reads but the parser never builds render as in mdex_native" do
    sourcepos = %MDEx.Sourcepos{start: {1, 1}, end: {1, 1}}
    text = &%MDEx.Text{literal: &1, sourcepos: sourcepos}
    paragraph = &%MDEx.Paragraph{nodes: &1, sourcepos: sourcepos}
    document = &%MDExPure.Document{nodes: &1, sourcepos: sourcepos}
    code_block = %MDEx.CodeBlock{fenced: true, fence_char: "`", fence_length: 3, info: "", literal: "x\n", closed: true, sourcepos: sourcepos}
    comment = %MDEx.MultilineComment{literal: "c", closed: true, sourcepos: sourcepos}
    block_id = %MDEx.BlockId{name: "bid", sourcepos: sourcepos}

    documents = [
      document.([paragraph.([document.([text.("x")])])]),
      document.([paragraph.([document.([])]), paragraph.([text.("y")])]),
      document.([text.("x")]),
      document.([paragraph.([Map.put(text.("a"), :nodes, [text.("b")])])]),
      document.([paragraph.([Map.put(%MDEx.Code{literal: "c", num_backticks: 1, sourcepos: sourcepos}, :nodes, [text.("d")])])]),
      document.([
        paragraph.([
          Map.put(%MDEx.SoftBreak{sourcepos: sourcepos}, :nodes, [text.("e")]),
          Map.put(%MDEx.HtmlInline{literal: "<b>", sourcepos: sourcepos}, :nodes, [text.("f")])
        ])
      ]),
      document.([
        %{code_block | nodes: [paragraph.([text.("g")])]},
        Map.put(%MDEx.ThematicBreak{sourcepos: sourcepos}, :nodes, [paragraph.([text.("h")])])
      ]),
      document.([paragraph.([%MDEx.Image{url: "u", title: "", nodes: [Map.put(text.("i"), :nodes, [text.("j")])], sourcepos: sourcepos}])]),
      document.([Map.put(paragraph.([text.("a")]), :extra, 1)]),
      document.([%{code_block | fence_char: "~~"}, %{code_block | fence_char: ""}, %{code_block | fence_char: "é"}]),
      document.(
        for(
          type <- [0, 1, 6, 7, 255, 256, 257, 262, 300, 2 ** 32 - 1],
          do: %MDEx.HtmlBlock{block_type: type, literal: "<!--\n", sourcepos: sourcepos}
        ) ++ [paragraph.([text.("p")])]
      ),
      document.([%MDEx.Heading{level: 6, nodes: [text.("h")], sourcepos: sourcepos}]),
      document.([
        paragraph.(
          for literal <- ["<script>alert(1)</script>", "", "|", "~", "~~", "==", "++", "&"],
              do: %MDEx.EscapedTag{literal: literal, nodes: [text.("t")], sourcepos: sourcepos}
        ),
        paragraph.([
          %MDEx.Image{
            url: "u",
            title: "",
            nodes: [%MDEx.EscapedTag{literal: "\"x", nodes: [text.("t")], sourcepos: sourcepos}],
            sourcepos: sourcepos
          },
          %MDEx.Image{
            url: "u",
            title: "",
            nodes: [%MDEx.EscapedTag{literal: "~", nodes: [text.("t")], sourcepos: sourcepos}],
            sourcepos: sourcepos
          }
        ]),
        %MDEx.Heading{level: 1, nodes: [%MDEx.EscapedTag{literal: "<b>", nodes: [text.("t")], sourcepos: sourcepos}], sourcepos: sourcepos}
      ]),
      document.([
        %MDEx.Table{
          alignments: [:none],
          nodes: [
            %MDEx.HtmlBlock{block_type: 6, literal: "<caption>c</caption>\n", sourcepos: sourcepos},
            %MDEx.TableRow{header: true, nodes: [%MDEx.TableCell{nodes: [text.("a")], sourcepos: sourcepos}], sourcepos: sourcepos},
            %MDEx.TableRow{nodes: [%MDEx.TableCell{nodes: [text.("b")], sourcepos: sourcepos}], sourcepos: sourcepos}
          ],
          sourcepos: sourcepos
        },
        %MDEx.Table{alignments: [:none], nodes: [text.("t")], sourcepos: sourcepos},
        %MDEx.Table{
          alignments: [:left, :right],
          nodes: [
            %MDEx.TableRow{header: true, nodes: [%MDEx.TableCell{nodes: [text.("a")], sourcepos: sourcepos}], sourcepos: sourcepos},
            text.("t")
          ],
          sourcepos: sourcepos
        },
        %MDEx.Table{
          alignments: [:none],
          nodes: [%MDEx.TableRow{header: true, nodes: [text.("t")], sourcepos: sourcepos}],
          sourcepos: sourcepos
        },
        %MDEx.Table{
          alignments: [:left, :right],
          nodes: [%MDEx.TableRow{nodes: [text.("t"), %MDEx.TableCell{nodes: [text.("c")], sourcepos: sourcepos}], sourcepos: sourcepos}],
          sourcepos: sourcepos
        }
      ]),
      document.([%MDEx.TableRow{header: true, sourcepos: sourcepos}]),
      document.([%MDEx.BlockQuote{nodes: [%MDEx.TableRow{sourcepos: sourcepos}], sourcepos: sourcepos}]),
      document.([
        %MDEx.GridTable{nodes: [text.("t")], sourcepos: sourcepos},
        %MDEx.GridTable{nodes: [%MDEx.GridTableRow{section: :body, nodes: [text.("t")], sourcepos: sourcepos}], sourcepos: sourcepos},
        %MDEx.GridTable{
          nodes: [
            %MDEx.GridTableRow{section: :head, sourcepos: sourcepos},
            text.("t"),
            %MDEx.GridTableRow{section: :head, sourcepos: sourcepos},
            %MDEx.GridTableRow{section: :foot, sourcepos: sourcepos}
          ],
          sourcepos: sourcepos
        }
      ]),
      document.(for section <- [:head, :body, :foot], do: %MDEx.GridTableRow{section: section, sourcepos: sourcepos}),
      document.([
        paragraph.([
          text.("a"),
          Map.put(%MDEx.BlockId{name: "", sourcepos: sourcepos}, :nodes, [text.("t")]),
          Map.put(%MDEx.CommentInline{literal: "<!-- c -->", sourcepos: sourcepos}, :nodes, [text.("t")]),
          text.("b")
        ]),
        Map.put(%MDEx.MultilineComment{literal: "%%\nc\n%%", closed: true, sourcepos: sourcepos}, :nodes, [paragraph.([text.("t")])]),
        Map.put(%MDEx.LinkReferenceDefinition{label: "x", url: "/u", title: "", sourcepos: sourcepos}, :nodes, [paragraph.([text.("t")])])
      ]),
      document.(
        for label <- [" a  b ", "x\ny", "a\tb", "A\u00A0B", "\n", "É  é"],
            do: %MDEx.LinkReferenceDefinition{label: label, url: "/u", title: "", sourcepos: sourcepos}
      ),
      document.([
        %MDEx.Table{
          alignments: [:left, :right],
          nodes: [
            %MDEx.TableRow{header: true, nodes: [%MDEx.TableCell{nodes: [text.("a")], sourcepos: sourcepos}], sourcepos: sourcepos},
            comment,
            %MDEx.TableRow{nodes: [comment, %MDEx.TableCell{nodes: [text.("b")], sourcepos: sourcepos}], sourcepos: sourcepos}
          ],
          sourcepos: sourcepos
        },
        %MDEx.GridTable{
          nodes: [%MDEx.GridTableRow{section: :body, sourcepos: sourcepos}, comment, %MDEx.GridTableRow{section: :body, sourcepos: sourcepos}],
          sourcepos: sourcepos
        }
      ]),
      document.([%MDEx.TableRow{header: true, sourcepos: sourcepos}, comment, %MDEx.TableRow{sourcepos: sourcepos}]),
      document.([%MDEx.GridTableRow{section: :head, sourcepos: sourcepos}, comment, %MDEx.GridTableRow{section: :head, sourcepos: sourcepos}]),
      document.([%MDEx.TableRow{nodes: [paragraph.([text.("p")]), block_id], sourcepos: sourcepos}]),
      document.([
        %MDEx.GridTable{
          columns: [%MDEx.GridTableColumn{alignment: :none, width: 1}, %MDEx.GridTableColumn{alignment: :none, width: 1}],
          nodes: [%MDEx.GridTableRow{section: :body, nodes: [paragraph.([text.("p")]), block_id], sourcepos: sourcepos}],
          sourcepos: sourcepos
        }
      ])
    ]

    differ =
      for document <- documents,
          function <- [:to_html, :to_xml, :to_markdown],
          options <- [[], [render: [unsafe: true]], [extension: [ofm_block_ids: true]]],
          expected = apply(Reference, function, [document, options]),
          actual = apply(MDExPure, function, [document, options]),
          actual != expected,
          do: {function, options, document, actual, expected}

    assert differ == []
  end

  @improper_sourcepos %MDEx.Sourcepos{start: {1, 1}, end: {1, 1}}
  @improper_text %MDEx.Text{literal: "a", sourcepos: @improper_sourcepos}
  @improper_documents [
    %MDExPure.Document{nodes: [@improper_text | :x], sourcepos: @improper_sourcepos},
    %MDExPure.Document{
      nodes: [%MDEx.Paragraph{nodes: [@improper_text | @improper_text], sourcepos: @improper_sourcepos}],
      sourcepos: @improper_sourcepos
    }
  ]

  test "nodes that are an improper list return DecodeError" do
    for document <- @improper_documents, function <- [:to_html, :to_xml, :to_markdown] do
      assert apply(MDExPure, function, [document, []]) == {:error, %MDEx.DecodeError{document: document}}
    end
  end

  test "mdex_native refuses nodes that are an improper list" do
    for document <- @improper_documents, function <- [:to_html, :to_xml, :to_markdown] do
      assert Reference.invalid_documents(function, [[document, []]]) == [true]
    end
  end

  @highlighted_markdown "```elixir\n{:ok, 1}\n```\n\n`x`{:elixir}\n"
  @syntax_highlights [[], [engine: :lumis], %{engine: :lumis}, [formatter: {:html_inline, theme: "github_light"}]]

  for syntax_highlight <- [[engine: :syntect], %{engine: :syntect}], source <- [:markdown, :document] do
    @syntax_highlight syntax_highlight
    @source source

    test "syntax_highlight: #{inspect(syntax_highlight)} is refused by to_html/2 for #{source}" do
      source = if @source == :document, do: MDExPure.parse_document!(@highlighted_markdown), else: @highlighted_markdown
      assert {:error, %MDEx.SyntaxHighlightError{}} = MDExPure.to_html(source, syntax_highlight: @syntax_highlight)
    end
  end

  test "mdex_native returns SyntaxHighlightError for every syntax_highlight: that is refused" do
    for syntax_highlight <- @syntax_highlights do
      options = [syntax_highlight: syntax_highlight]
      assert {:error, %{__struct__: MDExNative.SyntaxHighlightError}} = Reference.to_html(@highlighted_markdown, options)
    end
  end

  test "the functions that write no HTML take syntax_highlight: as mdex_native does" do
    markdown = @highlighted_markdown
    {:ok, document} = MDExPure.parse_document(markdown)

    for syntax_highlight <- @syntax_highlights do
      options = [syntax_highlight: syntax_highlight]
      assert {options, MDExPure.parse_document(markdown, options)} == {options, Reference.parse_document(markdown, options)}

      for function <- [:to_xml] do
        assert {function, options, apply(MDExPure, function, [markdown, options])} == {function, options, apply(Reference, function, [markdown, []])}
      end

      for function <- [:to_xml, :to_markdown] do
        assert {function, options, apply(MDExPure, function, [document, options])} == {function, options, apply(Reference, function, [document, []])}
      end
    end
  end

  test "to_html/2 writes plain code blocks with syntax_highlight: off" do
    {:ok, document} = MDExPure.parse_document(@highlighted_markdown)
    {:ok, plain} = Reference.to_html(@highlighted_markdown, [])

    for syntax_highlight <- [nil, false] do
      assert MDExPure.to_html(@highlighted_markdown, syntax_highlight: syntax_highlight) == {:ok, plain}
      assert MDExPure.to_html(document, syntax_highlight: syntax_highlight) == {:ok, plain}
    end
  end

  test "to_html/2 refuses sanitize: before syntax_highlight:" do
    assert MDExPure.to_html(@highlighted_markdown, sanitize: hd(@rewrite), syntax_highlight: [engine: :syntect]) ==
             {:error, %MDEx.UnsupportedOptionError{option: :sanitize, parser: MDExPure}}
  end

  test "to_html/2 refuses syntax_highlight: before budget:" do
    assert {:error, %MDEx.SyntaxHighlightError{}} =
             MDExPure.to_html(@highlighted_markdown, syntax_highlight: [engine: :syntect], budget: [parse_time: 5])
  end

  test "to_html/2 returns InvalidInputError for Markdown that is not valid UTF-8 before it refuses syntax_highlight:" do
    assert MDExPure.to_html(<<255>>, syntax_highlight: [engine: :syntect]) ==
             {:error, MDEx.InvalidInputError.exception(reason: :invalid_utf8, found: <<255>>)}
  end

  test "budget: with a limit is refused until budgets are ported" do
    refused = {:error, %MDEx.UnsupportedOptionError{option: :budget, parser: MDExPure}}

    for budget <- [[parse_time: 100], [parse_memory: 1], %{parse_time: 5}] do
      assert MDExPure.parse_document("x", budget: budget) == refused
      assert MDExPure.to_html("x", budget: budget) == refused
      assert MDExPure.to_xml("x", budget: budget) == refused
    end
  end

  test "budget: without a limit is accepted" do
    for budget <- [nil, [], [parse_time: 0, parse_memory: nil], %{parse_time: 0}] do
      assert {:ok, _html} = MDExPure.to_html("x", budget: budget)
    end
  end

  test "options left out take comrak's defaults" do
    markdown = "a www.b.c `d`{.e}\n\n1. f\n"

    for options <- [[], %{}, [extension: [], parse: [], render: []], %{extension: %{}, parse: %{}, render: %{}}] do
      assert MDExPure.to_html(markdown, options) == Reference.to_html(markdown, [])
    end
  end

  test "options given as maps take effect, as in mdex_native" do
    markdown = "a www.b.c `d`{.e}\n\n1. f\n"
    options = %{extension: %{table: true, autolink: true}, render: %{sourcepos: true}}

    assert MDExPure.to_html(markdown, options) == Reference.to_html(markdown, options)
  end

  test "to_html/2 writes a Raw node as it is" do
    nodes = fn namespace ->
      raw = &struct!(Module.concat(namespace, Raw), literal: &1)
      text = struct!(Module.concat(namespace, Text), literal: "t")

      [
        raw.("<x y='\"'>&amp;{z}\n"),
        struct!(Module.concat(namespace, Paragraph), nodes: [text, raw.("<b>"), text, raw.(""), raw.("</b>\n")]),
        raw.("no line end"),
        struct!(Module.concat(namespace, List), nodes: [struct!(Module.concat(namespace, ListItem), nodes: [raw.("<i>")])]),
        struct!(Module.concat(namespace, Paragraph), nodes: [text])
      ]
    end

    for options <- [[], [render: [sourcepos: true, escape: true]], [extension: [tagfilter: true, phoenix_heex: true], render: [unsafe: true]]] do
      reference = Reference.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)

      assert {options, MDExPure.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)} == {options, reference}
    end
  end

  test "to_html/2 writes a Callout with any children" do
    nodes = fn namespace ->
      text = &struct!(Module.concat(namespace, Text), literal: &1)
      paragraph = &struct!(Module.concat(namespace, Paragraph), nodes: &1)
      title = &struct!(Module.concat(namespace, CalloutTitle), nodes: &1)
      callout = &struct!(Module.concat(namespace, Callout), callout_type: &1, metadata: &2, fold: &3, nodes: &4)

      [
        callout.("a\"<&>-b-", "m\"<&>", :expanded, []),
        callout.("", nil, :collapsed, [paragraph.([text.("body")])]),
        callout.("ß-x", "", :none, [title.([paragraph.([text.("t")]), paragraph.([text.("u")])]), paragraph.([text.("body")])]),
        callout.("NOTE Type", nil, :none, [paragraph.([text.("body")]), title.([paragraph.([text.("late")])])]),
        callout.("𝒜b", nil, :none, [title.([])]),
        callout.("x", nil, :none, [title.([callout.("y", nil, :none, [title.([paragraph.([text.("inner")])])])])]),
        struct!(Module.concat(namespace, BlockQuote),
          nodes: [callout.("q", nil, :none, [title.([struct!(Module.concat(namespace, Heading), level: 2, nodes: [text.("h")])])])]
        ),
        callout.("inline", nil, :none, [text.("before"), title.([text.("t")]), text.("after")])
      ]
    end

    for options <- [[], [render: [sourcepos: true]], [render: [compact_html: true, escape: true]]] do
      reference = Reference.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)

      assert {options, MDExPure.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)} == {options, reference}
    end
  end

  test "to_html/2 writes a tree with comments as if the comments were not there" do
    nodes = fn namespace ->
      text = &struct!(Module.concat(namespace, Text), literal: &1)
      paragraph = &struct!(Module.concat(namespace, Paragraph), nodes: [text.(&1)])
      html = &struct!(Module.concat(namespace, HtmlBlock), block_type: 6, literal: &1)
      heex = &struct!(Module.concat(namespace, HeexBlock), node: "tag", literal: &1)
      comment = &struct!(Module.concat(namespace, MultilineComment), literal: &1, closed: true)
      inline_comment = &struct!(Module.concat(namespace, CommentInline), literal: &1)
      item = &struct!(Module.concat(namespace, ListItem), nodes: &1)
      list = &struct!(Module.concat(namespace, List), tight: &1, nodes: &2)

      [
        struct!(Module.concat(namespace, Heading), level: 1, nodes: [text.("a"), inline_comment.("<b>"), text.("c")]),
        struct!(Module.concat(namespace, Paragraph),
          nodes: [
            inline_comment.("x"),
            struct!(Module.concat(namespace, Image), url: "/s", title: "", nodes: [text.("d"), inline_comment.("e"), text.("f")]),
            struct!(Module.concat(namespace, Emph), nodes: [inline_comment.("g")])
          ]
        ),
        comment.("<i>"),
        list.(true, [
          item.([paragraph.("a"), comment.("x"), paragraph.("b")]),
          item.([paragraph.("a"), comment.("x"), comment.("y"), paragraph.("b"), comment.("z")]),
          item.([comment.("x"), paragraph.("b")]),
          item.([html.("<div>"), comment.("x"), paragraph.("b"), comment.("y"), comment.("z"), html.("<p>"), comment.("w")]),
          item.([html.("<div>"), comment.("x")]),
          item.([comment.("x"), html.("<div>"), comment.("y"), html.("<p>")]),
          item.([heex.("<.a />"), comment.("x"), comment.("y"), paragraph.("b"), comment.("z"), heex.("<.b />"), comment.("w")]),
          item.([comment.("x")])
        ]),
        list.(false, [item.([paragraph.("a"), comment.("x"), paragraph.("b")]), item.([html.("<div>"), comment.("x"), paragraph.("b")])]),
        struct!(Module.concat(namespace, FootnoteDefinition), name: "f", total_references: 1, nodes: [paragraph.("n"), comment.("x")]),
        struct!(Module.concat(namespace, FootnoteDefinition), name: "g", total_references: 1, nodes: [comment.("x"), paragraph.("n")])
      ]
    end

    for options <- [[], [render: [sourcepos: true, unsafe: true]], [extension: [header_id_prefix: "h-"], render: [compact_html: true, unsafe: true]]] do
      reference = Reference.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)

      assert {options, MDExPure.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)} == {options, reference}
    end
  end

  test "to_html/2 writes the reference and the definition of an inline footnote" do
    nodes = fn namespace ->
      text = &struct!(Module.concat(namespace, Text), literal: &1)
      reference = &struct!(Module.concat(namespace, FootnoteReference), name: &1, ref_num: &2, ix: &3)
      paragraph = &struct!(Module.concat(namespace, Paragraph), nodes: &1)
      definition = &struct!(Module.concat(namespace, FootnoteDefinition), name: &1, total_references: &2, nodes: &3)

      [
        paragraph.([text.("a"), reference.("__inline_1", 1, 1), reference.("__inline_2", 1, 2), text.("b")]),
        struct!(Module.concat(namespace, Heading), level: 2, nodes: [text.("h"), reference.("__inline_3", 1, 3)]),
        definition.("__inline_1", 1, [paragraph.([text.("outer "), reference.("__inline_2", 2, 2), text.(" <tail>")])]),
        definition.("__inline_2", 2, [paragraph.([struct!(Module.concat(namespace, Emph), nodes: [text.("inner")])])]),
        definition.("__inline_3", 1, [paragraph.([text.("x")]), paragraph.([text.("y")])]),
        definition.("__inline_4", 0, [paragraph.([text.("never referenced")])])
      ]
    end

    for options <- [[], [render: [sourcepos: true, unsafe: true]], [extension: [header_id_prefix: "h-"], render: [compact_html: true]]] do
      reference = Reference.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)

      assert {options, MDExPure.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)} == {options, reference}
    end
  end

  test "to_html/2 labels a block by the BlockId that ends it, wherever the node is" do
    nodes = fn namespace ->
      node = fn name, fields -> struct!(Module.concat(namespace, name), fields) end
      text = &node.(:Text, literal: &1)
      id = &node.(:BlockId, name: &1)
      paragraph = &node.(:Paragraph, nodes: &1)
      quote_of = &node.(:BlockQuote, nodes: &1)
      item = &node.(:ListItem, nodes: &1)
      cell = &node.(:TableCell, nodes: &1)
      grid_cell = &node.(:GridTableCell, nodes: &1)

      [
        paragraph.([text.("a"), node.(:Emph, nodes: [text.("b"), id.("in-emph")])]),
        paragraph.([text.("a"), id.("first"), text.("b")]),
        paragraph.([text.("a"), id.("a<&\"b")]),
        node.(:Heading, level: 2, nodes: [text.("h"), id.("h")], attrs: node.(:Attributes, id: "own", classes: ["c"])),
        quote_of.([paragraph.([text.("a"), id.("q")]), quote_of.([paragraph.([text.("b"), id.("q")])]), paragraph.([text.("c"), id.("q")])]),
        quote_of.([paragraph.([text.("a"), id.("r")]), id.("s")]),
        node.(:List, tight: true, nodes: [item.([paragraph.([text.("a"), id.("i")]), paragraph.([text.("b"), id.("j")])]), item.([id.("k")])]),
        node.(:List, tight: false, nodes: [node.(:TaskItem, checked: true, marker: "x", nodes: [paragraph.([text.("a"), id.("t")])])]),
        node.(:Table,
          alignments: [:none, :left],
          num_columns: 2,
          nodes: [
            node.(:TableRow, header: true, nodes: [cell.([text.("a"), id.("c1")]), cell.([paragraph.([text.("b"), id.("c2")])])]),
            node.(:TableRow, nodes: [cell.([paragraph.([text.("c"), id.("c3")])]), cell.([paragraph.([text.("d"), id.("c1")])])])
          ]
        ),
        node.(:GridTable,
          columns: [node.(:GridTableColumn, width: 3), node.(:GridTableColumn, width: 3)],
          nodes: [
            node.(:GridTableRow,
              nodes: [
                grid_cell.([paragraph.([text.("a")]), paragraph.([text.("a"), id.("g1")])]),
                grid_cell.([paragraph.([text.("b")]), paragraph.([text.("c"), id.("g2")])])
              ]
            )
          ]
        ),
        node.(:DescriptionList,
          nodes: [
            node.(:DescriptionItem,
              tight: false,
              nodes: [
                node.(:DescriptionTerm, nodes: [quote_of.([paragraph.([text.("t"), id.("d")])])]),
                node.(:DescriptionDetails, nodes: [paragraph.([text.("x"), id.("d")])])
              ]
            ),
            id.("dl")
          ]
        ),
        node.(:Alert, alert_type: :tip, nodes: [paragraph.([text.("a"), id.("al")])]),
        node.(:Callout,
          callout_type: "note",
          nodes: [node.(:CalloutTitle, nodes: [paragraph.([text.("t"), id.("ct")])]), paragraph.([text.("b"), id.("cb")])]
        ),
        node.(:MultilineBlockQuote, nodes: [node.(:Subtext, nodes: [paragraph.([text.("s"), id.("sub")])])]),
        node.(:FootnoteDefinition, name: "f", total_references: 1, nodes: [paragraph.([text.("n"), id.("fn")])]),
        node.(:Heading, level: 1, nodes: [text.("h")]),
        id.("top"),
        paragraph.([text.("last"), id.("h")]),
        quote_of.([node.(:List, tight: true, nodes: [item.([paragraph.([text.("t"), id.("x")])]), id.("a")])]),
        quote_of.([item.([paragraph.([text.("t"), id.("a")])])]),
        quote_of.([node.(:TaskItem, checked: false, marker: " ", nodes: [paragraph.([text.("t"), id.("a")])])]),
        quote_of.([node.(:DescriptionList, nodes: [id.("a")])]),
        quote_of.([node.(:DescriptionItem, nodes: [paragraph.([text.("t"), id.("a")])])])
      ]
    end

    option_sets = [
      [extension: [ofm_block_ids: true]],
      [extension: [ofm_block_ids: true], render: [sourcepos: true, compact_html: true, unsafe: true, attributes: true]],
      [
        extension: [ofm_block_ids: true, header_id_prefix: "^"],
        render: [tasklist_classes: true, alert_style: :semantic, unsafe: true, attributes: true]
      ],
      [extension: [header_id_prefix: "^"]],
      []
    ]

    for options <- option_sets do
      reference = Reference.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)

      assert {options, MDExPure.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)} == {options, reference}
    end
  end

  test "to_xml/2 writes every node, also in trees the parser does not build" do
    for options <- [[], [render: [sourcepos: true, escaped_char_spans: true]], [extension: [math_code: true]]] do
      reference = Reference.to_xml(%MDExPure.Document{nodes: every_node(MDEx)}, options)

      assert {options, MDExPure.to_xml(%MDExPure.Document{nodes: every_node(MDEx)}, options)} == {options, reference}
    end
  end

  test "to_markdown/2 writes every node that can stand alone as a document of its own" do
    extension = [math_code: true, ofm_callouts: true, block_directive: true, footnotes: true, alerts: true, ofm_block_ids: true]

    for options <- [[], [extension: extension]],
        %module{} = node <- every_node(MDEx),
        module not in [MDEx.TableRow, MDEx.GridTable] do
      reference = Reference.to_markdown(%MDExPure.Document{nodes: [node]}, options)

      assert {options, node, MDExPure.to_markdown(%MDExPure.Document{nodes: [node]}, options)} == {options, node, reference}
    end
  end

  test "to_markdown/2 writes trees the parser does not build" do
    nodes = fn namespace ->
      node = fn name, fields -> struct!(Module.concat(namespace, name), fields) end
      text = &node.(:Text, literal: &1)
      paragraph = &node.(:Paragraph, nodes: &1)
      attrs = struct!(Module.concat(namespace, Attributes), id: "i d", classes: ["", "c"], pairs: [{"1x", "v"}, {"k", "a&\"b"}, {"ID", "z"}])

      [
        paragraph.([
          node.(:Emph, nodes: [text.(" a "), node.(:Strong, nodes: [text.("b")])]),
          node.(:Strong, nodes: [node.(:Strong, nodes: [text.("q")])]),
          node.(:Link, url: "u v", title: "", nodes: [text.("l")]),
          node.(:Link, url: "http://a.b", title: "", nodes: [text.("http://a.b")]),
          node.(:Link, url: "x", title: "t\\", attrs: attrs, nodes: [node.(:Link, url: "y", title: "", nodes: [text.("in")])]),
          node.(:Image, url: "", title: "t\"", nodes: [text.("^i")]),
          node.(:EscapedTag, literal: "@@", nodes: [text.("e")]),
          node.(:Code, literal: "a``b`", attrs: attrs, num_backticks: 1),
          node.(:SoftBreak, []),
          node.(:Strikethrough, nodes: [node.(:Strikethrough, nodes: [text.("s")])]),
          node.(:LineBreak, [])
        ]),
        node.(:Heading, level: 2, attrs: attrs, nodes: [text.("h"), node.(:SoftBreak, []), node.(:HtmlInline, literal: "<b>}")]),
        node.(:List,
          list_type: :bullet,
          tight: false,
          nodes: [
            node.(:ListItem, nodes: [node.(:CodeBlock, fenced: false, info: "", literal: "- - -\n")]),
            node.(:ListItem, nodes: [])
          ]
        ),
        node.(:List, list_type: :ordered, start: 0, nodes: [node.(:TaskItem, marker: "`", nodes: [paragraph.([node.(:Code, literal: "c")])])]),
        node.(:CodeBlock, fenced: true, info: "```", literal: "```\n~~~~\n", attrs: attrs),
        node.(:HtmlBlock, block_type: 1, literal: "  <pre>\nx\n"),
        node.(:HtmlBlock, block_type: 2, literal: "<!--\n"),
        node.(:BlockDirective, info: ":a", nodes: [node.(:BlockDirective, info: "b:c", nodes: [node.(:MathBlock, literal: "::::\n")])]),
        node.(:Callout, callout_type: "", metadata: nil, fold: :expanded, nodes: [paragraph.([text.("c")])]),
        node.(:Callout, callout_type: "a]", nodes: [node.(:CalloutTitle, nodes: [paragraph.([text.("t")])])]),
        node.(:Alert, alert_type: :tip, title: " +t\n", nodes: []),
        node.(:Alert, alert_type: :note, title: "-x", nodes: []),
        paragraph.([node.(:HtmlInline, literal: "<b>"), node.(:Emph, nodes: [node.(:SoftBreak, [])])]),
        paragraph.([node.(:HtmlInline, literal: "</b>"), node.(:Strong, nodes: [node.(:LineBreak, [])]), text.("t")]),
        paragraph.([node.(:HtmlInline, literal: "<a href=\"x\">"), node.(:Strikethrough, nodes: [text.(""), node.(:SoftBreak, [])])])
      ]
    end

    all = [
      extension:
        [strikethrough: true, table: true, autolink: true, tasklist: true, footnotes: true, alerts: true, ofm_callouts: true] ++
          [math_dollars: true, math_dollars_block: true, block_directive: true, header_attributes: true, link_attributes: true] ++
          [inline_code_attributes: true, fenced_code_attributes: true, underline: true, grid_table: true]
    ]

    for options <- [[], all, Keyword.put(all, :render, width: 8, list_style: :plus, gfm_quirks: true)] do
      reference = Reference.to_markdown(%MDExPure.Document{nodes: nodes.(MDEx)}, options)

      assert {options, MDExPure.to_markdown(%MDExPure.Document{nodes: nodes.(MDEx)}, options)} == {options, reference}
    end
  end

  test "to_html/2 writes a BlockDirective as a div of its info" do
    nodes = fn namespace ->
      node = fn name, fields -> struct!(Module.concat(namespace, name), fields) end
      paragraph = &node.(:Paragraph, nodes: [node.(:Text, literal: &1)])

      [
        node.(:BlockDirective, info: "a<\"&b", nodes: [paragraph.("x"), node.(:BlockDirective, info: "", nodes: [])]),
        node.(:BlockDirective,
          info: "c",
          fence_length: 4,
          nodes: [node.(:Paragraph, nodes: [node.(:Text, literal: "y"), node.(:BlockId, name: "d")]), node.(:BlockId, name: "d")]
        )
      ]
    end

    for options <- [[], [render: [sourcepos: true, compact_html: true]], [extension: [ofm_block_ids: true]]] do
      reference = Reference.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)

      assert {options, MDExPure.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)} == {options, reference}
    end
  end

  test "to_html/2 writes a WikiLink around and inside any inline" do
    nodes = fn namespace ->
      text = &struct!(Module.concat(namespace, Text), literal: &1)
      link = &struct!(Module.concat(namespace, Link), url: "/l", title: "", nodes: &1)
      wikilink = &struct!(Module.concat(namespace, WikiLink), url: &1, embed: &2, nodes: &3)

      [
        struct!(Module.concat(namespace, Paragraph),
          nodes: [
            wikilink.("a b\"<&>'", false, [text.("t"), link.([text.("in a link")]), struct!(Module.concat(namespace, Emph), nodes: [text.("e")])]),
            link.([wikilink.("javascript:x", true, [link.([text.("link in a wikilink in a link")])])]),
            wikilink.("", false, []),
            wikilink.("w", true, [wikilink.("x", false, [text.("nested")])])
          ]
        )
      ]
    end

    relaxed = [relaxed_autolinks: true]

    for options <- [[], [parse: relaxed], [parse: relaxed, render: [sourcepos: true, ignore_empty_links: true]]] do
      reference = Reference.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)

      assert {options, MDExPure.to_html(%MDExPure.Document{nodes: nodes.(MDEx)}, options)} == {options, reference}
    end
  end

  test "anchorize/1 returns the first id comrak gives a heading" do
    for text <- ["Hello World", "", " ", "Ticks aren't in", "ΟΔΥΣΣΕΎΣ ΑΣ. Σ", "a-b_c 1²½ é́ 好", "İstanbul ǅ ẞ", "<b> &amp; \t\n"] do
      assert {text, MDExPure.anchorize(text)} == {text, Reference.anchorize(text)}
    end
  end

  for file <- Fixtures.files() do
    @fixture file
    test "documents of #{file}" do
      Fixtures.check(@fixture, :ast, @known_failures, &Fixtures.ast_result/2)
    end
  end

  @spec shortcodes() :: [String.t()]
  defp shortcodes, do: for(line <- File.stream!(Path.expand("../priv/emoji_shortcodes.tsv", __DIR__)), do: line |> String.split("\t") |> hd())

  @spec shortcode_markdown() :: String.t()
  defp shortcode_markdown, do: Enum.map_join(shortcodes(), &"a :#{&1}: ![:#{&1}:](/u) :#{&1}x: :#{String.upcase(&1)}:\n\n")

  @spec every_node(module()) :: [struct()]
  defp every_node(namespace) do
    node = fn name, fields -> struct!(Module.concat(namespace, name), fields) end
    text = &node.(:Text, literal: &1)
    paragraph = &node.(:Paragraph, nodes: &1)
    deep = Enum.reduce(1..25, paragraph.([text.("deep")]), fn _, inner -> node.(:BlockQuote, nodes: [inner]) end)

    [
      paragraph.([
        node.(:Link, url: "u<&\"", title: "t\tq", nodes: [text.("a")]),
        node.(:Image, url: "i", title: "", nodes: [text.("b")]),
        node.(:Escaped, nodes: [text.("*")]),
        node.(:Math, display_math: true, dollar_math: true, literal: "x<y"),
        node.(:ShortCode, code: "smile", emoji: "x"),
        node.(:WikiLink, url: "w", embed: true, nodes: [text.("w")]),
        node.(:EscapedTag, literal: "|", nodes: [text.("e")]),
        node.(:FootnoteReference, name: "f<", ref_num: 1, ix: 1),
        node.(:BlockId, name: "id"),
        node.(:CommentInline, literal: "c"),
        node.(:HeexInline, literal: "{@x}"),
        node.(:Raw, literal: "<b>"),
        node.(:Code, literal: "c\td", num_backticks: 1)
      ]),
      node.(:CodeBlock, info: "math\tx <", literal: "m", nodes: [paragraph.([text.("inside")])]),
      node.(:CodeBlock, info: "", literal: "plain"),
      node.(:Alert, alert_type: :caution, title: "T&", multiline: true, nodes: [paragraph.([text.("a")])]),
      node.(:Callout, callout_type: "my\ttype", metadata: "m\t<", fold: :collapsed, nodes: [node.(:CalloutTitle, nodes: [text.("t")])]),
      node.(:Table,
        alignments: [:left, :none, :right],
        num_columns: 3,
        nodes: [
          node.(:TableRow,
            header: true,
            nodes: [node.(:TableCell, nodes: []), node.(:TableCell, nodes: []), node.(:TableCell, nodes: [text.("r")])]
          ),
          node.(:TableRow, header: false, nodes: [node.(:TableCell, nodes: [text.("x")])])
        ]
      ),
      node.(:TableRow, header: true, nodes: [node.(:TableCell, nodes: [text.("loose")])]),
      node.(:GridTable,
        columns: [node.(:GridTableColumn, alignment: :center, width: 4), node.(:GridTableColumn, width: 2)],
        nodes: [node.(:GridTableRow, section: :foot, nodes: [node.(:GridTableCell, column: 1, colspan: 2, rowspan: 3, nodes: [])])]
      ),
      node.(:List,
        list_type: :ordered,
        start: 7,
        delimiter: :paren,
        tight: false,
        is_task_list: true,
        nodes: [node.(:TaskItem, checked: true, marker: "x", nodes: [])]
      ),
      node.(:TaskItem, checked: true, marker: "", nodes: []),
      node.(:TaskItem, checked: false, marker: "x", nodes: []),
      node.(:TaskItem, checked: false, marker: " ", nodes: []),
      node.(:DescriptionList,
        nodes: [node.(:DescriptionItem, tight: true, nodes: [node.(:DescriptionTerm, nodes: []), node.(:DescriptionDetails, nodes: [])])]
      ),
      node.(:FootnoteDefinition, name: "f<", nodes: [paragraph.([text.("n")])]),
      node.(:LinkReferenceDefinition, label: "l", url: "u", title: "t"),
      node.(:MathBlock, literal: "m"),
      node.(:MultilineComment, literal: "c", closed: true),
      node.(:BlockDirective, info: "a\"b", nodes: [node.(:Subtext, nodes: [text.("s")])]),
      node.(:HeexBlock, literal: "<.a />", node: "a"),
      node.(:FrontMatter, literal: "---\n---"),
      node.(:ThematicBreak, []),
      deep
    ]
  end
end
