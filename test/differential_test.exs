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
    {"- a\n\n  <div>\n  b\n\n- c\n- <b>\n- d\n  <i>\n  e\n", render: [compact_html: true, unsafe: true]}
  ]

  test "documents and HTML of hand-written documents" do
    for {markdown, options} <- @documents do
      {:ok, reference_document} = MDExNative.Comrak.parse_document(markdown, options)

      assert {markdown, MDExPure.parse_document(markdown, options)} == {markdown, {:ok, Fixtures.to_pure(reference_document)}}
      assert {markdown, MDExPure.markdown_to_html(markdown, options)} == {markdown, MDExNative.Comrak.markdown_to_html(markdown, options)}
    end
  end

  for file <- Fixtures.files() do
    @fixture file
    test "documents of #{file}" do
      Fixtures.check(@fixture, :ast, @known_failures, &Fixtures.ast_result/2)
    end
  end
end
