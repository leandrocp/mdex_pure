defmodule MDExPureTest do
  use ExUnit.Case, async: true

  @markdown "- [x] Write\n- [ ] Review"
  @options [extension: [tasklist: true]]
  @document MDExPure.parse_document!(@markdown, @options)
  @invalid_document %{nodes: [%MDEx.Text{literal: nil}]}

  test "the README examples return what the README shows" do
    assert MDExPure.markdown_to_html!("# Hello") == "<h1>Hello</h1>\n"
    assert MDExPure.markdown_to_html!("Hello ~~world~~", extension: [strikethrough: true]) == "<p>Hello <del>world</del></p>\n"

    options = MDExPure.Options.validate!(extension: [table: true])
    assert MDExPure.markdown_to_html!("| a |\n|---|\n| b |", options) =~ "<table>"
  end

  test "each bang function returns the value of its non-bang function" do
    assert %MDExPure.Options{extension: %{tasklist: true}} = MDExPure.validate_options!(@options)
    assert MDExPure.validate_options!(@options) == elem(MDExPure.validate_options(@options), 1)

    assert %{nodes: [%MDEx.List{nodes: [%MDEx.TaskItem{checked: true}, %MDEx.TaskItem{checked: false}]}]} = @document

    assert MDExPure.markdown_to_html!(@markdown, @options) ==
             "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> Write</li>\n<li><input type=\"checkbox\" disabled=\"\" /> Review</li>\n</ul>\n"

    assert MDExPure.document_to_html!(@document, @options) == MDExPure.markdown_to_html!(@markdown, @options)
    assert MDExPure.document_to_commonmark!(@document, @options) == "- [x] Write\n- [ ] Review\n"
    assert MDExPure.markdown_to_xml!(@markdown, @options) == elem(MDExPure.markdown_to_xml(@markdown, @options), 1)
    assert MDExPure.document_to_xml!(@document, @options) == MDExPure.markdown_to_xml!(@markdown, @options)
    assert MDExPure.markdown_to_xml!(@markdown, @options) =~ ~s(<taskitem completed="true">)
  end

  test "each bang function raises the error of its non-bang function" do
    unknown = [unknown: true]
    sanitize = [sanitize: :clean]
    invalid_utf8 = <<97, 255>>

    cases = [
      {&MDExPure.validate_options!/1, [unknown], NimbleOptions.ValidationError},
      {&MDExPure.parse_document!/2, [@markdown, unknown], NimbleOptions.ValidationError},
      {&MDExPure.parse_document!/2, [invalid_utf8, []], MDEx.InvalidInputError},
      {&MDExPure.markdown_to_html!/2, [invalid_utf8, []], MDEx.InvalidInputError},
      {&MDExPure.markdown_to_html!/2, [@markdown, sanitize], MDEx.UnsupportedOptionError},
      {&MDExPure.markdown_to_xml!/2, [invalid_utf8, []], MDEx.InvalidInputError},
      {&MDExPure.document_to_html!/2, [@invalid_document, []], MDEx.DecodeError},
      {&MDExPure.document_to_html!/2, [@document, sanitize], MDEx.UnsupportedOptionError},
      {&MDExPure.document_to_xml!/2, [@invalid_document, []], MDEx.DecodeError},
      {&MDExPure.document_to_commonmark!/2, [@invalid_document, []], MDEx.DecodeError}
    ]

    for {fun, args, exception} <- cases do
      assert_raise exception, fn -> apply(fun, args) end
    end
  end
end
