defmodule MDExPure.OptionsTest do
  use ExUnit.Case, async: false
  use ExUnitProperties

  alias MDExPure.Options

  @contract Options.contract()
  @groups [:extension, :parse, :render, :budget]

  test "every entry of cases in priv/options.exs" do
    for {options, expected} <- @contract.cases do
      result =
        case Options.validate(options) do
          {:ok, %Options{}} -> :ok
          {:error, %NimbleOptions.ValidationError{keys_path: keys_path, key: key}} -> {:error, keys_path, key}
        end

      assert {options, result} == {options, expected}
    end
  end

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

      for fun <- [:parse_document, :markdown_to_html, :markdown_to_xml] do
        assert {fun, options, apply(MDExPure, fun, [markdown, struct])} == {fun, options, apply(MDExPure, fun, [markdown, options])}
      end

      for fun <- [:document_to_html, :document_to_xml, :document_to_commonmark] do
        assert {fun, options, apply(MDExPure, fun, [document, struct])} == {fun, options, apply(MDExPure, fun, [document, options])}
      end
    end
  end

  test "valid options and a struct never call NimbleOptions.validate/2" do
    options = [extension: [table: true, header_id_prefix: "h-"], render: %{list_style: :plus, width: 80}, budget: nil, sanitize: false]
    struct = Options.validate!(options)
    every_option = Map.new(@groups, &{&1, Map.fetch!(struct, &1)})
    tracer = spawn_link(fn -> collect([]) end)

    Code.ensure_loaded!(NimbleOptions)
    assert :erlang.trace_pattern({NimbleOptions, :validate, 2}, true, [:local]) == 1
    :erlang.trace(self(), true, [:call, {:tracer, tracer}])

    try do
      for given <- [[], %{}, options, every_option, struct] do
        assert {:ok, _validated} = Options.validate(given)
        assert {:ok, _html} = MDExPure.markdown_to_html("*a*", given)
      end

      assert calls(tracer) == []

      assert {:error, _error} = Options.validate(extension: [table: 1])
      assert calls(tracer) == [{NimbleOptions, :validate, 2}]
    after
      :erlang.trace(self(), false, [:call])
      :erlang.trace_pattern({NimbleOptions, :validate, 2}, false, [:local])
    end
  end

  test "validate!/1 raises the error validate/1 returns" do
    assert {:error, error} = Options.validate(extension: [tabel: true])
    assert_raise NimbleOptions.ValidationError, Exception.message(error), fn -> Options.validate!(extension: [tabel: true]) end
  end

  property "validate/1 returns what NimbleOptions.validate/2 alone returns over schema/0" do
    check all(options <- options(), max_runs: 2_000) do
      assert {options, result(Options.validate(options))} == {options, result(nimble(options))}
    end
  end

  defp options do
    wrong = member_of([true, nil, "x", <<255>>, -1, 3, 2 ** 64, :dash, :semantic, :zzz, 1.0])

    group = fn group ->
      pairs =
        for {key, spec} <- Map.fetch!(@contract, group) do
          tuple({constant(key), frequency([{7, valid(spec)}, {1, wrong}])})
        end

      pairs = list_of(frequency([{20, one_of(pairs)}, {1, tuple({constant(:nope), boolean()})}]), max_length: 8)
      {constant(group), frequency([{20, map(pairs, &Enum.uniq_by(&1, fn {key, _value} -> key end))}, {1, member_of(["x", 1])}])}
    end

    top = [
      {4, group.(:extension)},
      {2, group.(:parse)},
      {4, group.(:render)},
      {1, group.(:budget)},
      {1, {constant(:syntax_highlight), member_of([nil, false, true, [engine: :lumis], [engine: :x], %{inline_code: true}])}},
      {1, {constant(:sanitize), member_of([nil, false, :default, :clean, :x, {:custom, %{}}, [a: 1], "x"])}},
      {1, {constant(:nope), constant(1)}}
    ]

    top
    |> Enum.map(fn {weight, generator} -> {weight, tuple(generator)} end)
    |> frequency()
    |> list_of(max_length: 4)
    |> map(&Enum.uniq_by(&1, fn {key, _value} -> key end))
  end

  defp valid(spec) do
    case {spec[:type], spec[:default]} do
      {:boolean, _default} -> boolean()
      {:string, _default} -> one_of([constant(nil), string(:utf8)])
      {{:enum, atoms}, _default} -> member_of(atoms)
      {{:integer, first..last//1}, nil} -> one_of([constant(nil), integer(first..min(last, 1000)), constant(last)])
      {{:integer, first..last//1}, _default} -> one_of([integer(first..min(last, 1000)), constant(last)])
    end
  end

  defp collect(calls) do
    receive do
      {:trace, _pid, :call, {module, function, args}} -> collect([{module, function, length(args)} | calls])
      {:calls, from, ref} -> send(from, {ref, Enum.reverse(calls)}) && collect([])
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

  defp nimble(options) do
    with {:ok, validated} <- NimbleOptions.validate(options, Options.schema()) do
      groups = Map.new(@groups, &{&1, Map.new(Keyword.fetch!(validated, &1))})
      {:ok, struct!(Options, Map.merge(groups, Map.new(Keyword.take(validated, [:syntax_highlight, :sanitize]))))}
    end
  end

  defp result({:ok, %Options{} = options}), do: {:ok, options}
  defp result({:error, %NimbleOptions.ValidationError{keys_path: keys_path, key: key, message: message}}), do: {:error, keys_path, key, message}
end
