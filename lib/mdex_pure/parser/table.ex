defmodule MDExPure.Parser.Table do
  @moduledoc false

  # Port of the parts of comrak 1.4.0's src/parser/table.rs that do not touch
  # the parser: how a line splits into cells, and how `\|` is handled. The
  # rules that open a table and its rows are in `MDExPure.Parser.Blocks`
  # (`try_opening_header`, `try_opening_row`).
  #
  # comrak removes the backslash of every `\|` from the content of a cell
  # before the inline phase, so that the pipe is text also inside a code span.
  # The inline phase then computes source positions on content that is shorter
  # than the source. `escaped_pipe_positions/4` records where the pipes are in
  # that content and `restore/2` moves the positions back once the inlines exist.

  alias MDExPure.Scanners
  alias MDExPure.Sourcepos

  # comrak keeps the cell count of a row in a u16.
  @max_cells 65_535

  @type alignment :: :none | :left | :center | :right

  @typedoc "A cell of a table row: where it is in the string the row was split from, and its content without the backslash of every `\\|`."
  @type cell :: %{
          start_offset: non_neg_integer(),
          end_offset: non_neg_integer(),
          internal_offset: non_neg_integer(),
          content: binary(),
          escaped_pipes: [non_neg_integer()]
        }

  @typedoc "The cells of a table row, and where the line of the row and its first byte that is not a space or a tab start."
  @type row :: %{paragraph_offset: non_neg_integer(), row_start: non_neg_integer(), cells: [cell(), ...]}

  @typedoc "The sorted positions of the pipes of a block that had a backslash, one element per pipe."
  @type positions :: tuple()

  @typep position :: MDExPure.Parser.Inlines.position()
  @typep count :: {cells :: non_neg_integer(), spoiler :: boolean()}

  @doc """
  Splits `string` into the cells of a table row, or returns `nil` when it is not one.

  `string` is a line from its first byte that is not a space, or the content
  of a paragraph. Of a paragraph only the last line is the row:
  `paragraph_offset` is where that line starts and `row_start` where its
  first byte that is not a space or a tab is.

  Each cell has `start_offset` (after the `|` in front of it), `end_offset`
  (its last byte, with trailing spaces), `internal_offset` (the spaces between
  `start_offset` and its content), `content` (without the backslash of `\\|`
  and without trailing spaces) and `escaped_pipes` (the offsets in `content`
  of the pipes that had a backslash).

  With `spoiler`, which is `extension: [spoiler: true]`, a `||` does not end a cell.
  """
  @spec row(binary(), boolean()) :: row() | nil
  def row(string, spoiler) do
    row(string, byte_size(string), Scanners.table_cell_end(string) || 0, 0, 0, [], {0, spoiler})
  end

  @spec row(binary(), non_neg_integer(), non_neg_integer(), non_neg_integer(), non_neg_integer(), [cell()], count()) :: row() | nil
  defp row(string, len, offset, paragraph_offset, row_start, cells, {count, spoiler}) when offset < len do
    cell_matched = Scanners.table_cell(rest(string, offset), spoiler) || 0
    pipe_matched = Scanners.table_cell_end(rest(string, offset + cell_matched)) || 0

    cond do
      (cell_matched > 0 or pipe_matched > 0) and count == @max_cells ->
        nil

      cell_matched > 0 or pipe_matched > 0 ->
        cell = cell(string, offset, cell_matched, row_start)
        after_cell(string, len, offset + cell_matched + pipe_matched, pipe_matched, paragraph_offset, row_start, [cell | cells], {count + 1, spoiler})

      true ->
        after_cell(string, len, offset, pipe_matched, paragraph_offset, row_start, cells, {count, spoiler})
    end
  end

  defp row(_string, _len, _offset, _paragraph_offset, _row_start, [], _count), do: nil

  defp row(_string, _len, _offset, paragraph_offset, row_start, cells, _count) do
    %{paragraph_offset: paragraph_offset, row_start: row_start, cells: Enum.reverse(cells)}
  end

  # Without a `|` after the cell the line has to end here. When the content of
  # a paragraph goes on, the row starts again on the next line.
  @spec after_cell(binary(), non_neg_integer(), non_neg_integer(), non_neg_integer(), non_neg_integer(), non_neg_integer(), [cell()], count()) ::
          row() | nil
  defp after_cell(string, len, offset, 0, paragraph_offset, row_start, cells, count) do
    row_end_offset = Scanners.table_row_end(rest(string, offset)) || 0
    offset = offset + row_end_offset

    cond do
      offset == len ->
        row(string, len, len, paragraph_offset, row_start, cells, count)

      row_end_offset == 0 ->
        nil

      true ->
        row_start = skip_spaces_and_tabs(string, offset)
        row(string, len, row_start + (Scanners.table_cell_end(rest(string, row_start)) || 0), offset, row_start, [], {0, elem(count, 1)})
    end
  end

  defp after_cell(string, len, offset, _pipe_matched, paragraph_offset, row_start, cells, count) do
    row(string, len, offset, paragraph_offset, row_start, cells, count)
  end

  @spec cell(binary(), non_neg_integer(), non_neg_integer(), non_neg_integer()) :: cell()
  defp cell(string, offset, cell_matched, row_start) do
    {content, escaped_pipes} = string |> binary_part(offset, cell_matched) |> unescape_pipes()
    start_offset = cell_start(string, offset, row_start)

    %{
      start_offset: start_offset,
      end_offset: offset + cell_matched - 1,
      internal_offset: offset - start_offset,
      content: rtrim_space_or_tab(content),
      escaped_pipes: escaped_pipes
    }
  end

  # Back over the spaces `table_cell_end` took, to the byte after the `|`.
  @spec cell_start(binary(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp cell_start(string, offset, row_start) do
    if offset > row_start and :binary.at(string, offset - 1) != ?|, do: cell_start(string, offset - 1, row_start), else: offset
  end

  @spec skip_spaces_and_tabs(binary(), non_neg_integer()) :: non_neg_integer()
  defp skip_spaces_and_tabs(string, offset) do
    if offset < byte_size(string) and :binary.at(string, offset) in [?\s, ?\t], do: skip_spaces_and_tabs(string, offset + 1), else: offset
  end

  @spec rtrim_space_or_tab(binary()) :: binary()
  defp rtrim_space_or_tab(""), do: ""

  defp rtrim_space_or_tab(content) do
    if :binary.last(content) in [?\s, ?\t], do: content |> binary_part(0, byte_size(content) - 1) |> rtrim_space_or_tab(), else: content
  end

  @doc """
  Removes the backslash of every `\\|`. A backslash takes the byte after it, so
  `\\\\|` keeps both of its backslashes.

  Returns the string and the offsets in it of the pipes that had a backslash.
  """
  @spec unescape_pipes(binary()) :: {unescaped :: binary(), escaped_pipes :: [non_neg_integer()]}
  def unescape_pipes(string) do
    case :binary.match(string, "\\|") do
      :nomatch -> {string, []}
      _found -> unescape_pipes(string, byte_size(string), 0, 0, [], 0, [])
    end
  end

  # `pos` is where the search for the next backslash starts, `offset` where the
  # bytes that are not copied yet start and `size` the bytes copied so far.
  @spec unescape_pipes(binary(), non_neg_integer(), non_neg_integer(), non_neg_integer(), iodata(), non_neg_integer(), [non_neg_integer()]) ::
          {unescaped :: binary(), escaped_pipes :: [non_neg_integer()]}
  defp unescape_pipes(string, len, pos, offset, acc, size, pipes) when pos < len do
    case :binary.match(string, "\\", scope: {pos, len - pos}) do
      {index, 1} ->
        if index + 1 < len and :binary.at(string, index + 1) == ?| do
          size = size + index - offset
          unescape_pipes(string, len, index + 2, index + 1, [acc | binary_part(string, offset, index - offset)], size, [size | pipes])
        else
          unescape_pipes(string, len, index + 2, offset, acc, size, pipes)
        end

      :nomatch ->
        unescape_pipes(string, len, len, offset, acc, size, pipes)
    end
  end

  defp unescape_pipes(string, _len, _pos, offset, acc, _size, pipes) do
    {IO.iodata_to_binary([acc | rest(string, offset)]), :lists.reverse(pipes)}
  end

  @doc """
  The alignment a cell of the delimiter row gives its column.
  """
  @spec alignment(cell()) :: alignment()
  def alignment(%{content: ""}), do: :none

  def alignment(%{content: content}) do
    case {:binary.first(content), :binary.last(content)} do
      {?:, ?:} -> :center
      {?:, _right} -> :left
      {_left, ?:} -> :right
      _neither -> :none
    end
  end

  @doc """
  The `{line, column}` the inline phase gives each pipe of `escaped_pipes`,
  which holds offsets into `content`. `offsets` is a tuple with the bytes
  taken from the start of each line of the block.
  """
  @spec escaped_pipe_positions(binary(), [non_neg_integer()], pos_integer(), MDExPure.Parser.Inlines.line_offsets()) :: [position()]
  def escaped_pipe_positions(_content, [], _start_line, _offsets), do: []

  def escaped_pipe_positions(content, escaped_pipes, start_line, offsets) do
    {positions, _state} =
      Enum.map_reduce(escaped_pipes, {0, 0, 0}, fn index, {scanned, newlines, since_newline} ->
        {newlines, since_newline} =
          case count_newlines(binary_part(content, scanned, index - scanned)) do
            {0, since} -> {newlines, since_newline + since}
            {more_newlines, since} -> {newlines + more_newlines, since}
          end

        {{start_line + newlines, elem(offsets, newlines) + since_newline + 1}, {index, newlines, since_newline}}
      end)

    positions
  end

  @doc """
  The number of line endings in `input` and the number of bytes after the last one.
  """
  @spec count_newlines(binary()) :: {newlines :: non_neg_integer(), since_newline :: non_neg_integer()}
  def count_newlines(input) do
    case :binary.matches(input, ["\r\n", "\r", "\n"]) do
      [] ->
        {0, byte_size(input)}

      matches ->
        {pos, size} = List.last(matches)
        {length(matches), byte_size(input) - pos - size}
    end
  end

  @doc """
  comrak's `EscapedPipes::restore`: moves the source positions of the inlines
  of a block right by the backslashes in front of them on their line.

  comrak also splits a text node in front of each pipe that had a backslash,
  for the passes that run on text afterwards (email autolinks and task list
  markers), and `postprocess_text_nodes` joins the pieces again.

  `positions` is what `escaped_pipe_positions/4` returned, which is sorted.
  """
  @spec restore([MDExPure.ast_node()], [position()]) :: [MDExPure.ast_node()]
  def restore(nodes, []), do: nodes
  def restore(nodes, positions), do: restore_nodes(nodes, List.to_tuple(positions))

  @doc """
  What `EscapedPipes::restore` makes of the texts that `postprocess_text_nodes`
  then joins, as the `{sourcepos, bytes}` of each: a text is split in front of
  each pipe that had a backslash.
  """
  @spec restore_items([MDExPure.Parser.Spx.item()], positions()) :: [MDExPure.Parser.Spx.item()]
  def restore_items(items, {}), do: items
  def restore_items(items, positions), do: Enum.flat_map(items, &restore_item(&1, positions))

  @spec restore_item(MDExPure.Parser.Spx.item(), positions()) :: [MDExPure.Parser.Spx.item(), ...]
  defp restore_item({%Sourcepos{start: {line, start_column} = start, end: {line, end_column} = stop}, size}, positions)
       when size == end_column - start_column + 1 do
    from = partition_point(positions, &(&1 <= start))
    to = partition_point(positions, &(&1 <= stop))
    escaped = for index <- from..(to - 1)//1, do: elem(positions, index)
    stops = for({line, column} <- escaped, do: {line, column - 1}) ++ [stop]

    for {{_, first} = start, {_, last} = stop} <- Enum.zip([start | escaped], stops) do
      {%Sourcepos{start: restore_position(positions, start), end: restore_position(positions, stop)}, last - first + 1}
    end
  end

  defp restore_item({%Sourcepos{start: start, end: stop}, size}, positions),
    do: [{%Sourcepos{start: restore_position(positions, start), end: restore_position(positions, stop)}, size}]

  @spec restore_nodes([MDExPure.ast_node()], positions()) :: [MDExPure.ast_node()]
  defp restore_nodes(nodes, positions), do: Enum.map(nodes, &restore_node(&1, positions))

  @doc """
  `restore/2` for one node, with the positions as a tuple. A `{:restored, node}`
  is a node the inline phase has moved already.
  """
  @spec restore_node(MDExPure.ast_node() | {:restored, MDExPure.ast_node()}, positions()) :: MDExPure.ast_node()
  def restore_node(node, {}), do: node
  def restore_node({:restored, node}, _positions), do: node

  def restore_node(%{sourcepos: %Sourcepos{start: start, end: stop}} = node, positions) do
    node = %{node | sourcepos: %Sourcepos{start: restore_position(positions, start), end: restore_position(positions, stop)}}

    case node do
      %{nodes: nodes} -> %{node | nodes: restore_nodes(nodes, positions)}
      _leaf -> node
    end
  end

  @doc """
  `restore/2` for one `{line, column}`, with the positions as a tuple: it moves
  by the pipes in front of it on its line, and once more when it is on a pipe.
  """
  @spec restore_position(positions(), position()) :: position()
  def restore_position({}, position), do: position

  def restore_position(positions, {line, column} = position) do
    before = partition_point(positions, &(&1 < position))
    on_earlier_lines = partition_point(positions, fn {escaped_line, _column} -> escaped_line < line end)
    at_pipe = before < tuple_size(positions) and elem(positions, before) == position
    {line, column + before - on_earlier_lines + if(at_pipe, do: 1, else: 0)}
  end

  @doc """
  comrak's `EscapedPipes::restore_block_start`, for the start of a block:
  it moves by the pipes in front of it on its line, also when it is on a pipe.
  """
  @spec restore_block_start(positions(), position()) :: position()
  def restore_block_start({}, position), do: position

  def restore_block_start(positions, {line, column} = position) do
    before = partition_point(positions, &(&1 < position))
    on_earlier_lines = partition_point(positions, fn {escaped_line, _column} -> escaped_line < line end)
    {line, column + before - on_earlier_lines}
  end

  # Rust's `partition_point`: how many elements at the start of the sorted
  # tuple `predicate` holds for, by binary search.
  @spec partition_point(positions(), (position() -> boolean())) :: non_neg_integer()
  defp partition_point(tuple, predicate), do: partition_point(tuple, predicate, 0, tuple_size(tuple))

  @spec partition_point(positions(), (position() -> boolean()), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp partition_point(_tuple, _predicate, low, high) when low >= high, do: low

  defp partition_point(tuple, predicate, low, high) do
    middle = div(low + high, 2)

    if predicate.(elem(tuple, middle)),
      do: partition_point(tuple, predicate, middle + 1, high),
      else: partition_point(tuple, predicate, low, middle)
  end

  @spec rest(binary(), non_neg_integer()) :: binary()
  defp rest(binary, pos) when pos >= byte_size(binary), do: ""
  defp rest(binary, pos), do: binary_part(binary, pos, byte_size(binary) - pos)
end
