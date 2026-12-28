defmodule MDExPure.Strings do
  @moduledoc false

  alias MDExPure.Entity
  alias MDExPure.Unicode

  defguard isspace(byte) when byte === ?\s or byte === ?\t or byte === ?\n or byte === ?\r
  defguard ispunct(byte) when byte in 0x21..0x2F or byte in 0x3A..0x40 or byte in 0x5B..0x60 or byte in 0x7B..0x7E
  defguard isdigit(byte) when byte in ?0..?9
  defguard isalpha(byte) when byte in ?A..?Z or byte in ?a..?z
  defguard isalnum(byte) when isdigit(byte) or isalpha(byte)

  defguard is_whitespace(char)
           when char in 0x09..0x0D or char === 0x20 or char === 0x85 or char === 0xA0 or char === 0x1680 or char in 0x2000..0x200A or
                  char === 0x2028 or char === 0x2029 or char === 0x202F or char === 0x205F or char === 0x3000

  @doc """
  Removes the backslash in front of every ASCII punctuation character.
  """
  @spec unescape(binary()) :: binary()
  def unescape(s) do
    case :binary.match(s, "\\") do
      :nomatch -> s
      {start, 1} -> unescape(binary_part(s, start, byte_size(s) - start), binary_part(s, 0, start))
    end
  end

  @spec unescape(binary(), binary()) :: binary()
  defp unescape(<<?\\, byte, rest::binary>>, acc) when ispunct(byte), do: unescape(rest, <<acc::binary, byte>>)
  defp unescape(<<byte, rest::binary>>, acc), do: unescape(rest, <<acc::binary, byte>>)
  defp unescape(<<>>, acc), do: acc

  @spec clean_autolink(binary(), :uri | :email) :: binary()
  def clean_autolink(url, kind) do
    case {trim_slice(url), kind} do
      {"", _kind} -> ""
      {url, :email} -> "mailto:" <> Entity.unescape_html(url)
      {url, :uri} -> Entity.unescape_html(url)
    end
  end

  @doc """
  The text of a code span: line endings become spaces, and one space is removed
  from each end when both ends have one and the text is not only spaces.
  """
  @spec normalize_code(binary()) :: binary()
  def normalize_code(v) do
    case :binary.split(v, "\n", [:global]) do
      [_line] -> strip_code(v)
      [line | lines] -> [line | spaced(lines)] |> IO.iodata_to_binary() |> strip_code()
    end
  end

  @spec spaced([binary()]) :: [binary() | byte()]
  defp spaced([line | lines]), do: [?\s, line | spaced(lines)]
  defp spaced([]), do: []

  @spec strip_code(binary()) :: binary()
  defp strip_code(<<?\s, _rest::binary>> = v) when byte_size(v) >= 2 do
    if :binary.last(v) == ?\s and not only_spaces?(v), do: binary_part(v, 1, byte_size(v) - 2), else: v
  end

  defp strip_code(v), do: v

  @spec only_spaces?(binary()) :: boolean()
  defp only_spaces?(<<?\s, rest::binary>>), do: only_spaces?(rest)
  defp only_spaces?(rest), do: rest == <<>>

  @spec ltrim_slice(binary()) :: binary()
  def ltrim_slice(<<byte, rest::binary>>) when isspace(byte), do: ltrim_slice(rest)
  def ltrim_slice(s), do: s

  @doc """
  Removes trailing spaces, tabs and line endings. comrak's `rtrim`, `rtrim_slice` and `rtrim_cow`.
  """
  @spec rtrim_slice(binary()) :: binary()
  def rtrim_slice(s), do: rtrim_slice(s, byte_size(s))

  @spec rtrim_slice(binary(), non_neg_integer()) :: binary()
  defp rtrim_slice(_s, 0), do: <<>>

  defp rtrim_slice(s, size) do
    case :binary.at(s, size - 1) do
      byte when isspace(byte) -> rtrim_slice(s, size - 1)
      _ -> binary_part(s, 0, size)
    end
  end

  @spec trim_slice(binary()) :: binary()
  def trim_slice(s), do: s |> ltrim_slice() |> rtrim_slice()

  @spec ltrim_space_or_tab(binary()) :: binary()
  def ltrim_space_or_tab(<<byte, rest::binary>>) when byte in [?\s, ?\t], do: ltrim_space_or_tab(rest)
  def ltrim_space_or_tab(s), do: s

  @spec rtrim_space_or_tab(binary()) :: binary()
  def rtrim_space_or_tab(""), do: ""

  def rtrim_space_or_tab(s) do
    if :binary.last(s) in [?\s, ?\t], do: s |> binary_part(0, byte_size(s) - 1) |> rtrim_space_or_tab(), else: s
  end

  @doc """
  Whether `s` is only spaces, tabs and line endings.
  """
  @spec blank?(binary()) :: boolean()
  def blank?(<<byte, rest::binary>>) when isspace(byte), do: blank?(rest)
  def blank?(s), do: s == <<>>

  @doc """
  Whether the first line of `s` is only spaces and tabs.
  """
  @spec blank_to_line_end?(binary()) :: boolean()
  def blank_to_line_end?(s) do
    case ltrim_space_or_tab(s) do
      <<byte, _rest::binary>> -> byte in [?\n, ?\r]
      <<>> -> true
    end
  end

  @spec clean_url(binary()) :: binary()
  def clean_url(url) do
    case trim_slice(url) do
      "" -> ""
      url -> url |> Entity.unescape_html() |> unescape()
    end
  end

  @spec clean_title(binary()) :: binary()
  def clean_title(<<>>), do: <<>>
  def clean_title(title), do: title |> unquote_title() |> Entity.unescape_html() |> unescape()

  @spec unquote_title(binary()) :: binary()
  def unquote_title(<<open, _rest::binary>> = title) when byte_size(title) >= 2 do
    case {open, :binary.last(title)} do
      {?', ?'} -> binary_part(title, 1, byte_size(title) - 2)
      {?(, ?)} -> binary_part(title, 1, byte_size(title) - 2)
      {?", ?"} -> binary_part(title, 1, byte_size(title) - 2)
      _ -> title
    end
  end

  def unquote_title(title), do: title

  @doc """
  The key of a link label in the reference map: trimmed, each run of whitespace
  collapsed to one space and, with `:fold`, case folded.
  """
  @spec normalize_label(binary(), :fold | :preserve) :: binary()
  def normalize_label(i, casing \\ :fold) do
    v = i |> trim_slice() |> collapse_whitespace(<<>>, false)

    case casing do
      :fold -> Unicode.case_fold(v)
      :preserve -> v
    end
  end

  @spec collapse_whitespace(binary(), binary(), boolean()) :: binary()
  defp collapse_whitespace(<<char::utf8, rest::binary>>, acc, last_was_whitespace) when is_whitespace(char) do
    if last_was_whitespace, do: collapse_whitespace(rest, acc, true), else: collapse_whitespace(rest, <<acc::binary, ?\s>>, true)
  end

  defp collapse_whitespace(<<byte, rest::binary>>, acc, _last_was_whitespace), do: collapse_whitespace(rest, <<acc::binary, byte>>, false)
  defp collapse_whitespace(<<>>, acc, _last_was_whitespace), do: acc
end
