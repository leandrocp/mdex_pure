defmodule MDExPure.Parser.Wikilink do
  @moduledoc false

  import MDExPure.Strings, only: [ispunct: 1]

  alias MDExPure.Strings

  @max_link_label_length 1000

  @typedoc "A byte offset into the input of an inline parse."
  @type offset :: non_neg_integer()

  @typedoc "The bytes of the input from the first offset up to, and without, the second."
  @type range :: {start :: offset(), stop :: offset()}

  @typedoc "Which part of `[[left|right]]` is the destination: `:url_first` the left one, `:title_first` the right one."
  @type mode :: :url_first | :title_first

  @doc """
  comrak's `wikilink_url_link_label`: the parts of the wikilink whose second
  `[` is at `pos`, as `{url, label, stop}`, or `nil`. `url` and `label` are
  `{start, stop}` byte ranges of `input`, and `stop` is the offset after `]]`.

  `mode` is `:url_first` for `[[url|label]]` and `:title_first` for `[[label|url]]`.
  """
  @spec url_link_label(binary(), offset(), mode()) :: {url :: range(), label :: range(), stop :: offset()} | nil
  def url_link_label(input, pos, mode) do
    case input do
      <<_::binary-size(^pos), ?[, _::binary>> -> left(input, pos, component(input, pos), mode)
      _ -> nil
    end
  end

  @spec left(binary(), offset(), offset() | nil, mode()) :: {range(), range(), offset()} | nil
  defp left(_input, _pos, nil, _mode), do: nil

  defp left(input, pos, left_end, mode) do
    left = trimmed_range(input, pos + 1, left_end)

    case input do
      <<_::binary-size(^left_end), "]]", _::binary>> -> {left, left, left_end + 2}
      <<_::binary-size(^left_end), ?|, _::binary>> -> right(input, left, component(input, left_end), left_end, mode)
      _ -> nil
    end
  end

  @spec right(binary(), range(), offset() | nil, offset(), mode()) :: {range(), range(), offset()} | nil
  defp right(_input, _left, nil, _right_start, _mode), do: nil

  defp right(input, left, right_end, right_start, mode) do
    right = trimmed_range(input, right_start + 1, right_end)

    case input do
      <<_::binary-size(^right_end), "]]", _::binary>> when mode == :title_first -> {right, left, right_end + 2}
      <<_::binary-size(^right_end), "]]", _::binary>> -> {left, right, right_end + 2}
      _ -> nil
    end
  end

  @doc """
  comrak's `wikilink_component`: the offset where the wikilink part that
  starts after the `[` or `|` at `pos` ends, which is the next `[`, `]` or `|`
  that has no backslash, or the end of `input`. `nil` when `pos` is at neither
  byte or the part is longer than 1,000 bytes.
  """
  @spec component(binary(), offset()) :: offset() | nil
  def component(input, pos) do
    case input do
      <<_::binary-size(^pos), byte, rest::binary>> when byte == ?[ or byte == ?| -> component_end(rest, pos + 1, 0)
      _ -> nil
    end
  end

  @spec component_end(binary(), offset(), non_neg_integer()) :: offset() | nil
  defp component_end(<<byte, _::binary>>, pos, length) when length <= @max_link_label_length and (byte == ?[ or byte == ?] or byte == ?|), do: pos

  defp component_end(<<?\\, byte, rest::binary>>, pos, length) when length <= @max_link_label_length and ispunct(byte),
    do: component_end(rest, pos + 2, length + 2)

  defp component_end(<<_byte, rest::binary>>, pos, length) when length <= @max_link_label_length, do: component_end(rest, pos + 1, length + 1)
  defp component_end(<<>>, pos, length) when length <= @max_link_label_length, do: pos
  defp component_end(_rest, _pos, _length), do: nil

  @doc """
  comrak's `trimmed_range`: the bytes `start` to `stop` of `input` without the
  spaces, tabs and line endings at both ends, as `{start, stop}`.
  """
  @spec trimmed_range(binary(), offset(), offset()) :: range()
  def trimmed_range(input, start, stop) do
    slice = binary_part(input, start, stop - start)
    trimmed_start = start + byte_size(slice) - byte_size(Strings.ltrim_slice(slice))
    {trimmed_start, trimmed_start + byte_size(Strings.trim_slice(slice))}
  end
end
