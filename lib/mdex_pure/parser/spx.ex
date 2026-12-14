defmodule MDExPure.Parser.Spx do
  @moduledoc false

  alias MDExPure.Sourcepos

  @typedoc "A text that was joined into a longer one: where it is in the document and how many bytes it has."
  @type item :: {Sourcepos.t(), size :: non_neg_integer()}

  @doc """
  comrak's `Spx::consume`: takes `count` bytes from the front of `items`, a
  `{sourcepos, bytes}` per text that was joined. Returns the column of the
  last byte taken and the items that are left.
  """
  @spec consume([item(), ...], non_neg_integer()) :: {column :: integer(), [item()]}
  def consume([{%Sourcepos{start: {line, start_column}, end: {_, end_column} = stop}, size} | items], count) do
    cond do
      count > size -> consume(items, count - size)
      count == size -> {end_column, items}
      true -> {start_column + count - 1, [{%Sourcepos{start: {line, start_column + count}, end: stop}, size - count} | items]}
    end
  end

  @doc """
  Drops the items that end at or before the byte offset `start`, where `pos` is the offset of the first item.
  """
  @spec skip([item()], non_neg_integer(), non_neg_integer()) :: {[item()], non_neg_integer()}
  def skip([{_sourcepos, size} | items], pos, start) when pos + size <= start, do: skip(items, pos + size, start)
  def skip(items, pos, _start), do: {items, pos}

  @doc """
  comrak's `LiteralCursor::is_literal_at`: whether every item up to the byte
  offset `stop` takes as many columns of one line as it has bytes.
  """
  @spec literal?([item()], non_neg_integer(), non_neg_integer()) :: boolean()
  def literal?(_items, pos, stop) when pos >= stop, do: true

  def literal?([{%Sourcepos{start: {line, start_column}, end: {line, end_column}}, size} | items], pos, stop)
      when end_column - start_column + 1 == size,
      do: literal?(items, pos + size, stop)

  def literal?([_item | _items], _pos, _stop), do: false
end
