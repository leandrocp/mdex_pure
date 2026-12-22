defmodule MDExPure.LumisTest do
  use ExUnit.Case, async: true

  @cases :mdex_core |> Application.app_dir("priv/lumis.exs") |> Code.eval_file() |> elem(0)

  test "to_html/2 returns the HTML of every entry of priv/lumis.exs" do
    for {markdown, options, html} <- @cases do
      assert {markdown, options, MDExPure.to_html!(markdown, options)} == {markdown, options, html}
    end
  end

  test "to_html/2 returns the HTML of every entry of priv/lumis.exs for its document" do
    for {markdown, options, html} <- @cases do
      document = MDExPure.parse_document!(markdown, options)
      assert {markdown, options, MDExPure.to_html!(document, options)} == {markdown, options, html}
    end
  end

  test "to_html/2 writes the bytes of Lumis.highlight!/2 for a fence" do
    source = "defmodule A do\n  def f(x), do: \"<\#{x}>\"\nend"

    assert MDExPure.to_html!("```elixir\n#{source}\n```", syntax_highlight: [engine: :lumis]) ==
             Lumis.highlight!(source, formatter: {:html_inline, theme: "onedark", language: "elixir"})
  end

  test "to_html/2 returns unknown Lumis options as a NimbleOptions.ValidationError" do
    assert {:error,
            %NimbleOptions.ValidationError{
              key: :syntax_highlight,
              message: "invalid value for :syntax_highlight option: invalid value for :opts option: " <> _
            }} =
             MDExPure.to_html("```rust\nx\n```", syntax_highlight: [engine: :lumis, opts: [nope: 1]])
  end

  test "to_html/2 names no atom after a fence attribute" do
    name = "data-lumis-#{System.unique_integer([:positive])}"
    options = [extension: [fenced_code_attributes: true], render: [unsafe: true, attributes: true], syntax_highlight: [engine: :lumis]]

    assert MDExPure.to_html!("```rust {#{name}=1}\nx\n```", options) =~ ~s(#{name}="1")
    assert_raise ArgumentError, fn -> String.to_existing_atom(name) end
  end
end
