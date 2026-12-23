defmodule MDExPure.LumisTest do
  use ExUnit.Case, async: true

  for {{markdown, options, html}, index} <- :mdex_core |> Application.app_dir("priv/lumis.exs") |> Code.eval_file() |> elem(0) |> Enum.with_index() do
    @markdown markdown
    @options options
    @html html

    test "to_html/2 returns the HTML of entry #{index} of priv/lumis.exs" do
      assert MDExPure.to_html!(@markdown, @options) == @html
    end

    test "to_html/2 returns the HTML of entry #{index} of priv/lumis.exs for its document" do
      assert @markdown |> MDExPure.parse_document!(@options) |> MDExPure.to_html!(@options) == @html
    end
  end

  test "to_html/2 writes the bytes of Lumis.highlight!/2 for a fence" do
    source = "defmodule A do\n  def f(x), do: \"<\#{x}>\"\nend"

    assert MDExPure.to_html!("```elixir\n#{source}\n```", syntax_highlight: [engine: :lumis]) ==
             Lumis.highlight!(source, formatter: {:html_inline, theme: "onedark", language: "elixir"})
  end

  for opts <- [
        [nope: 1],
        1,
        "x",
        [formatter: MDExPure.LumisTest],
        [formatter: {MDExPure.LumisTest, []}],
        [formatter: "html_inline"],
        [inline_style: 1],
        [inline_style: "true"],
        [inline_style: :yes],
        [formatter: {:html_multi_themes, themes: [:a]}],
        [formatter: {:html_multi_themes, themes: [1]}],
        [formatter: {:html_multi_themes, themes: [{:a, "dracula", 1}]}],
        [formatter: {:html_inline, header: [1]}],
        [formatter: {:html_inline, header: [:a]}],
        [formatter: {:html_inline, header: [{:a, 1, 2}]}],
        [formatter: {:html_inline, highlight_lines: [1]}],
        [formatter: {:html_multi_themes, themes: [light: "Dracula"]}],
        [formatter: {:html_inline, highlight_lines: %{lines: [-1]}}],
        [formatter: {:html_linked, highlight_lines: %{lines: [18_446_744_073_709_551_616]}}],
        [formatter: {:html_multi_themes, themes: [light: "dracula"], highlight_lines: %{lines: [-2..3]}}],
        [budget: [time_limit: 18_446_744_073_709_551_616]],
        [{:theme, "dracula"} | :x],
        [formatter: {:html_multi_themes, themes: [{:light, "github_light"} | :x]}],
        [formatter: {:html_inline, pre_attrs: [{"a", "b"} | :x]}],
        [formatter: {:html_inline, highlight_lines: %{lines: [1 | 2]}}]
      ] do
    @opts opts

    test "to_html/2 returns opts: #{inspect(opts)} as a NimbleOptions.ValidationError" do
      assert {:error,
              %NimbleOptions.ValidationError{
                key: :syntax_highlight,
                message: "invalid value for :syntax_highlight option: invalid value for :opts option: " <> _
              }} =
               MDExPure.to_html("```rust\nx\n```", syntax_highlight: [engine: :lumis, opts: @opts])
    end
  end

  test "to_html/2 returns engine: nil as a NimbleOptions.ValidationError" do
    assert {:error, %NimbleOptions.ValidationError{key: :syntax_highlight}} = MDExPure.to_html("```rust\nx\n```", syntax_highlight: [engine: nil])
  end

  test "to_html/2 prints no warning for a deprecated Lumis option" do
    assert ExUnit.CaptureIO.capture_io(:stderr, fn ->
             MDExPure.to_html!("```rust\nx\n```", syntax_highlight: [engine: :lumis, opts: [theme: "dracula"]])
           end) == ""
  end

  test "to_html/2 names no atom after a fence attribute" do
    name = "data-lumis-#{System.unique_integer([:positive])}"
    options = [extension: [fenced_code_attributes: true], render: [unsafe: true, attributes: true], syntax_highlight: [engine: :lumis]]

    assert MDExPure.to_html!("```rust {#{name}=1}\nx\n```", options) =~ ~s(#{name}="1")
    assert_raise ArgumentError, fn -> String.to_existing_atom(name) end
  end
end
