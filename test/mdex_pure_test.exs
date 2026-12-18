defmodule MDExPureTest do
  use ExUnit.Case, async: true

  @markdown "- [x] Write\n- [ ] Review"
  @options [extension: [tasklist: true]]
  @document MDExPure.parse_document!(@markdown, @options)
  @invalid_document %{nodes: [%MDEx.Text{literal: nil}]}

  test "the README examples return what the README shows" do
    assert MDExPure.to_html!("# Hello") == "<h1>Hello</h1>"
    assert MDExPure.to_html!("Hello ~~world~~", extension: [strikethrough: true]) == "<p>Hello <del>world</del></p>"

    options = MDExPure.Options.validate!(extension: [table: true])
    assert MDExPure.to_html!("| a |\n|---|\n| b |", options) =~ "<table>"
  end

  test "render functions drop only the trailing line endings" do
    greentext = [extension: [greentext: true]]
    assert MDExPure.to_markdown!(MDExPure.parse_document!("> \n", greentext), greentext) == "> "

    assert MDExPure.to_html!("") == ""
    assert MDExPure.to_markdown!(MDExPure.parse_document!("")) == ""

    document = MDExPure.parse_document!("a\r\n\r\n")

    for result <- [
          MDExPure.to_html!("a\r\n\r\n"),
          MDExPure.to_xml!("a\r\n\r\n"),
          MDExPure.to_html!(document),
          MDExPure.to_xml!(document),
          MDExPure.to_markdown!(document)
        ] do
      refute String.ends_with?(result, ["\r", "\n"])
    end
  end

  test "each bang function returns the value of its non-bang function" do
    assert %MDExPure.Options{extension: %{tasklist: true}} = MDExPure.validate_options!(@options)
    assert MDExPure.validate_options!(@options) == elem(MDExPure.validate_options(@options), 1)

    assert %{nodes: [%MDEx.List{nodes: [%MDEx.TaskItem{checked: true}, %MDEx.TaskItem{checked: false}]}]} = @document

    assert MDExPure.to_html!(@markdown, @options) ==
             "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> Write</li>\n<li><input type=\"checkbox\" disabled=\"\" /> Review</li>\n</ul>"

    assert MDExPure.to_html!(@document, @options) == MDExPure.to_html!(@markdown, @options)
    assert MDExPure.to_markdown!(@document, @options) == "- [x] Write\n- [ ] Review"
    assert MDExPure.to_xml!(@markdown, @options) == elem(MDExPure.to_xml(@markdown, @options), 1)
    assert MDExPure.to_xml!(@document, @options) == MDExPure.to_xml!(@markdown, @options)
    assert MDExPure.to_xml!(@markdown, @options) =~ ~s(<taskitem completed="true">)
  end

  test "each bang function raises the error of its non-bang function" do
    unknown = [unknown: true]
    sanitize = [sanitize: :clean]
    invalid_utf8 = <<97, 255>>

    cases = [
      {&MDExPure.validate_options!/1, [unknown], NimbleOptions.ValidationError},
      {&MDExPure.parse_document!/2, [@markdown, unknown], NimbleOptions.ValidationError},
      {&MDExPure.parse_document!/2, [invalid_utf8, []], MDEx.InvalidInputError},
      {&MDExPure.to_html!/2, [invalid_utf8, []], MDEx.InvalidInputError},
      {&MDExPure.to_html!/2, [@markdown, sanitize], MDEx.UnsupportedOptionError},
      {&MDExPure.to_xml!/2, [invalid_utf8, []], MDEx.InvalidInputError},
      {&MDExPure.to_html!/2, [@invalid_document, []], MDEx.DecodeError},
      {&MDExPure.to_html!/2, [@document, sanitize], MDEx.UnsupportedOptionError},
      {&MDExPure.to_xml!/2, [@invalid_document, []], MDEx.DecodeError},
      {&MDExPure.to_markdown!/2, [@invalid_document, []], MDEx.DecodeError}
    ]

    for {fun, args, exception} <- cases do
      assert_raise exception, fn -> apply(fun, args) end
    end
  end

  test "renders a node or a non-empty list of nodes as a document that holds them" do
    heading = %MDEx.Heading{level: 1, nodes: [%MDEx.Text{literal: "Hi"}]}
    paragraph = %MDEx.Paragraph{nodes: [%MDEx.Text{literal: "text"}]}

    for source <- [heading, [heading, paragraph], %MDEx.Text{literal: "a"}],
        fun <- [:to_html, :to_xml, :to_markdown],
        options <- [[], [render: [sourcepos: true]]] do
      document = %{nodes: List.wrap(source), sourcepos: %MDEx.Sourcepos{}}
      assert apply(MDExPure, fun, [source, options]) == apply(MDExPure, fun, [document, options])
    end

    assert MDExPure.to_html(heading) == {:ok, "<h1>Hi</h1>"}

    for fun <- [:to_html, :to_xml, :to_markdown] do
      for source <- [[], %URI{}] do
        assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: ^source}} = apply(MDExPure, fun, [source, []])
      end

      assert {:error, %MDEx.DecodeError{}} = apply(MDExPure, fun, [%{a: 1}, []])
    end
  end

  test "returns invalid options and a source of the wrong type as errors, which the bang functions raise" do
    calls = [
      {:parse_document, [@document, []], {:invalid_type, @document}},
      {:to_html, [123, []], {:invalid_type, 123}},
      {:to_xml, [nil, []], {:invalid_type, nil}},
      {:to_markdown, [@markdown, []], {:invalid_type, @markdown}},
      {:parse_document, [@markdown, [extension: [nope: true]]], :options},
      {:to_html, [@markdown, :x], :options},
      {:to_xml, [123, [render: [unsafe: 1]]], :options},
      {:to_markdown, [@document, [nope: true]], :options}
    ]

    for {fun, args, expected} <- calls do
      result = apply(MDExPure, fun, args)

      case expected do
        {:invalid_type, found} -> assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: ^found}} = result
        :options -> assert {:error, %NimbleOptions.ValidationError{}} = result
      end

      {:error, exception} = result
      assert_raise exception.__struct__, Exception.message(exception), fn -> apply(MDExPure, :"#{fun}!", args) end
    end
  end
end
