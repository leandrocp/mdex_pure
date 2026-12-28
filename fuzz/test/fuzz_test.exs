defmodule MDExPure.FuzzTest do
  use ExUnit.Case, async: true
  use ExFuzz

  alias MDExPure.Test.{Fixtures, Reference, SanitizerCases}

  @parse_flags [:smart, :escaped_char_spans, :ignore_setext, :leave_link_reference_definitions, :sourcepos_chars, :relaxed_autolinks] ++
                 [:relaxed_tasklist_matching, :tasklist_in_table, :leave_footnote_definitions, :ignore_empty_links]
  @render_flags [:unsafe, :escape, :hardbreaks, :sourcepos, :github_pre_lang, :full_info_string, :gfm_quirks, :compact_html, :escaped_char_spans] ++
                  [:ignore_empty_links, :figure_with_caption, :tasklist_classes, :attributes, :grid_table_widths]
  @extensions [:strikethrough, :table, :autolink, :tasklist, :tagfilter, :footnotes, :header_id_prefix_in_href, :alerts, :shortcodes] ++
                [:header_attributes, :fenced_code_attributes, :inline_code_attributes, :link_attributes, :phoenix_heex] ++
                [:subscript, :superscript, :highlight, :insert, :spoiler, :underline, :cjk_friendly_emphasis, :greentext, :subtext] ++
                [:multiline_block_quotes, :description_lists, :math_dollars, :math_dollars_block, :math_latex, :math_code, :grid_table] ++
                [
                  :math_latex_block,
                  :wikilinks_title_after_pipe,
                  :wikilinks_title_before_pipe,
                  :wikilinks_ignore_embeds,
                  :ofm_callouts,
                  :ofm_comments,
                  :inline_footnotes,
                  :ofm_block_ids,
                  :block_directive
                ]

  @none List.duplicate(false, length(@parse_flags ++ @render_flags ++ @extensions))
  @all List.duplicate(true, length(@parse_flags ++ @render_flags ++ @extensions))
  @embeds List.replace_at(@all, length(@parse_flags ++ @render_flags) + Enum.find_index(@extensions, &(&1 == :wikilinks_ignore_embeds)), false)

  @tag timeout: 2_000
  fuzz "mdex_pure matches mdex_native",
       markdown <- string(),
       flags <- fixed_list(for _ <- @parse_flags ++ @render_flags ++ @extensions, do: boolean()),
       default_info_string <- member_of([nil, "rs", " x y "]),
       front_matter_delimiter <- member_of([nil, "---"]),
       header_id_prefix <- member_of([nil, "", "fn-"]),
       url_rewriter <- member_of([nil, "https://r.example/?u={@url}&v={@url}"]),
       seeds: [
         {"[a](u \"t\") ![b](<i j>) <http://x.y> www.z.w [[w]] [c](javascript:x)\n\n[r]: /r%20é\n\n[r] ![r]\n", @all, nil, nil, nil,
          "https://r.example/?u={@url}&v={@url}"},
         {"::::a &amp; \\*\n> :::b ^c\n> x ^c\n> :::\n- :::\n  y\n\n  - z\n:::\n   :::  \t\n::::\n\n:::\n| d |\n|-|\n", @all, nil, nil, nil, nil},
         {"# h ^a\n\n> x ^b\n>\n> - y ^b\n\n| c | d ^e |\n|-|-|\n| f\\|g ^e |\n\nt ^a\n: u ^v \n\n- [x] ^w\n\nlast\n\u00a0^z-1\n", @all, nil, nil,
          nil, nil},
         {"a^[b *c* ^[d\ne] f] g ^[] ^[ ] ^[h\\]i] [^[j]](u)\n\n| ^[k\\|l] |\n|-|\n\n> m ^[n\n> o] p[^q]\n\n[^q]: r ^[s]\n", @all, nil, nil, nil,
          nil},
         {"a %%b%% c %%d\ne%% f % %%%\n\n- g\n  %%\n  h\n\n  i%%> j\n  %%\n  k%%\n  l\n\n%%\nm\n", @all, nil, nil, nil, nil},
         {"> [!My Type|m]- *T* [^a]: b\nlazy\n\n> [!tip] > [!ß]+ - [x] c\n> > d\n\n> [!note]\ne[^a]\n", @all, nil, nil, nil, nil},
         {"+-----+-----+\n| a\\  | - b |\n| c   | - d |\n+:===:+=====+\n| +-+ | e   |\n| |f| +-----+\n| +-+ | g   |\n+-----+-----+\n\n> +---+\n> | h\ni\n",
          @all, nil, nil, nil, nil},
         {"$a$ $$b\nc$$ \\(d\\) \\[e\\] $`f`$ $1 $ g$2\n\n$$\nh\n\n i\n$$\n\n```math\nj\n```\n> $$\nk\n", @all, nil, nil, nil, nil},
         {"T\n: a\n: b\n\n  c\n\nU\n\n~ d\n\n[r]: /u\n\nV\n: [r]\n- W\n  :\te\n", @all, nil, nil, nil, nil},
         {"# h\n\n> - a *b* [l](/u 't')\n", @none, nil, nil, nil, nil},
         {"[foo]: /url 'title'\n\n[foo] ![i](s) <http://x.y>\n", @none, nil, nil, nil, nil},
         {"```rs\ncode\n```\n\n    indented\n", @all, "rs", nil, nil, nil},
         {"~~s~~ **x** `c` \"q\" -- ...\n- a\n\n  b\n", @all, nil, nil, nil, nil},
         {"<div>\nx\n</div>\n&amp; a  \nb\\\nc\n", @all, nil, nil, nil, nil},
         {"a\n===\n1. x\n2) y\n***\n", @none, " x y ", nil, nil, nil},
         {"p\\|q\n| a | b |\n|:-|-:|\n| c\\|d | `e\\|f` | g |\n| h\n\n> x\n", @all, nil, nil, nil, nil},
         {"www.a.b/c_(d). http://x.y&amp; mailto:a@b.cc \\.x@y.zz ''q&#64;r.ss\n| a\\|b@c.dd |\n|-|\n", @all, nil, nil, nil, nil},
         {"- [x] a\n- [ ] b@c.dd\n- [~]\n  d\n1. [X]\n\n| [x] | [ ] |\n|-|-|\n| [é] | [x] e |\n", @all, nil, nil, nil, nil},
         {"<title>a</title> <b> <script/> <xmp >\n\n<div>\n<style>x</style><iframe src='y'>\n</div>\n- <textarea>\n", @all, nil, nil, nil, nil},
         {"a[^1] b[^x] c[^1] ![^1]\n\n[^x]: X[^1]\n    [^n]: nested[^x]\n\n[^1]: one\n\n    two\n[^1]: dup\n> [^q]: q\n", @all, nil, nil, nil, nil},
         {"a[^1] b[^x] c[^1]\n\n[^x]: X[^1]\n\n[^1]: one\n\n    two\n[^unused]: u\n", @none, nil, nil, nil, nil},
         {"---\na: b\n[r]: /u\n---\n\n# h [r]\n\n---\n", @none, nil, "---", nil, nil},
         {"# A b\n\n## a-b\n\na b\n===\n\n# ΑΣ [^a] `c`\n\n# fn-a\n\n#\n\n[^a]: n\n", @all, nil, nil, "fn-", nil},
         {"> [!NOTE]\n> a\n\n>> [!tip] T &amp; \\*\n>> b\nlazy\n\n>\t[!Warning]\n- > [!caution]\n\n>>> [!important]\n", @all, nil, nil, nil, nil},
         {"# :tada: a :+1::-1: ![:rocket:](/u) *:x:* :smile:http://a.b:100: :nope: ::\n\n| :e-mail: |\n|-|\n| www.a.b:t-rex: |\n", @all, nil, nil, "",
          nil},
         {"# h {#a .b k=v}\n\n`c`{#i\n.j} [l](/u){target=_blank title=x}{.z} ![i](/s 't'){k=\"q \\\" r\" e=&amp;}\n\n```rs {#f lang=q}\nx\n```\n\n## a {k={ x\n",
          @all, nil, nil, "", nil},
         {"<.a b={c} d=\"e\">\n\n*x* {@y} <%= z %> `{c}` <code>{d}</code>\n\n</.a>\n\n<%!-- m\n\n--%>\n\n{a\n\nb}\n\n<% if q do\n    r %>\n", @all,
          nil, nil, nil, nil},
         {"H~2~O x^2^ ==m== ++i++ ||s|| __u__ ~~d~~ |e| ^^f^^ ~~~g~~~ 好**「x」**好\n\n| a |\n|-|\n| ||b|c|| '|d |\n", @all, nil, nil, nil, nil},
         {">a\n>> b\n> c\nlazy\n>\n\n-# s *e* #\n-#\n- -# t\n  -#\tu\nx\n-# v\n", @all, nil, nil, nil, nil},
         {">>>>\na\n>>>\n- b\n>>>\nc\n>>>>\n\n>>> [!NOTE] T\nd\n\n> e\n>>>\n   >>>\nf\n", @all, nil, nil, nil, nil},
         {"[[a]] ![[b|c\nd]] [[e\\|f|g\\*&amp;]] [x [[h]] y](/u) [[i]\n\n| [[j\\|k]] |\n|-|\n| ![[l]] [[ |\n", @all, nil, nil, nil, nil},
         {"![[a]] ![[b|c\nd]] ![[e\\|f|g]] [x ![[h]] y](/u) ![[i]\n", @embeds, nil, nil, nil, nil},
         {"[a\u0085]: /u\n[\u00a0b]: /v\n[c\u2000d]: /w\n", @all, nil, nil, nil, nil}
       ] do
    {parse, rest} = Enum.split(flags, length(@parse_flags))
    {render, extension} = Enum.split(rest, length(@render_flags))

    options = [
      extension:
        [front_matter_delimiter: front_matter_delimiter, header_id_prefix: header_id_prefix] ++
          [image_url_rewriter: url_rewriter, link_url_rewriter: url_rewriter] ++ Enum.zip(@extensions, extension),
      parse: [default_info_string: default_info_string] ++ Enum.zip(@parse_flags, parse),
      render: Enum.zip(@render_flags, render)
    ]

    {:ok, reference_html} = MDExNative.Comrak.markdown_to_html(markdown, options)
    {:ok, reference_document} = MDExNative.Comrak.parse_document(markdown, options)
    {:ok, reference_xml} = MDExNative.Comrak.markdown_to_xml(markdown, options)
    {:ok, reference_document_xml} = MDExNative.Comrak.document_to_xml(reference_document, options)
    {:ok, reference_markdown} = MDExNative.Comrak.document_to_commonmark(reference_document, options)

    assert MDExPure.to_html(markdown, options) == {:ok, Reference.trim_line_ending(reference_html)}
    assert MDExPure.to_xml(markdown, options) == {:ok, Reference.trim_line_ending(reference_xml)}
    assert {:ok, document} = MDExPure.parse_document(markdown, options)
    assert document == reference_document |> Fixtures.to_pure() |> MDExPure.Document.to_root()
    assert MDExPure.to_html(document, options) == {:ok, Reference.trim_line_ending(reference_html)}
    assert MDExPure.to_xml(document, options) == {:ok, Reference.trim_line_ending(reference_document_xml)}
    assert MDExPure.to_markdown(document, options) == {:ok, Reference.trim_line_ending(reference_markdown)}
  end

  @url_attributes %{"a" => ["href"], "img" => ["src"], "blockquote" => ["cite"], "del" => ["cite"], "ins" => ["cite"], "q" => ["cite"]}
  @html5ever_trees ~r/isindex|search|<\?|<(math|svg)\b.*(mi|mo|mn|ms|mtext|annotation-xml|foreignobject|desc|title)/is
  @formatting_start_tag ~r/<(a|b|big|code|em|font|i|nobr|s|small|strike|strong|tt|u)[\s\/>]/i
  @sanitize_sets [
    SanitizerCases.clean(rm_tag_attributes: @url_attributes),
    SanitizerCases.clean(
      rm_tag_attributes: @url_attributes,
      add_tags: ~w(section form input select option tfoot font nobr),
      add_generic_attributes: ~w(id),
      id_prefix: "u-"
    ),
    SanitizerCases.clean(
      rm_tag_attributes: @url_attributes,
      add_tags: ~w(svg math g path mi mtext),
      allowed_classes: %{"p" => ["a", "b"], "span" => ["x"]},
      generic_attribute_prefixes: ["data-"],
      set_tag_attribute_values: %{"a" => %{"target" => "_blank"}}
    ),
    [rm_tag_attributes: @url_attributes, strip_comments: false]
  ]

  @tag timeout: 5_000
  fuzz "safe_html/2 sanitizes as ammonia",
       html <- string(),
       sanitize <- member_of(@sanitize_sets),
       seeds: [
         {~s|<p onclick="x()" title="t">Hi <script>alert(1)</script><a href="javascript:x">there</a></p>|, Enum.at(@sanitize_sets, 0)},
         {~s|<table><tr><td>a<th>b</table><ul><li>c<li>d</ul><b><i>e</b>f</i><!-- g -->|, Enum.at(@sanitize_sets, 0)},
         {~s|<form><select><option id=a>x<selectedcontent></select><input id="b" value=1><font size=2><nobr>y<nobr>z|, Enum.at(@sanitize_sets, 1)},
         {~s|<svg><g class="a"><path d="M0"/></g><p class="a x">t</svg><span class="x y" data-k="v">u</span><math><mi>v</mi><b>w|,
          Enum.at(@sanitize_sets, 2)},
         {~s|<p class=" b  c\ta ">x</p><a name=n target=_top>y</a><img srcset="a 2x, b 100w" alt="&amp;&lt;">|, Enum.at(@sanitize_sets, 2)},
         {~s|<div class="a" style="color: red; position: fixed"><pre lang="x"><code class="language-x">{y}</code></pre><!-- z --></div>|,
          Enum.at(@sanitize_sets, 3)}
       ] do
    if String.valid?(html) and not Regex.match?(@html5ever_trees, html) and length(Regex.scan(@formatting_start_tag, html)) <= 12 do
      native = [sanitize: Reference.native_sanitize(sanitize), escape_content: false, escape_curly_braces_in_code: false]

      try do
        MDExNative.Ammonia.safe_html(html, native)
      rescue
        ErlangError -> :ammonia_panicked
      else
        cleaned -> assert SanitizerCases.sanitize(html, sanitize) == cleaned
      end
    end
  end

  @style_sanitize SanitizerCases.clean(add_generic_attributes: ["style"], filter_style_properties: ~w(foo color --x), url_schemes: [])

  @tag timeout: 5_000
  fuzz "filter_style_properties: filters as ammonia",
       style <- string(),
       seeds: [
         ~s|foo: no-repeat center/80% url("../img/image.png"); color: #fff|,
         ~s|@media screen { color: red }; color: rgb(1, 2 , 3) calc(1px + (2 * 3em)) !important|,
         ~s|foo: 10.5px -0 +.5e-2 33.3333333% 1e39 12345678901234567890 1e-x; --x: \\31 23 'a\\\nb' "c\\22 d"|,
         ~s|foo: image-set(url(x) 1x, url( 'y' ) 2x) [a] {b}; color{;color:maroon}; color: é /* c */ green|
       ] do
    if String.valid?(style) do
      html = ~s|<p style="#{style |> String.replace("&", "&amp;") |> String.replace("\"", "&quot;")}">x</p>|
      native = [sanitize: Reference.native_sanitize(@style_sanitize), escape_content: false, escape_curly_braces_in_code: false]

      try do
        MDExNative.Ammonia.safe_html(html, native)
      rescue
        ErlangError -> :ammonia_panicked
      else
        cleaned -> assert SanitizerCases.sanitize(html, @style_sanitize) == cleaned
      end
    end
  end
end
