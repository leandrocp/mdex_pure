defmodule MDExPure.Parser.InlineFootnotes do
  @moduledoc false

  @typedoc "A byte offset into a binary."
  @type offset :: non_neg_integer()

  @typedoc "A `[` and the `]` that closes it, as offsets."
  @type pair :: {opener :: offset(), closer :: offset()}

  @doc """
  comrak's `match_brackets` in `parser/inlines.rs`: every `[` of `input` that
  has a `]`, with that `]`. A `]` closes the last `[` that is still open, and
  the byte after a backslash is neither.

  The pairs come in the order of their closers, last first.
  """
  @spec bracket_pairs(binary()) :: [pair()]
  def bracket_pairs(input), do: bracket_pairs(input, 0, [], [])

  @spec bracket_pairs(binary(), offset(), [offset()], [pair()]) :: [pair()]
  defp bracket_pairs(<<?[, rest::binary>>, pos, openers, pairs), do: bracket_pairs(rest, pos + 1, [pos | openers], pairs)

  defp bracket_pairs(<<?], rest::binary>>, pos, [opener | openers], pairs),
    do: bracket_pairs(rest, pos + 1, openers, [{opener, pos} | pairs])

  defp bracket_pairs(<<?\\, _escaped, rest::binary>>, pos, openers, pairs), do: bracket_pairs(rest, pos + 2, openers, pairs)
  defp bracket_pairs(<<_byte, rest::binary>>, pos, openers, pairs), do: bracket_pairs(rest, pos + 1, openers, pairs)
  defp bracket_pairs(<<>>, _pos, _openers, pairs), do: pairs
end
