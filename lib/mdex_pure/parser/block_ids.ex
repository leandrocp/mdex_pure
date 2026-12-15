defmodule MDExPure.Parser.BlockIds do
  @moduledoc false

  import MDExPure.Strings, only: [is_whitespace: 1]

  @typedoc "A byte offset into a binary."
  @type offset :: non_neg_integer()

  @typedoc """
  comrak's `TrailingMarker`: the name after the caret, the line of the content
  the marker is on, counted from 0, the column of the caret in that line,
  counted from 1, and the offset of the caret in the content.
  """
  @type marker :: %{name: binary(), line: non_neg_integer(), column: pos_integer(), caret: offset()}

  defguardp is_id_byte(byte) when byte in ?0..?9 or byte in ?a..?z or byte in ?A..?Z or byte === ?-

  @doc """
  comrak's `ends_with_whitespace` in `parser/block_ids.rs`: whether a space or
  a tab is the last byte of `content` once the line feeds at its end are left
  out. Such content has no marker.
  """
  @spec ends_with_whitespace?(binary()) :: boolean()
  def ends_with_whitespace?(content), do: blank_before?(content, byte_size(content))

  @spec blank_before?(binary(), offset()) :: boolean()
  defp blank_before?(_content, 0), do: false

  defp blank_before?(content, size) do
    case :binary.at(content, size - 1) do
      ?\n -> blank_before?(content, size - 1)
      byte -> byte == ?\s or byte == ?\t
    end
  end

  @doc """
  comrak's `take_trailing_marker`: the `^name` that ends `content`, or `nil`.
  The name is one or more ASCII letters, digits and `-`, and the caret follows
  a whitespace character or U+FEFF of its own line.

  The content that is left is `content` up to the caret.
  """
  @spec trailing_marker(binary()) :: marker() | nil
  def trailing_marker(content) do
    stop = byte_size(content)
    name_start = name_start(content, stop)

    with true <- name_start > 0 and name_start < stop,
         caret = name_start - 1,
         true <- :binary.at(content, caret) == ?^,
         start = line_start(content, caret),
         true <- caret > start,
         true <- whitespace_before?(content, caret) do
      %{name: binary_part(content, name_start, stop - name_start), line: line_feeds(content, start, 0), column: caret - start + 1, caret: caret}
    else
      false -> nil
    end
  end

  @doc """
  The offset of the first of the identifier bytes that end at `pos`, which is
  `pos` when the byte before it is not one.
  """
  @spec name_start(binary(), offset()) :: offset()
  def name_start(_content, 0), do: 0

  def name_start(content, pos) do
    case :binary.at(content, pos - 1) do
      byte when is_id_byte(byte) -> name_start(content, pos - 1)
      _ -> pos
    end
  end

  @spec line_start(binary(), offset()) :: offset()
  defp line_start(_content, 0), do: 0
  defp line_start(content, pos), do: if(:binary.at(content, pos - 1) == ?\n, do: pos, else: line_start(content, pos - 1))

  @spec line_feeds(binary(), offset(), non_neg_integer()) :: non_neg_integer()
  defp line_feeds(_content, 0, count), do: count
  defp line_feeds(content, pos, count), do: line_feeds(content, pos - 1, if(:binary.at(content, pos - 1) == ?\n, do: count + 1, else: count))

  @spec whitespace_before?(binary(), offset()) :: boolean()
  defp whitespace_before?(content, pos) do
    start = char_start(content, pos - 1)

    case binary_part(content, start, pos - start) do
      <<char::utf8>> -> is_whitespace(char) or char == 0xFEFF
      _ -> false
    end
  end

  @spec char_start(binary(), offset()) :: offset()
  defp char_start(_content, 0), do: 0
  defp char_start(content, pos), do: if(Bitwise.band(:binary.at(content, pos), 0xC0) == 0x80, do: char_start(content, pos - 1), else: pos)
end
