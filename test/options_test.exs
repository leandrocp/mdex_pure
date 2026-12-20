defmodule MDExPure.OptionsTest do
  use ExUnit.Case, async: false

  alias MDEx.Options

  @groups [:extension, :parse, :render, :budget]

  test "every function returns the same result for a struct as for the options it was built from" do
    markdown = "# T\n\n| a | b |\n|-|-|\n| ~~c~~ | www.d.e |\n\n- [x] f\n\n```elixir\ng\n```\n"

    for options <- [
          [],
          [extension: [table: true, strikethrough: true, autolink: true, tasklist: true], render: [unsafe: true, sourcepos: true]],
          %{extension: %{header_id_prefix: "h-"}, parse: %{smart: true}, render: %{list_style: :star, width: 20}},
          [extension: [table: true], sanitize: false, syntax_highlight: [engine: :lumis], budget: [parse_time: 0]]
        ] do
      struct = Options.validate!(options)
      {:ok, document} = MDExPure.parse_document(markdown, options)

      for fun <- [:parse_document, :to_html, :to_xml] do
        assert {fun, options, apply(MDExPure, fun, [markdown, struct])} == {fun, options, apply(MDExPure, fun, [markdown, options])}
      end

      for fun <- [:to_html, :to_xml, :to_markdown] do
        assert {fun, options, apply(MDExPure, fun, [document, struct])} == {fun, options, apply(MDExPure, fun, [document, options])}
      end
    end
  end

  test "valid options and a struct never call NimbleOptions.validate/2" do
    options = [extension: [table: true, header_id_prefix: "h-"], render: %{list_style: :plus, width: 80}, budget: nil, sanitize: false]
    struct = Options.validate!(options)
    every_option = Map.new(@groups, &{&1, Map.fetch!(struct, &1)})

    traced(fn tracer ->
      for given <- [[], %{}, options, every_option, struct] do
        assert {:ok, _validated} = Options.validate(given)
        assert {:ok, _html} = MDExPure.to_html("*a*", given)
      end

      assert calls(tracer) == []
    end)
  end

  test "invalid options call NimbleOptions.validate/2 once" do
    traced(fn tracer ->
      assert {:error, _error} = Options.validate(extension: [table: 1])
      assert calls(tracer) == [{NimbleOptions, :validate, 2}]
    end)
  end

  @spec traced((pid() -> true)) :: :ok
  defp traced(fun) do
    tracer = spawn_link(fn -> collect([]) end)

    Code.ensure_loaded!(NimbleOptions)
    assert :erlang.trace_pattern({NimbleOptions, :validate, 2}, true, [:local]) == 1
    :erlang.trace(self(), true, [:call, {:tracer, tracer}])

    try do
      fun.(tracer)
      :ok
    after
      :erlang.trace(self(), false, [:call])
      :erlang.trace_pattern({NimbleOptions, :validate, 2}, false, [:local])
    end
  end

  defp collect(calls) do
    receive do
      {:trace, _pid, :call, {module, function, args}} ->
        collect([{module, function, length(args)} | calls])

      {:calls, from, ref} ->
        send(from, {ref, Enum.reverse(calls)})
        collect([])
    end
  end

  defp calls(tracer) do
    delivered = :erlang.trace_delivered(self())
    assert_receive {:trace_delivered, _pid, ^delivered}
    ref = make_ref()
    send(tracer, {:calls, self(), ref})
    assert_receive {^ref, calls}
    calls
  end
end
