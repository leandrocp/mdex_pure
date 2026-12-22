defmodule MDExPure.MakeupTest do
  use ExUnit.Case, async: false

  alias Makeup.Registry

  @cases :mdex_core |> Application.app_dir("priv/makeup.exs") |> Code.eval_file() |> elem(0)
  @markdown "```elixir\n:ok\n```"
  @makeup [syntax_highlight: [engine: :makeup]]
  @moduletag :capture_log

  defmodule RaisingLexer do
    def lex(_source, _options), do: raise("no tokens")
  end

  defmodule OptionsLexer do
    def lex(_source, options), do: [{:text, %{}, options |> Enum.sort() |> inspect()}]
  end

  defmodule FailingApp do
    use Application

    def start(_type, _args) do
      if :persistent_term.get(__MODULE__) do
        Registry.register_lexer(Makeup.Lexers.ElixirLexer, names: ["failing"])
        Supervisor.start_link([], strategy: :one_for_one)
      else
        {:error, :not_yet}
      end
    end
  end

  test "to_html/2 returns the HTML of every entry of priv/makeup.exs" do
    for {markdown, options, html} <- @cases do
      assert {markdown, options, MDExPure.to_html!(markdown, options)} == {markdown, options, html}
    end
  end

  test "to_html/2 returns the HTML of every entry of priv/makeup.exs for its document" do
    for {markdown, options, html} <- @cases do
      document = MDExPure.parse_document!(markdown, options)
      assert {markdown, options, MDExPure.to_html!(document, options)} == {markdown, options, html}
    end
  end

  test "to_html/2 writes the bytes of Makeup.highlight_inner_html/2 inside <code>" do
    code = "def f(x), do: [\"<\#{x}>\", 'a' && {:ok, %{b: \"&\"}}]\n"
    lexer_options = [group_prefix: "group"]
    {:ok, _started} = Application.ensure_all_started(:makeup_elixir)

    assert MDExPure.to_html!("```elixir\n#{code}```", syntax_highlight: [engine: :makeup, opts: [lexer_options: lexer_options]]) ==
             ~s(<pre class="highlight"><code class="language-elixir">) <>
               Makeup.highlight_inner_html(code, lexer: "elixir", lexer_options: lexer_options) <> "</code></pre>"
  end

  test "to_html/2 keeps makeup's random group prefix" do
    assert MDExPure.to_html!("```elixir\n{:ok}\n```", @makeup) =~ ~r/data-group-id="\d{10}-1"/
  end

  test "a fence without a lexer renders as it does without syntax_highlight:" do
    markdown = "```nope\n<a>\n```"

    assert MDExPure.to_html!("#{markdown}\n\n#{@markdown}", @makeup) ==
             MDExPure.to_html!(markdown) <> "\n" <> MDExPure.to_html!(@markdown, @makeup)
  end

  test "a fence whose lexer raises renders as it does without syntax_highlight:" do
    {:ok, _started} = Application.ensure_all_started(:makeup)
    Registry.register_lexer(RaisingLexer, names: ["raising"])
    markdown = "```raising\n<a>\n```"

    assert MDExPure.to_html!("#{markdown}\n\n#{@markdown}", @makeup) ==
             MDExPure.to_html!(markdown) <> "\n" <> MDExPure.to_html!(@markdown, @makeup)
  end

  test "a lexer receives its registered options with the caller's lexer_options:" do
    {:ok, _started} = Application.ensure_all_started(:makeup)
    Registry.register_lexer(OptionsLexer, names: ["options"], options: [a: 1, b: 1])
    options = [syntax_highlight: [engine: :makeup, opts: [lexer_options: [b: 2, c: 3]]]]

    assert MDExPure.to_html!("```options\n```", options) =~ "[a: 1, b: 2, c: 3]"
  end

  test "a lexer application that is not started is started on the first lookup" do
    Application.stop(:makeup_elixir)
    Application.stop(:makeup)
    Application.unload(:makeup)
    :persistent_term.erase({MDExPure.Makeup, :started})

    assert MDExPure.to_html!(@markdown, @makeup) =~ ~s(<span class="ss">:ok</span>)
  end

  @tag :tmp_dir
  test "a lexer application that fails to start is started again by the next render", %{tmp_dir: tmp_dir} do
    ebin = Path.join([tmp_dir, "makeup_failing", "ebin"])
    File.mkdir_p!(ebin)
    app = ~s({application, makeup_failing, [{vsn, "0.1.0"}, {modules, []}, {applications, [kernel, stdlib]}, {mod, {'#{FailingApp}', []}}]}.\n)
    File.write!(Path.join(ebin, "makeup_failing.app"), app)
    on_exit(fn -> :code.del_path(String.to_charlist(ebin)) end)
    on_exit(fn -> Application.stop(:makeup_failing) end)
    :code.add_pathz(String.to_charlist(ebin))
    :persistent_term.put(FailingApp, false)
    markdown = "```failing\n:ok\n```"
    refute MDExPure.to_html!(markdown, @makeup) =~ "<span"

    :persistent_term.put(FailingApp, true)

    assert MDExPure.to_html!(markdown, @makeup) =~ ~s(<span class="ss">:ok</span>)
  end

  test "a lexer added to the code path after the first lookup is found" do
    ebin = :makeup_elixir |> :code.lib_dir() |> Path.join("ebin") |> String.to_charlist()
    on_exit(fn -> :code.add_pathz(ebin) end)
    Application.stop(:makeup_elixir)
    Application.unload(:makeup_elixir)
    {:ok, _started} = Application.ensure_all_started(:makeup)
    Registry.clean_name_registry()
    Registry.clean_extension_registry()
    :code.del_path(ebin)
    refute MDExPure.to_html!(@markdown, @makeup) =~ "<span"

    :code.add_pathz(ebin)

    assert MDExPure.to_html!(@markdown, @makeup) =~ ~s(<span class="ss">:ok</span>)
  end

  describe "without makeup installed" do
    setup do
      ebin = :makeup |> :code.lib_dir() |> Path.join("ebin") |> String.to_charlist()
      on_exit(fn -> :code.add_pathz(ebin) end)
      :code.del_path(ebin)

      :code.purge(Makeup)
      :code.delete(Makeup)
      :ok
    end

    test "to_html/2 returns SyntaxHighlightError naming the packages" do
      assert {:error, %MDEx.SyntaxHighlightError{message: message}} = MDExPure.to_html(@markdown, @makeup)
      assert message =~ ~s({:makeup, "~> 1.2"})
      assert message =~ ~s({:makeup_elixir, "~> 1.0"})
    end

    test "to_html!/2 raises SyntaxHighlightError" do
      assert_raise MDEx.SyntaxHighlightError, fn -> MDExPure.to_html!(@markdown, @makeup) end
    end
  end

  test "to_html/2 returns SyntaxHighlightError for engine: :syntect" do
    assert {:error, %MDEx.SyntaxHighlightError{message: message}} = MDExPure.to_html(@markdown, syntax_highlight: [engine: :syntect])
    assert message =~ "engine: :makeup"
  end

  test "opts: that makeup does not take return ValidationError" do
    for opts <- [
          [formatter: :html_linked],
          [style: :one_dark_style],
          [theme: "onedark"],
          [formatter_options: [css_class: 1]],
          [formatter_options: [highlight_tag: 1]],
          [formatter_options: :html],
          [lexer_options: :g],
          :html_linked
        ] do
      result = MDExPure.to_html(@markdown, syntax_highlight: [engine: :makeup, opts: opts])
      assert {^opts, {:error, %NimbleOptions.ValidationError{}}} = {opts, result}
    end
  end

  test "the functions that write no HTML ignore engine: :makeup" do
    document = MDExPure.parse_document!(@markdown)

    assert MDExPure.parse_document!(@markdown, @makeup) == document
    assert MDExPure.to_xml!(@markdown, @makeup) == MDExPure.to_xml!(@markdown)
    assert MDExPure.to_markdown!(document, @makeup) == MDExPure.to_markdown!(document)
  end
end
