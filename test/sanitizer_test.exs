defmodule MDExPure.SanitizerTest do
  use ExUnit.Case, async: true

  alias MDExPure.Test.Fixtures
  alias MDExPure.Test.Reference
  alias MDExPure.Test.SanitizerCases

  @unsafe_html ~s|<p onclick="x()" class="a" style="color: red; position: fixed">a<script>s()</script><a href="/r">b</a><code>{c}</code>/'</p><!-- d -->|
  @unsafe_markdown ~s|# h\n\n<div onclick="x()" class="a" style="color: red; position: fixed">\n\n[b](/r) `{c}` <script>s()</script>\n\n</div>\n|
  @sanitize [[], %{}, :clean, :default, [rm_tags: ["a"]], [add_tags: ["x-y"], link_rel: nil], %{strip_comments: false}]

  css_urls =
    for {name, html} <- SanitizerCases.inputs(),
        name in ["url_scheme_filter_in_css", "url_cid_in_css"],
        String.contains?(html, "url(\"http") or String.contains?(html, "url(http"),
        do: html

  known_differences = %{
    permissive: [~s|an <img srcset="https://good,javascript:evil 2x">evil example|],
    style: css_urls,
    style_deny_relative: css_urls
  }

  @url_parse_examples %{
    "docs/extensions/inline-footnotes.md" => [29],
    "docs/extensions/spoiler.md" => [26],
    "docs/extensions/superscript-subscript.md" => [26],
    "docs/options/escaped-char-spans.md" => [13]
  }

  for {set, sanitize} <- SanitizerCases.option_sets() do
    test "the HTML of ammonia's tests is cleaned to ammonia's bytes under the option set #{set}, but for the known differences" do
      sanitize = unquote(Macro.escape(sanitize))
      differ = for {_name, html} <- SanitizerCases.inputs(), SanitizerCases.sanitize(html, sanitize) != Reference.sanitized(html, sanitize), do: html
      assert Enum.sort(differ) == Enum.sort(unquote(Map.get(known_differences, set, [])))
    end
  end

  for {name, html, options, expected} <- SanitizerCases.option_cases() do
    test "safe_html/2 gives ammonia's HTML: #{name}" do
      sanitize = SanitizerCases.clean(unquote(Macro.escape(options)))
      assert Reference.sanitized(unquote(html), sanitize) == unquote(expected)
      assert SanitizerCases.sanitize(unquote(html), sanitize) == unquote(expected)
    end
  end

  test "sanitize: with MDEx.Options.clean_sanitize_options/0 cleans the HTML of ammonia's tests as sanitize: :clean does" do
    for {_name, html} <- SanitizerCases.inputs() do
      assert {html, SanitizerCases.sanitize(html, MDEx.Options.clean_sanitize_options())} == {html, SanitizerCases.sanitize(html, :clean)}
    end
  end

  test "filter_style_properties: is skipped when style is an allowed tag, as mdex_native skips it" do
    sanitize = SanitizerCases.clean(add_tags: ["style"], clean_content_tags: [], filter_style_properties: ["color"])
    assert Reference.sanitized("<style>p{}</style>", sanitize) == "<style>p{}</style>"
    assert SanitizerCases.sanitize("<style>p{}</style>", sanitize) == "<style>p{}</style>"
  end

  test "a URL attribute is checked by its scheme alone, where ammonia removes one its URL parser refuses" do
    html = ~s|<a href="https://example.com%5E">a</a>|
    assert Reference.sanitized(html, :clean) == ~s|<a rel="noopener noreferrer">a</a>|
    assert SanitizerCases.sanitize(html, :clean) == ~s|<a href="https://example.com%5E" rel="noopener noreferrer">a</a>|
  end

  test "a processing instruction is removed, where ammonia keeps it as a comment under strip_comments: false" do
    sanitize = SanitizerCases.clean(strip_comments: false)
    assert Reference.sanitized("a<?php x ?>b<!-- c -->", sanitize) == "a<!--?php x ?-->b<!-- c -->"
    assert SanitizerCases.sanitize("a<?php x ?>b<!-- c -->", sanitize) == "ab<!-- c -->"
  end

  test "a formatting end tag does not close an open search element, where ammonia closes it" do
    sanitize = SanitizerCases.clean(add_tags: ["search"])
    assert Reference.sanitized("<i><search></i>x", sanitize) == "<i><search></search></i>x"
    assert SanitizerCases.sanitize("<i><search></i>x", sanitize) == "<i></i><search><i></i>x</search>"
  end

  test "twelve formatting elements that a paragraph closed are opened again around the next text, as in ammonia" do
    html = "<p>" <> Enum.map_join(1..12, &"<b title=#{&1}>") <> "</p>x"
    reopened = formatting(1..12, "x")
    assert Reference.sanitized(html, :clean) == "<p>" <> formatting(1..12, "") <> "</p>" <> reopened
    assert SanitizerCases.sanitize(html, :clean) == "<p>" <> formatting(1..12, "") <> "</p>" <> reopened
  end

  test "of thirteen formatting elements that a paragraph closed, the last twelve are opened again, where ammonia opens them all" do
    html = "<p>" <> Enum.map_join(1..13, &"<b title=#{&1}>") <> "</p>x"
    assert Reference.sanitized(html, :clean) == "<p>" <> formatting(1..13, "") <> "</p>" <> formatting(1..13, "x")
    assert SanitizerCases.sanitize(html, :clean) == "<p>" <> formatting(1..13, "") <> "</p>" <> formatting(2..13, "x")
  end

  test "2,000 paragraphs, each after one more formatting element, hold at most its own and 12 opened again" do
    html = Enum.map_join(1..2_000, &"<b title=#{&1}><p>")
    elements = html |> SanitizerCases.sanitize(:clean) |> String.split("<b ") |> length()
    assert elements - 1 <= 13 * 2_000
  end

  test "a byte order mark at the start of the HTML is removed, as ammonia removes it" do
    assert Reference.sanitized("\uFEFF<b>a</b>", :clean) == "<b>a</b>"
    assert SanitizerCases.sanitize("\uFEFF<b>a</b>", :clean) == "<b>a</b>"
  end

  test "a second byte order mark at the start of the HTML is kept, as ammonia keeps it" do
    assert Reference.sanitized("\uFEFF\uFEFFa", :clean) == "\uFEFFa"
    assert SanitizerCases.sanitize("\uFEFF\uFEFFa", :clean) == "\uFEFFa"
  end

  test "safe_html/2 without sanitize: sanitizes with MDEx's default sanitize options, as sanitize: [] does" do
    assert MDExPure.safe_html(@unsafe_html) == MDExPure.safe_html(@unsafe_html, sanitize: [])
  end

  test "safe_html/2 sanitizes and then escapes as mdex_native does, for every sanitize: and escape:" do
    for sanitize <- @sanitize, content <- [true, false], braces <- [true, false] do
      native = [sanitize: Reference.native_sanitize(sanitize), escape_content: content, escape_curly_braces_in_code: braces]

      assert {sanitize, content, braces,
              MDExPure.safe_html(@unsafe_html, sanitize: sanitize, escape: [content: content, curly_braces_in_code: braces])} ==
               {sanitize, content, braces, Reference.safe_html(@unsafe_html, native)}
    end
  end

  test "to_html/2 sanitizes Markdown as mdex_native does, for every sanitize:" do
    for sanitize <- @sanitize, options = [extension: [header_id_prefix: ""], render: [unsafe: true]] do
      assert {sanitize, MDExPure.to_html(@unsafe_markdown, options ++ [sanitize: sanitize])} ==
               {sanitize, Reference.to_html(@unsafe_markdown, options ++ [sanitize: Reference.native_sanitize(sanitize)])}
    end
  end

  test "to_html/2 sanitizes a document as mdex_native does, for every sanitize:" do
    options = [extension: [header_id_prefix: ""], render: [unsafe: true]]
    {:ok, document} = MDExPure.parse_document(@unsafe_markdown, options)

    for sanitize <- @sanitize do
      assert {sanitize, MDExPure.to_html(document, options ++ [sanitize: sanitize])} ==
               {sanitize, Reference.to_html(document, options ++ [sanitize: Reference.native_sanitize(sanitize)])}
    end
  end

  test "to_html/2 takes the sanitize options in a %MDEx.Options{}" do
    options = MDEx.Options.validate!(render: [unsafe: true], sanitize: [rm_tags: ["a"]])
    assert MDExPure.to_html("[b](/r)<script>s()</script>", options) == {:ok, "<p>b</p>"}
  end

  test "to_html/2 escapes the braces of code after it sanitizes, so that the sanitizer does not write them back" do
    markdown = ~s|`{@secret}` and <b onclick="x()">bold</b>|
    options = [extension: [phoenix_heex: true], render: [unsafe: true]]
    html = {:ok, "<p><code>&lbrace;@secret&rbrace;</code> and <b>bold</b></p>"}

    assert Reference.to_html(markdown, options ++ [sanitize: Reference.native_sanitize([])]) == html
    assert MDExPure.to_html(markdown, options ++ [sanitize: []]) == html
  end

  for file <- Fixtures.files(), heex <- [false, true] do
    test "to_html/2 sanitizes the examples of #{file} as mdex_native does with phoenix_heex: #{heex}" do
      calls =
        for example <- Fixtures.examples(unquote(file)),
            not example.disabled,
            example.number not in Map.get(@url_parse_examples, unquote(file), []) do
          options = example.flags |> Fixtures.options() |> put(:render, :unsafe, true)
          options = if unquote(heex), do: put(options, :extension, :phoenix_heex, true), else: options
          {[example.markdown, options ++ [sanitize: Reference.native_sanitize([])]], MDExPure.to_html(example.markdown, options ++ [sanitize: []])}
        end

      assert Reference.same_html?(Enum.map(calls, &elem(&1, 0)), Enum.map(calls, &elem(&1, 1)))
    end
  end

  for {file, numbers} <- @url_parse_examples, number <- numbers do
    test "to_html/2 keeps the href of example #{number} of #{file}, whose URL ammonia's URL parser refuses" do
      example = Enum.find(Fixtures.examples(unquote(file)), &(&1.number == unquote(number)))
      options = example.flags |> Fixtures.options() |> put(:render, :unsafe, true)
      {:ok, unsanitized} = MDExPure.to_html(example.markdown, options)
      {:ok, native} = Reference.to_html(example.markdown, options ++ [sanitize: Reference.native_sanitize([])])
      {:ok, pure} = MDExPure.to_html(example.markdown, options ++ [sanitize: []])

      assert hrefs(pure) == hrefs(unsanitized)
      assert hrefs(pure) -- hrefs(native) != []
      assert Regex.replace(~r/ href="[^"]*"/, pure, "") == Regex.replace(~r/ href="[^"]*"/, native, "")
    end
  end

  test "to_html/2 with sanitize: takes linear work on nested block quotes" do
    work = work(String.duplicate(">", 2_000) <> " a")
    doubled = work(String.duplicate(">", 4_000) <> " a")

    assert doubled / work < 2.6, "#{work} reductions at 2000, #{doubled} at 4000"
  end

  @spec put(MDExPure.options(), :extension | :render, atom(), boolean()) :: MDExPure.options()
  defp put(options, group, key, value),
    do: options |> Keyword.put_new(group, []) |> Keyword.update!(group, &Keyword.put(&1, key, value)) |> List.keysort(0)

  @spec hrefs(MDExPure.html()) :: [String.t()]
  defp hrefs(html), do: for([_match, href] <- Regex.scan(~r/ href="([^"]*)"/, html), do: href)

  @spec work(MDExPure.markdown()) :: pos_integer()
  defp work(markdown) do
    task =
      Task.async(fn ->
        {:reductions, before} = Process.info(self(), :reductions)
        {:ok, _html} = MDExPure.to_html(markdown, sanitize: [])
        {:reductions, after_} = Process.info(self(), :reductions)
        after_ - before
      end)

    Task.await(task, 60_000)
  end

  @spec formatting(Range.t(), MDExPure.html()) :: MDExPure.html()
  defp formatting(titles, content), do: Enum.map_join(titles, &~s|<b title="#{&1}">|) <> content <> String.duplicate("</b>", Enum.count(titles))
end
