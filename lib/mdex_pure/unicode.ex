defmodule MDExPure.Unicode do
  @moduledoc false

  # The Unicode tables comrak 1.4.0 takes from crates, each at the Unicode
  # version of its crate (see script/vendor-unicode, which writes priv/unicode):
  #
  #   * `punctuation?/1` is finl_unicode 1.4.0's `is_punctuation` or `is_symbol`, at Unicode 17.0.0.
  #   * `case_fold/1` is caseless 0.2.2's `default_case_fold_str`, at Unicode 16.0.0.
  #
  # OTP and Elixir have both tables, at the Unicode version of the release
  # that runs, so their answers change with the release and not with comrak.

  data = fn file ->
    path = Path.expand("../../priv/unicode/#{file}", __DIR__)
    lines = for line <- File.stream!(path), not String.starts_with?(line, "#"), do: String.trim(line)
    {path, lines}
  end

  {punctuation_path, punctuation} = data.("punctuation.txt")
  {case_folding_path, case_folding} = data.("case_folding.txt")

  @external_resource punctuation_path
  @external_resource case_folding_path

  # `{first, last}` in ascending order.
  @punctuation for(line <- punctuation, [first, last] = String.split(line, ".."), do: {String.to_integer(first, 16), String.to_integer(last, 16)})
               |> List.to_tuple()

  @doc """
  Whether the general category of `char` is P (punctuation) or S (symbol),
  which is comrak's `is_cmark_punctuation`.
  """
  @spec punctuation?(char()) :: boolean()
  def punctuation?(char), do: punctuation?(char, 0, tuple_size(@punctuation) - 1)

  # A binary search: the inline phase asks for the characters around every
  # delimiter run, and one generated clause per range would test them in turn.
  defp punctuation?(_char, low, high) when low > high, do: false

  defp punctuation?(char, low, high) do
    middle = div(low + high, 2)

    case elem(@punctuation, middle) do
      {first, _last} when char < first -> punctuation?(char, low, middle - 1)
      {_first, last} when char > last -> punctuation?(char, middle + 1, high)
      _range -> true
    end
  end

  @doc """
  Folds the case of every character of `string`: full case folding, without normalization.
  """
  @spec case_fold(binary()) :: binary()
  def case_fold(string), do: case_fold(string, <<>>)

  defp case_fold(<<char::utf8, rest::binary>>, acc), do: case_fold(rest, <<acc::binary, fold(char)::binary>>)
  # Not reached with valid UTF-8, which is all comrak can be given.
  defp case_fold(<<byte, rest::binary>>, acc), do: case_fold(rest, <<acc::binary, byte>>)
  defp case_fold(<<>>, acc), do: acc

  for line <- case_folding, [code, folded] = String.split(line, "; ") do
    folded = for code <- String.split(folded, " "), into: "", do: <<String.to_integer(code, 16)::utf8>>

    defp fold(unquote(String.to_integer(code, 16))), do: unquote(folded)
  end

  defp fold(char), do: <<char::utf8>>
end
