defmodule MDExPure.Parser.Callouts do
  @moduledoc false

  import MDExPure.Strings, only: [is_whitespace: 1]

  alias MDExPure.Unicode

  @typedoc "Whether a callout can be folded, and how it starts: `:expanded` for `+`, `:collapsed` for `-`."
  @type fold :: :none | :expanded | :collapsed

  @typedoc """
  A callout header. `raw_type` is the text between `[!` and the first `|` or
  `]`, `metadata` the text between that `|` and the `]`, and `title_start` the
  byte offset in the input after the one whitespace character that follows the
  marker, which is the size of the input when nothing follows the marker.
  """
  @type header :: %{raw_type: binary(), metadata: binary() | nil, fold: fold(), title_start: non_neg_integer()}

  @doc """
  comrak's `parse_callout_header`: the header in `input`, or `nil`.

  `input` is the first line of a block quote after its `>` and at most one
  space, without its line ending.
  """
  @spec header(binary()) :: header() | nil
  def header(<<"[!", rest::binary>> = input) do
    case :binary.match(rest, "]") do
      {close, 1} when close > 0 ->
        {fold, after_fold} = fold(binary_part(rest, close + 1, byte_size(rest) - close - 1))

        case after_separator(after_fold) do
          nil ->
            nil

          left ->
            {raw_type, metadata} = split_metadata(binary_part(rest, 0, close))
            %{raw_type: raw_type, metadata: metadata, fold: fold, title_start: byte_size(input) - left}
        end

      _ ->
        nil
    end
  end

  def header(_input), do: nil

  @spec fold(binary()) :: {fold(), binary()}
  defp fold(<<?+, rest::binary>>), do: {:expanded, rest}
  defp fold(<<?-, rest::binary>>), do: {:collapsed, rest}
  defp fold(rest), do: {:none, rest}

  @spec after_separator(binary()) :: non_neg_integer() | nil
  defp after_separator(<<>>), do: 0
  defp after_separator(<<char::utf8, rest::binary>>) when is_whitespace(char), do: byte_size(rest)
  defp after_separator(_rest), do: nil

  @spec split_metadata(binary()) :: {raw_type :: binary(), metadata :: binary() | nil}
  defp split_metadata(payload) do
    case :binary.split(payload, "|") do
      [raw_type, metadata] -> {raw_type, metadata}
      [raw_type] -> {raw_type, nil}
    end
  end

  @doc """
  comrak's `normalize_callout_type`: `raw_type` in lowercase, without the
  whitespace around it, and with a `-` for each run of whitespace inside it.
  Whitespace is Rust's `char::is_whitespace`.
  """
  @spec normalize_type(binary()) :: binary()
  def normalize_type(raw_type), do: raw_type |> Unicode.lowercase() |> join_words(<<>>, false)

  @spec join_words(binary(), binary(), boolean()) :: binary()
  defp join_words(<<char::utf8, rest::binary>>, acc, _after_whitespace) when is_whitespace(char), do: join_words(rest, acc, acc != <<>>)
  defp join_words(<<char::utf8, rest::binary>>, acc, true), do: join_words(rest, <<acc::binary, ?-, char::utf8>>, false)
  defp join_words(<<byte, rest::binary>>, acc, true), do: join_words(rest, <<acc::binary, ?-, byte>>, false)
  defp join_words(<<byte, rest::binary>>, acc, false), do: join_words(rest, <<acc::binary, byte>>, false)
  defp join_words(<<>>, acc, _after_whitespace), do: acc

  @doc """
  comrak's `NodeCallout::default_title`: the title of a callout that has none
  of its own, which is its type with a space for each `-`, in lowercase, with
  its first character in uppercase when that character is below U+10000.
  """
  @spec default_title(binary()) :: binary()
  def default_title(callout_type) do
    lower = callout_type |> :binary.split("-", [:global]) |> spaced() |> IO.iodata_to_binary() |> Unicode.lowercase()

    case lower do
      <<first::utf8, rest::binary>> when first < 0x10000 -> <<Unicode.uppercase_char(first)::binary, rest::binary>>
      _ -> lower
    end
  end

  @spec spaced([binary(), ...]) :: iolist()
  defp spaced([part]), do: [part]
  defp spaced([part | parts]), do: [part, ?\s | spaced(parts)]
end
