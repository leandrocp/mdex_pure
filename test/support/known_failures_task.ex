defmodule Mix.Tasks.MdexPure.KnownFailures do
  @shortdoc "Rewrites test/fixtures/known_failures.exs from the examples that fail now"

  @moduledoc """
  Rewrites `test/fixtures/known_failures.exs` with the examples mdex_pure fails now.

      MIX_ENV=test mix mdex_pure.known_failures

  Use it after porting a part of comrak, then read the diff of the file: it
  must only lose examples. An example that it adds is a regression to fix.
  """

  use Mix.Task

  alias MDExPure.Test.Fixtures

  @path "test/fixtures/known_failures.exs"

  @impl true
  def run(_args) do
    Mix.Task.run("app.start")

    [header, _lists] = @path |> File.read!() |> String.split("%{\n", parts: 2)
    html = section(:html, &Fixtures.html_result/2)
    ast = section(:ast, &Fixtures.ast_result/2)
    File.write!(@path, [header, "%{\n", html, ",\n", ast, "\n}\n"])
  end

  defp section(kind, fun) do
    files =
      for file <- Fixtures.files(),
          failing = for({example, actual, expected} <- Fixtures.results(file, fun), actual != expected, do: example.number),
          failing != [] do
        Mix.shell().info("#{kind} #{file}: #{length(failing)} failing")
        "    #{inspect(file)} => #{inspect(ranges(failing), limit: :infinity, charlists: :as_lists)}"
      end

    ["  #{kind}: %{\n", Enum.intersperse(files, ",\n"), "\n  }"]
  end

  # [1, 2, 3, 7] becomes [1..3, 7].
  defp ranges(numbers) do
    numbers
    |> Enum.chunk_while(
      nil,
      fn
        number, nil -> {:cont, number..number}
        number, first..last when number == last + 1 -> {:cont, first..number}
        number, range -> {:cont, range, number..number}
      end,
      fn range -> {:cont, range, nil} end
    )
    |> Enum.map(fn
      number..number -> number
      range -> range
    end)
  end
end
