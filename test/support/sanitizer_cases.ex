defmodule MDExPure.Test.SanitizerCases do
  @moduledoc """
  The HTML and the options the sanitizer tests clean with `MDExPure.safe_html/2` and with ammonia.

  `inputs/0` holds the 186 HTML strings of the tests in `src/lib.rs` of ammonia 4.2.6, each with the name of its test.
  `option_sets/0` holds the `sanitize:` values every one of them is cleaned with, and `option_cases/0` one HTML string,
  its options and ammonia's result for each sanitize option the sets do not cover.

  `clean/1` merges options over ammonia's own allowlists with no `rel` added to links, which is what a keyword list
  means to ammonia's builder. In `MDEx.Options`, a keyword list is merged over `MDEx.Options.default_sanitize_options/0`.
  """

  @extra_tags ~w(html head body title script style svg math iframe noscript textarea xmp plaintext noembed noframes
    template select option optgroup selectedcontent tfoot form input button label font foreignObject desc mi mo mn ms
    mtext annotation-xml g path circle animate set image use text tspan object embed video audio source track link
    meta base frameset frame main section dialog menu dir listing nobr big marquee applet isindex keygen param rb
    xyz custom-el h7 picture canvas fieldset legend datalist output progress meter address search slot portal
    semantics mrow mfrac msup mglyph malignmark animateMotion animateTransform animateColor switch symbol defs
    linearGradient clipPath mask filter feBlend style2 bgsound basefont nextid rtc ruby rp rt noindex)
  @svg_tags ~w(svg math g path animate set animateTransform foreignObject desc title mi mo mtext annotation-xml iframe style script image use text a)
  @style [add_generic_attributes: ["style"], filter_style_properties: ~w(background-image background color), add_tags: ~w(svg animate)]

  @type option_set ::
          :clean
          | :mdex_default
          | :style
          | :style_deny_relative
          | :permissive
          | :comments
          | :deny_relative
          | :id_prefix
          | :classes
          | :svg
          | :set_values

  @spec clean([MDEx.Options.sanitize_option()]) :: [MDEx.Options.sanitize_option()]
  def clean(options), do: MDEx.Options.clean_sanitize_options() |> Keyword.merge(link_rel: nil) |> Keyword.merge(options)

  @spec sanitize(MDExPure.html(), MDEx.Options.sanitize_input()) :: MDExPure.html()
  def sanitize(html, sanitize), do: MDExPure.safe_html(html, sanitize: sanitize, escape: [content: false, curly_braces_in_code: false])

  @spec option_sets() :: [{option_set(), :clean | [MDEx.Options.sanitize_option()]}]
  def option_sets do
    [
      clean: :clean,
      mdex_default: [],
      style: clean(@style ++ [add_tag_attributes: %{"animate" => ~w(attributeName values from to)}]),
      style_deny_relative: clean(@style ++ [url_relative: :deny]),
      permissive:
        clean(
          add_tags: @extra_tags,
          clean_content_tags: [],
          generic_attribute_prefixes: [""],
          strip_comments: false,
          add_url_schemes: ["javascript", "data", "x"]
        ),
      comments: clean(strip_comments: false),
      deny_relative: clean(url_relative: :deny, link_rel: "nofollow"),
      id_prefix: clean(id_prefix: "user-", add_generic_attributes: ["id"]),
      classes: clean(allowed_classes: %{"p" => ["a", "b"], "span" => ["x"]}, add_tags: ["svg", "animate", "set"], add_generic_attributes: ["id"]),
      svg:
        clean(
          add_tags: @svg_tags,
          clean_content_tags: [],
          add_generic_attributes: ~w(id href xlink:href attributeName values from to encoding class src),
          add_tag_attributes: %{"animate" => ~w(dur begin), "svg" => ~w(width height viewBox)}
        ),
      set_values: clean(set_tag_attribute_values: %{"a" => %{"target" => "_blank"}}, add_tag_attribute_values: %{"p" => %{"dir" => ["LTR", "rtl"]}})
    ]
  end

  @spec option_cases() :: [{String.t(), MDExPure.html(), [MDEx.Options.sanitize_option()], MDExPure.html()}]
  def option_cases do
    [
      {"add_tag_attribute_values adds to the values of tag_attribute_values", "<p dir=\"ltr\">a</p><p dir=\"rtl\">b</p><p dir=\"auto\">c</p>",
       [tag_attribute_values: %{"p" => %{"dir" => ["ltr"]}}, add_tag_attribute_values: %{"p" => %{"dir" => ["rtl"]}}],
       "<p dir=\"ltr\">a</p><p dir=\"rtl\">b</p><p>c</p>"},
      {"add_tag_attribute_values alone starts from no values", "<p dir=\"rtl\">b</p><p dir=\"auto\">c</p>",
       [add_tag_attribute_values: %{"p" => %{"dir" => ["rtl"]}}], "<p dir=\"rtl\">b</p><p>c</p>"},
      {"rm_tag_attribute_values removes one value", "<p dir=\"ltr\">a</p><p dir=\"rtl\">b</p>",
       [tag_attribute_values: %{"p" => %{"dir" => ["ltr", "rtl"]}}, rm_tag_attribute_values: %{"p" => %{"dir" => ["rtl"]}}],
       "<p dir=\"ltr\">a</p><p>b</p>"},
      {"set_tag_attribute_value sets one attribute", "<a href=\"/x\">x</a><b>y</b>", [set_tag_attribute_value: %{"a" => %{"target" => "_blank"}}],
       "<a href=\"/x\" target=\"_blank\">x</a><b>y</b>"},
      {"set_tag_attribute_value adds to set_tag_attribute_values", "<a href=\"/x\">x</a><img src=\"/y\">",
       [set_tag_attribute_values: %{"img" => %{"loading" => "lazy"}}, set_tag_attribute_value: %{"a" => %{"target" => "_blank"}}],
       "<a href=\"/x\" target=\"_blank\">x</a><img src=\"/y\" loading=\"lazy\">"},
      {"rm_set_tag_attribute_value removes one attribute to set", "<a href=\"/x\" hreflang=\"pt\">x</a>",
       [set_tag_attribute_values: %{"a" => %{"hreflang" => "en", "target" => "_blank"}}, rm_set_tag_attribute_value: %{"a" => "target"}],
       "<a href=\"/x\" hreflang=\"en\">x</a>"},
      {"rm_generic_attribute_prefixes removes one prefix", "<p data-x=\"1\" aria-y=\"2\">t</p>",
       [generic_attribute_prefixes: ["data-", "aria-"], rm_generic_attribute_prefixes: ["aria-"]], "<p data-x=\"1\">t</p>"},
      {"rm_generic_attribute_prefixes removes every prefix", "<p data-x=\"1\" aria-y=\"2\">t</p>",
       [generic_attribute_prefixes: ["data-", "aria-"], rm_generic_attribute_prefixes: ["aria-", "data-"]], "<p>t</p>"},
      {"add_generic_attribute_prefixes alone", "<p data-x=\"1\" aria-y=\"2\">t</p>", [add_generic_attribute_prefixes: ["aria-"]],
       "<p aria-y=\"2\">t</p>"},
      {"rm_allowed_classes removes one class", "<p class=\"a b c\">t</p>",
       [allowed_classes: %{"p" => ["a", "b"]}, rm_allowed_classes: %{"p" => ["a"]}], "<p class=\"b\">t</p>"},
      {"rm_allowed_classes of every class keeps an empty class attribute", "<p class=\"a b c\">t</p>",
       [allowed_classes: %{"p" => ["a", "b"]}, rm_allowed_classes: %{"p" => ["a", "b"]}], "<p class=\"\">t</p>"},
      {"add_allowed_classes alone", "<span class=\"x y\">t</span><p class=\"x\">u</p>", [add_allowed_classes: %{"span" => ["x"]}],
       "<span class=\"x\">t</span><p>u</p>"},
      {"rm_tag_attributes removes one attribute of one tag", "<a href=\"/x\" hreflang=\"en\">x</a><img src=\"/y\" alt=\"z\">",
       [rm_tag_attributes: %{"a" => ["href"]}], "<a hreflang=\"en\">x</a><img src=\"/y\" alt=\"z\">"},
      {"rm_url_schemes", "<a href=\"http://a\">x</a><a href=\"https://a\">y</a>", [rm_url_schemes: ["http"]], "<a>x</a><a href=\"https://a\">y</a>"},
      {"filter_style_properties keeps the declarations of the listed properties", "<p style=\"font-weight: heavy; color: red\">my html</p>",
       [add_generic_attributes: ["style"], filter_style_properties: ["color"]], "<p style=\"color:red\">my html</p>"},
      {"filter_style_properties keeps an empty style attribute", "<p style=\"position: fixed\">t</p>",
       [add_generic_attributes: ["style"], filter_style_properties: ["color"]], "<p style=\"\">t</p>"},
      {"filter_style_properties: nil keeps the style attribute as written", "<p style=\"position: fixed\">t</p>",
       [add_generic_attributes: ["style"], filter_style_properties: nil], "<p style=\"position: fixed\">t</p>"},
      {"rm_clean_content_tags unwraps the tag and keeps its text", "<style>p{}</style><script>x</script>", [rm_clean_content_tags: ["style"]], "p{}"}
    ]
  end

  @spec inputs() :: [{String.t(), MDExPure.html()}]
  def inputs do
    [
      {"deeply_nested_whitelisted_does_not_cause_stack_overflow", "<b>"},
      {"deeply_nested_blacklisted_does_not_cause_stack_overflow", "<b-b>"},
      {"document_level_tags_cannot_be_whitelisted", "<html><head>head content</head><body><div>test</div></body></html>"},
      {"document_level_tags_cannot_be_whitelisted", "head content<div>test</div>"},
      {"included_angles", "1 < 2"},
      {"included_angles", "1 &lt; 2"},
      {"remove_script", "an <script>evil()</script> example"},
      {"ignore_link", "a <a href=\"http://www.google.com\">good</a> example"},
      {"ignore_link", "a <a href=\"http://www.google.com\" rel=\"noopener noreferrer\">good</a> example"},
      {"remove_unsafe_link", "an <a onclick=\"evil()\" href=\"http://www.google.com\">evil</a> example"},
      {"remove_unsafe_link", "an <a href=\"http://www.google.com\" rel=\"noopener noreferrer\">evil</a> example"},
      {"remove_js_link", "an <a href=\"javascript:evil()\">evil</a> example"},
      {"remove_js_link", "an <a rel=\"noopener noreferrer\">evil</a> example"},
      {"remove_js_cite", "a <q cite=\"https://example.com\">good</q> example"},
      {"remove_js_cite", "an <q cite=\"javascript:evil()\">evil</q> example"},
      {"remove_js_cite", "an <q>evil</q> example"},
      {"remove_js_cite", "an <blockquote cite=\"javascript:evil()\">evil</blockquote> example"},
      {"remove_js_cite", "an <blockquote>evil</blockquote> example"},
      {"remove_js_cite", "an <ins cite=\"javascript:evil()\">evil</ins> example"},
      {"remove_js_cite", "an <ins>evil</ins> example"},
      {"remove_js_cite", "an <del cite=\"javascript:evil()\">evil</del> example"},
      {"remove_js_cite", "an <del>evil</del> example"},
      {"remove_js_srcset", "an <img srcset=\"javascript:evil 1x,https://good 2x\">evil example"},
      {"remove_js_srcset", "an <img>evil example"},
      {"remove_js_srcset", "an <img srcset=\"javascript:evil,https://good 2x\">evil example"},
      {"remove_js_srcset", "an <img srcset=\"https://good,javascript:evil 2x\">evil example"},
      {"remove_js_srcset", "an <img srcset=\" https://good, https://good2  2x \">good example"},
      {"remove_js_srcset", "an <img srcset=\"https://good, https://good2 2x\">good example"},
      {"remove_js_srcset", "an <img srcset=\" https://good 1x, https://good2  2x \">good example"},
      {"remove_js_srcset", "an <img srcset=\"https://good 1x, https://good2 2x\">good example"},
      {"tag_rebalance", "<b>AWESOME!"},
      {"tag_rebalance", "<b>AWESOME!</b>"},
      {"allow_url_relative", "<a href=test>Test</a>"},
      {"allow_url_relative", "<a href=\"test\" rel=\"noopener noreferrer\">Test</a>"},
      {"rewrite_url_relative", "<a href=\"http://example.com/test\" rel=\"noopener noreferrer\">Test</a>"},
      {"rewrite_url_relative_srcset", "<img srcset=\"one, two 1x,https://notriddle.com 3x\">"},
      {"rewrite_url_relative_srcset", "<img srcset=\"http://example.com/one, http://example.com/two 1x, https://notriddle.com 3x\">"},
      {"rewrite_url_relative_with_invalid_url", "<a href="},
      {"rewrite_url_relative_with_invalid_url", ">test</a>"},
      {"rewrite_url_relative_with_invalid_url", "<a rel="},
      {"attribute_filter_drop", "Test<img alt=\"test\">"},
      {"attribute_filter_drop", "Test<img alt=test src=imgtest>"},
      {"url_filter_absolute", "Test<img src=\"https://example.com/images/imgtest\">"},
      {"url_filter_relative", "Test<img alt=\"altalt\" src=\"https://example.com/base/rewrite\">"},
      {"rewrite_url_relative_no_rel", "<a href=\"http://example.com/test\">Test</a>"},
      {"deny_url_relative", "<a rel=\"noopener noreferrer\">Test</a>"},
      {"replace_rel", "<a href=test rel=\"garbage\">Test</a>"},
      {"consider_rel_still_banned", "<a href=\"test\">Test</a>"},
      {"object_data", "<span data=\"javascript:evil()\">Test</span><object></object>M"},
      {"object_data", "<span data=\"javascript:evil()\">Test</span><object data=\"javascript:evil()\"></object>M"},
      {"remove_attributes", "<table border=\"1\"><tr></tr></table>"},
      {"remove_attributes", "<table><tbody><tr></tr></tbody></table>"},
      {"quotes_in_attrs", "<b title='\"'>contents</b>"},
      {"quotes_in_attrs", "<b title=\"&quot;\">contents</b>"},
      {"no_panic_if_rel_is_allowed_and_replaced_span", "<span rel=\"what\">s</span>"},
      {"no_panic_if_rel_is_allowed_and_not_replaced_generic", "<a rel=\"what\">s</a>"},
      {"dont_close_void_elements", "<br>"},
      {"panic_on_allowed_classes_tag_attributes", "<p class=\"foo bar\"><a class=\"baz bleh\">Hey</a></p>"},
      {"remove_non_allowed_classes", "<p class=\"foo bar\"><a class=\"baz\">Hey</a></p>"},
      {"allowed_classes_ascii_whitespace", "<p class=\"a b c d e\"></p>"},
      {"allowed_classes_ascii_whitespace", "<p class=\"a\tb\nc\\x0Cd\re f\\x0B g\\u{2000}\">"},
      {"remove_non_allowed_attributes_with_tag_attribute_values", "<p data-label=\"baz\" name=\"foo\"></p>"},
      {"remove_non_allowed_attributes_with_tag_attribute_values", "<p name=\"foo\"></p>"},
      {"keep_allowed_attributes_with_tag_attribute_values", "<p data-label=\"bar\" name=\"foo\"></p>"},
      {"tag_attribute_values_case_insensitive", "<input type=\"CHECKBOX\" name=\"foo\">"},
      {"set_tag_attribute_values", "<a href=\"https://example.com/\">Link</a>"},
      {"set_tag_attribute_values", "<a href=\"https://example.com/\" target=\"_blank\">Link</a>"},
      {"update_existing_set_tag_attribute_values", "<a target=\"bad\" href=\"https://example.com/\">Link</a>"},
      {"update_existing_set_tag_attribute_values", "<a target=\"_blank\" href=\"https://example.com/\">Link</a>"},
      {"unwhitelisted_set_tag_attribute_values", "<span>hi</span><my-elem>"},
      {"unwhitelisted_set_tag_attribute_values", "<span>hi</span>"},
      {"remove_entity_link",
       "<a href=\"&#x6A&#x61&#x76&#x61&#x73&#x63&#x72&#x69&#x70&#x74&#x3A&#x61&#x6C&#x65&#x72&#x74&#x28&#x27&#x58&#x53&#x53&#x27&#x29\">Click me!</a>"},
      {"remove_entity_link", "<a rel=\"noopener noreferrer\">Click me!</a>"},
      {"remove_relative_url_evaluate",
       "<a href=banned>banned</a><a href=/test/path>fixed</a><a href=path>passed</a><a href=http://google.com/>skipped</a>"},
      {"remove_relative_url_evaluate",
       "<a rel=\"noopener noreferrer\">banned</a><a href=\"/root/test/path\" rel=\"noopener noreferrer\">fixed</a><a href=\"path\" rel=\"noopener noreferrer\">passed</a><a href=\"http://google.com/\" rel=\"noopener noreferrer\">skipped</a>"},
      {"remove_relative_url_evaluate_b", "<a href=banned>banned</a><a href=banned title=test>banned</a><a title=test href=banned>banned</a>"},
      {"remove_relative_url_evaluate_b",
       "<a rel=\"noopener noreferrer\">banned</a><a rel=\"noopener noreferrer\" title=\"test\">banned</a><a title=\"test\" rel=\"noopener noreferrer\">banned</a>"},
      {"remove_relative_url_evaluate_c", "<a href=\"https://www.google.com/\">google</a>"},
      {"remove_relative_url_evaluate_c", "<a href=\"https://www.google.com/\" rel=\"noopener noreferrer\">google</a>"},
      {"clean_children_of_bad_element", "<bad><evil>a</evil>b</bad>"},
      {"display_impl", "a <a>link</a>"},
      {"debug_impl", "Document(a <a>link</a>)"},
      {"string_from_document", "a <a>link"},
      {"id_prefixed", "<a id=\"hello\"></a><b id=\"hello\"></a>"},
      {"id_prefixed", "<a id=\"prefix-hello\" rel=\"noopener noreferrer\"></a><b></b>"},
      {"id_already_prefixed", "<a id=\"prefix-hello\"></a>"},
      {"id_already_prefixed", "<a id=\"prefix-hello\" rel=\"noopener noreferrer\"></a>"},
      {"clean_content_tags", "<script type=\"text/javascript\"><a>Hello!</a></script>"},
      {"only_clean_content_tags", "<em>This is</em><script><a>Hello!</a></script><p>still here!</p>"},
      {"only_clean_content_tags", "<em>This is</em><p>still here!</p>"},
      {"clean_text_test", "<this> is <a test function"},
      {"clean_text_test", "&lt;this&gt;&#32;is&#32;&lt;a&#32;test&#32;function"},
      {"clean_text_spaces_test", "&#9;&#10;&#12;&#32;"},
      {"ns_svg", "<svg><iframe><a title="},
      {"ns_svg", "<svg><iframe>remove me</iframe></svg><iframe>keep me</iframe>"},
      {"ns_svg", "<iframe>keep me</iframe>"},
      {"ns_svg", "<svg><a>remove me</a></svg><iframe>keep me</iframe>"},
      {"ns_svg", "<svg><a>keep me</a></svg><iframe>keep me</iframe>"},
      {"ns_svg", "<svg><a rel=\"noopener noreferrer\">keep me</a></svg><iframe>keep me</iframe>"},
      {"ns_svg_2", "<svg><foreignObject><table><path><xmp><!--</xmp><img title'--&gt;&lt;img src=1 onerror=alert(1)&gt;'>"},
      {"ns_svg_2", "<svg><foreignObject><table></table></foreignObject></svg>"},
      {"ns_svg_3", "<svg><foreignObject><math><iframe><!--</iframe><img src onerror=alert(1)>-->"},
      {"ns_svg_3", "<svg><foreignObject></foreignObject></svg>"},
      {"ns_mathml", "<mglyph></mglyph>"},
      {"ns_mathml", "<math><mtext><div><mglyph>"},
      {"ns_mathml", "<math><mtext><div></div></mtext></math>"},
      {"ns_mathml", "<math><mtext><mglyph>"},
      {"ns_mathml", "<math><mtext><mglyph></mglyph></mtext></math>"},
      {"ns_mathml_2", "<math><mtext><table><mglyph><xmp><!--</xmp><img title='--&gt;&lt;img src=1 onerror=alert(1)&gt;'>"},
      {"ns_mathml_2", "<math><mtext><table></table></mtext></math>"},
      {"ns_mathml_3",
       "<math><annotation-xml encoding=\"text/html\"><xmp><!--</xmp><img title=\"--&gt;&lt;img src=1 onerror=alert(1)&gt;\"></annotation-xml></math>"},
      {"ns_mathml_3", "<math><annotation-xml encoding=\"image/svg+xml\"></annotation-xml></math>"},
      {"ns_mathml_3", "<math><annotation-xml encoding=\"image/svg+xml\"><svg></svg></annotation-xml></math>"},
      {"ns_mathml_3", "<math><annotation-xml encoding='text/html'><xmp><!--</xmp><img title='--&gt;&lt;img src=1 onerror=alert(1)&gt;'>"},
      {"ns_mathml_3", "<math><annotation-xml></annotation-xml></math>"},
      {"ns_mathml_3", "<math><annotation-xml encoding='image/svg+xml'><xmp><!--</xmp><img title='--&gt;&lt;img src=1 onerror=alert(1)&gt;'>"},
      {"ns_mathml_3", "<math><annotation-xml encoding='image/svg+xml'><svg>"},
      {"ns_mathml_4", "<math><mi><svg><iframe><!--</iframe><img src onerror=alert(1)>-->"},
      {"ns_mathml_4", "<math><mi></mi></math>"},
      {"ns_svg_animate_url_attr", "\n            <svg>\n                <a>\n                    <animate attributeName="},
      {"ns_svg_animate_url_attr", "></animate>\n                    <animate attributeName="},
      {"ns_svg_animate_url_attr", "></animate>\n                </a>\n            </svg>\n        "},
      {"ns_svg_animate_url_attr", "\n            <svg>\n                <a rel="},
      {"ns_svg_animate_url_attr", ">\n                    \n                    <animate attributeName="},
      {"ns_svg_animate_url_attr", "></animate>\n                    \n                    <animate attributeName="},
      {"ns_svg_animate_url_attr", "></animate>\n                    \n                    \n                    <animate attributeName="},
      {"ns_svg_animatetransformmotioncolor_url_attr",
       "\n            <svg>\n                <a>\n                    <animateTransform attributeName="},
      {"ns_svg_animatetransformmotioncolor_url_attr", "></animateTransform>\n                    <animateMotion attributeName="},
      {"ns_svg_animatetransformmotioncolor_url_attr", "></animateMotion>\n                    <animateColor attributeName="},
      {"ns_svg_animatetransformmotioncolor_url_attr", "></animateColor>\n                    <animateTransform attributeName="},
      {"ns_svg_animatetransformmotioncolor_url_attr", "></animateColor>\n                </a>\n            </svg>\n        "},
      {"ns_svg_animatetransformmotioncolor_url_attr", ">\n                    <animateTransform attributeName="},
      {"ns_svg_animatetransformmotioncolor_url_attr",
       "></animateColor>\n                    \n                    \n                    \n                </a>\n            </svg>\n        "},
      {"ns_svg_set_url_attr", "\n            <svg>\n                <a>\n                    <set attributeName="},
      {"ns_svg_set_url_attr", "></set>\n                    <set attributeName="},
      {"ns_svg_set_url_attr", "></set>\n                </a>\n            </svg>\n        "},
      {"ns_svg_set_url_attr", ">\n                    <set attributeName="},
      {"ns_svg_set_url_attr", "></set>\n                    \n                </a>\n            </svg>\n        "},
      {"ns_svg_set_url_attr_non_path",
       "magnet:?xt=urn:btih:da39a3ee5e6b4b0d3255bfef95601890afd80709&xt=urn:btmh:1220e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"},
      {"ns_svg_animate_set_attr", "\n            <svg>\n                <a x="},
      {"ns_svg_animate_set_attr",
       ">\n                    \n                    \n                    \n                    \n                    <animate attributeName="},
      {"ns_svg_animate_attr_filter", ">\n                    <animate attributeName="},
      {"ns_svg_animate_url_attr_href", "\n            <svg>\n                <a id="},
      {"ns_svg_animate_url_attr_href", ">\n                </a>\n                <animate href="},
      {"ns_svg_animate_url_attr_href", "></animate>\n                <animate href="},
      {"ns_svg_animate_url_attr_href", "></animate>\n            </svg>\n        "},
      {"ns_svg_animate_url_attr_href", ">\n                </a>\n                \n                <animate href="},
      {"ns_svg_animate_url_attr_href",
       "></animate>\n                \n                \n                \n                \n                \n                \n                \n            </svg>\n        "},
      {"ns_svg_animate_url_attr_href_depends_on_tag_name", "\n            <object id="},
      {"ns_svg_animate_url_attr_href_depends_on_tag_name", "></object>\n            <svg>\n                <g id="},
      {"ns_svg_animate_url_attr_href_depends_on_tag_name", ">\n                </g>\n                <animate href="},
      {"ns_svg_animate_url_attr_href_depends_on_tag_name", "></animate>\n                \n            </svg>\n        "},
      {"ns_svg_animate_set_attr_href",
       ">\n                </a>\n                \n                \n                \n                \n                <animate href="},
      {"ns_svg_animate_attr_filter_href", "></animate>\n                \n                \n            </svg>\n        "},
      {"ns_svg_animate_id_conflict", ">\n                </a>\n                <a id="},
      {"xml_processing_instruction", "<svg><?xml-stylesheet src='slonser' ?></svg>"},
      {"xml_processing_instruction", "<svg></svg>"},
      {"xml_processing_instruction", "<svg><?xml-stylesheet ><img src=x onerror="},
      {"xml_processing_instruction", "> ?></svg>"},
      {"xml_processing_instruction", "<svg></svg><img src=\"x\"> ?&gt;"},
      {"url_scheme_filter_in_css",
       "\n<p style=\"background-image:url(https://example.com)\">ok</p>\n<p style=\"background-image:url(javascript:alert)\">technically still okay, but filtered nonetheless</p>\n<p style='background-image:url(\"https://example.com\")'>ok</p>\n<p style='background-image:url(\"javascript:alert\")'>technically still okay, but filtered nonetheless</p>\n        "},
      {"url_scheme_filter_in_css",
       "\n<p style=\"background-image:url(&quot;https://example.com/&quot;)\">ok</p>\n<p style=\"\">technically still okay, but filtered nonetheless</p>\n<p style=\"background-image:url(&quot;https://example.com/&quot;)\">ok</p>\n<p style=\"\">technically still okay, but filtered nonetheless</p>\n        "},
      {"url_cid_in_css",
       "\n<p style='background-image:url(\"cid:\\\"\")'>fix quotes as required by cid weirdness</p>\n<p style='background-image:url(\"http://example.com/\\\"\")'>percent encoding is used in http</p>\n        "},
      {"url_cid_in_css",
       "\n<p style=\"background-image:url(&quot;cid:\\&quot;&quot;)\">fix quotes as required by cid weirdness</p>\n<p style=\"background-image:url(&quot;http://example.com/%22&quot;)\">percent encoding is used in http</p>\n        "},
      {"url_relative_ok_in_css",
       "\n<p style=\"background-image:url(example.com)\">ok</p>\n<p style='background-image:url(\"example.com\")'>ok</p>\n        "},
      {"url_relative_ok_in_css",
       "\n<p style=\"background-image:url(&quot;https://example.com/%22quoted'/example.com&quot;)\">ok</p>\n<p style=\"background-image:url(&quot;https://example.com/%22quoted'/example.com&quot;)\">ok</p>\n        "},
      {"url_relative_deny_in_css",
       "\n<p style=\"background-image:url(example.com)\">not ok</p>\n<p style='background-image:url(\"example.com\")'>not ok</p>\n        "},
      {"url_relative_deny_in_css", "\n<p style=\"\">not ok</p>\n<p style=\"\">not ok</p>\n        "},
      {"url_fn_case_insensitive_css",
       "\n<p style=\"background-image:Url(example.com)\">not ok</p>\n<p style='background-image:uRl(\"example.com\")'>not ok</p>\n<p style='background-image:urL(\"example.com\")'>not ok</p>\n<p style=\"background-image:Url(https://example.com/)\">ok</p>\n        "},
      {"url_fn_case_insensitive_css",
       "\n<p style=\"\">not ok</p>\n<p style=\"\">not ok</p>\n<p style=\"\">not ok</p>\n<p style=\"background-image:url(&quot;https://example.com/&quot;)\">ok</p>\n        "},
      {"selectedcontent", "<select><selectedcontent></selectedcontent><option>X"},
      {"selectedcontent", "<select><selectedcontent></selectedcontent><option>X</option></select>"},
      {"new_select_parse", "\n<select><style></select><img src onerror=xss()></style></select>\n        "},
      {"new_select_parse", "\n<select></select>\n        "},
      {"selectedcontent_not_in_select",
       "\n<selectedcontent>first</selectedcontent>\n<div><selectedcontent>second</selectedcontent></div>\n<select><selectedcontent>third</selectedcontent></select>\n        "},
      {"selectedcontent_not_in_select",
       "\n<selectedcontent>first</selectedcontent>\n<div><selectedcontent>second</selectedcontent></div>\n<select><selectedcontent></selectedcontent></select>\n        "},
      {"generic_attribute_prefixes_clean", "<a data-1 data-2 code-1 code-2><a>Hello!</a></a>"},
      {"generic_attribute_prefixes_clean", "<a data-1=\"\" rel=\"noopener noreferrer\"></a><a rel=\"noopener noreferrer\">Hello!</a>"},
      {"generic_attribute_prefixes_clean", "<a data-1=\"\" data-2=\"\" rel=\"noopener noreferrer\"></a><a rel=\"noopener noreferrer\">Hello!</a>"},
      {"generic_attribute_prefixes_clean",
       "<a data-1=\"\" data-2=\"\" code-1=\"\" code-2=\"\" rel=\"noopener noreferrer\"></a><a rel=\"noopener noreferrer\">Hello!</a>"},
      {"dense_lesser_than_isnt_html", "1<2"},
      {"what_about_number_elements", "foo<2>bar"},
      {"turbofish_is_html_sadly", "Vec::<u8>::new()"},
      {"stop_grinning", "did you really believe me? <g>"},
      {"rewrite_with_root", "<a href=\"{url}\">test</a>"},
      {"rewrite_with_root", "<a href=\"{result}\" rel=\"noopener noreferrer\">test</a>"}
    ]
  end
end
