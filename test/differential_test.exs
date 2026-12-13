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

  for file <- Fixtures.files() do
    @fixture file
    test "documents of #{file}" do
      Fixtures.check(@fixture, :ast, @known_failures, fn example, options ->
        {:ok, native} = MDExNative.Comrak.parse_document(example.markdown, options)
        actual = with {:ok, document} <- MDExPure.parse_document(example.markdown, options), do: document
        {actual, Fixtures.to_pure(native)}
      end)
    end
  end
end
