defmodule MDExPure.Unicode do
  @moduledoc false

  data = fn file ->
    path = Path.expand("../../priv/unicode/#{file}", __DIR__)
    lines = for line <- File.stream!(path), not String.starts_with?(line, "#"), do: String.trim(line)
    {path, lines}
  end

  ranges = fn lines ->
    for(line <- lines, [first, last] = String.split(line, ".."), do: {String.to_integer(first, 16), String.to_integer(last, 16)}) |> List.to_tuple()
  end

  {punctuation_path, punctuation} = data.("punctuation.txt")
  {anchor_path, anchor} = data.("anchor.txt")
  {case_folding_path, case_folding} = data.("case_folding.txt")
  {lowercase_path, lowercase} = data.("lowercase.txt")
  {uppercase_path, uppercase} = data.("uppercase.txt")
  {cased_path, cased} = data.("cased.txt")
  {case_ignorable_path, case_ignorable} = data.("case_ignorable.txt")
  {width_path, width} = data.("width.txt")

  @external_resource punctuation_path
  @external_resource anchor_path
  @external_resource case_folding_path
  @external_resource lowercase_path
  @external_resource uppercase_path
  @external_resource cased_path
  @external_resource case_ignorable_path
  @external_resource width_path

  @punctuation ranges.(punctuation)
  @anchor ranges.(anchor)
  @cased ranges.(cased)
  @case_ignorable ranges.(case_ignorable)

  @width (for line <- width, [range, columns] = String.split(line, "; "), [first, last] = String.split(range, "..") do
            {String.to_integer(first, 16), String.to_integer(last, 16), String.to_integer(columns)}
          end)
         |> List.to_tuple()

  @doc """
  Whether the general category of `char` is P (punctuation) or S (symbol),
  which is comrak's `is_cmark_punctuation`.
  """
  @spec punctuation?(char()) :: boolean()
  def punctuation?(char), do: in_ranges?(char, @punctuation, 0, tuple_size(@punctuation) - 1)

  @doc """
  Whether the general category of `char` is L (letter), M (mark), N (number) or
  Pc (connector punctuation), which are the characters comrak's `Anchorizer` keeps.
  """
  @spec anchor?(char()) :: boolean()
  def anchor?(char), do: in_ranges?(char, @anchor, 0, tuple_size(@anchor) - 1)

  @doc """
  The columns `char` takes in a terminal, as `UnicodeWidthChar::width` of the
  unicode-width crate counts them, with 0 for a control character.
  """
  @spec width(char()) :: 0..3
  def width(char) when char >= 0x20 and char < 0x7F, do: 1
  def width(char), do: width(char, 0, tuple_size(@width) - 1)

  @spec width(char(), non_neg_integer(), integer()) :: 0..3
  defp width(_char, low, high) when low > high, do: 1

  defp width(char, low, high) do
    middle = div(low + high, 2)

    case elem(@width, middle) do
      {first, _last, _columns} when char < first -> width(char, low, middle - 1)
      {_first, last, _columns} when char > last -> width(char, middle + 1, high)
      {_first, _last, columns} -> columns
    end
  end

  @typep ranges :: tuple()

  @spec in_ranges?(char(), ranges(), non_neg_integer(), integer()) :: boolean()
  defp in_ranges?(_char, _ranges, low, high) when low > high, do: false

  defp in_ranges?(char, ranges, low, high) do
    middle = div(low + high, 2)

    case elem(ranges, middle) do
      {first, _last} when char < first -> in_ranges?(char, ranges, low, middle - 1)
      {_first, last} when char > last -> in_ranges?(char, ranges, middle + 1, high)
      _range -> true
    end
  end

  @doc """
  Lowercases `string` as Rust's `str::to_lowercase` does: the full lowercase
  mapping of every character, where `Σ` becomes `ς` at the end of a word.
  """
  @spec lowercase(binary()) :: binary()
  def lowercase(string), do: lowercase(string, <<>>, false)

  @spec lowercase(binary(), binary(), boolean()) :: binary()
  defp lowercase(<<0x03A3::utf8, rest::binary>>, acc, after_cased) do
    sigma = if after_cased and not before_cased?(rest), do: 0x03C2, else: 0x03C3
    lowercase(rest, <<acc::binary, sigma::utf8>>, true)
  end

  defp lowercase(<<char::utf8, rest::binary>>, acc, after_cased) do
    after_cased = if case_ignorable?(char), do: after_cased, else: cased?(char)
    lowercase(rest, <<acc::binary, lower(char)::binary>>, after_cased)
  end

  defp lowercase(<<byte, rest::binary>>, acc, _after_cased), do: lowercase(rest, <<acc::binary, byte>>, false)
  defp lowercase(<<>>, acc, _after_cased), do: acc

  @spec before_cased?(binary()) :: boolean()
  defp before_cased?(<<char::utf8, rest::binary>>) do
    if case_ignorable?(char), do: before_cased?(rest), else: cased?(char)
  end

  defp before_cased?(_rest), do: false

  @spec cased?(char()) :: boolean()
  defp cased?(char), do: in_ranges?(char, @cased, 0, tuple_size(@cased) - 1)

  @spec case_ignorable?(char()) :: boolean()
  defp case_ignorable?(char), do: in_ranges?(char, @case_ignorable, 0, tuple_size(@case_ignorable) - 1)

  @spec lower(char()) :: binary()

  for line <- lowercase, [code, lower] = String.split(line, "; ") do
    lower = for code <- String.split(lower, " "), into: "", do: <<String.to_integer(code, 16)::utf8>>

    defp lower(unquote(String.to_integer(code, 16))), do: unquote(lower)
  end

  defp lower(char), do: <<char::utf8>>

  @doc """
  Rust's `char::to_uppercase`: the uppercase mapping of one character, which
  can be up to three characters.
  """
  @spec uppercase_char(char()) :: binary()

  for line <- uppercase, [code, upper] = String.split(line, "; ") do
    upper = for code <- String.split(upper, " "), into: "", do: <<String.to_integer(code, 16)::utf8>>

    def uppercase_char(unquote(String.to_integer(code, 16))), do: unquote(upper)
  end

  def uppercase_char(char), do: <<char::utf8>>

  @doc """
  Folds the case of every character of `string`: full case folding, without normalization.
  """
  @spec case_fold(binary()) :: binary()
  def case_fold(string), do: case_fold(string, <<>>)

  @spec case_fold(binary(), binary()) :: binary()
  defp case_fold(<<char::utf8, rest::binary>>, acc), do: case_fold(rest, <<acc::binary, fold(char)::binary>>)
  # Not reached with valid UTF-8, which is all comrak can be given.
  defp case_fold(<<byte, rest::binary>>, acc), do: case_fold(rest, <<acc::binary, byte>>)
  defp case_fold(<<>>, acc), do: acc

  @spec fold(char()) :: binary()

  for line <- case_folding, [code, folded] = String.split(line, "; ") do
    folded = for code <- String.split(folded, " "), into: "", do: <<String.to_integer(code, 16)::utf8>>

    defp fold(unquote(String.to_integer(code, 16))), do: unquote(folded)
  end

  defp fold(char), do: <<char::utf8>>
end
