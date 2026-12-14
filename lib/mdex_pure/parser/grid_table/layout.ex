defmodule MDExPure.Parser.GridTable.Layout do
  @moduledoc false

  # comrak's src/parser/grid_table/layout.rs, with its function names. The
  # lines of a grid table become a grid of slots, one per display column, and
  # the cells are the rectangles that `+`, `-` and `|` borders close.

  alias MDExPure.Unicode

  @tab_stop 4

  @doc """
  The columns and rows of the grid table drawn by `lines`, each `{text, column}`
  with the display column the text starts at, or `nil` when they draw none.

  A cell has its first slot `left` and one `{start, stop}` byte range per
  content line, in the text of that line.
  """
  def layout(lines) do
    with %{} = grid <- grid(lines),
         [_ | _] = rects <- trace(grid) do
      build(grid, lines, rects)
    else
      _ -> nil
    end
  end

  @doc """
  comrak's `is_rule`: whether `text` is `+`, then segments of `fill` bytes that
  each end in `+` and may start and end with a `:`.
  """
  def rule?(<<?+, rest::binary>>, fill), do: segments?(rest, fill)
  def rule?(_text, _fill), do: false

  defp segments?(<<>>, _fill), do: true

  defp segments?(rest, fill) do
    case :binary.match(rest, "+") do
      :nomatch -> false
      {plus, 1} -> segment?(rest, plus, fill) and segments?(binary_part(rest, plus + 1, byte_size(rest) - plus - 1), fill)
    end
  end

  defp segment?(text, stop, fill) do
    start = if stop > 0 and :binary.at(text, 0) == ?:, do: 1, else: 0
    stop = if stop > start and :binary.at(text, stop - 1) == ?:, do: stop - 1, else: stop
    start < stop and filled?(text, start, stop, fill)
  end

  defp filled?(_text, pos, stop, _fill) when pos >= stop, do: true

  defp filled?(text, pos, stop, fill) do
    case text do
      <<_::binary-size(pos), ^fill, _::binary>> -> filled?(text, pos + 1, stop, fill)
      _ -> false
    end
  end

  @doc """
  `text` without the spaces and tabs at its end.
  """
  def trim_end(text), do: trim_end(text, byte_size(text))

  defp trim_end(_text, 0), do: <<>>

  defp trim_end(text, size) do
    case :binary.at(text, size - 1) do
      byte when byte == ?\s or byte == ?\t -> trim_end(text, size - 1)
      _ -> binary_part(text, 0, size)
    end
  end

  ## Grid

  defp grid([]), do: nil

  defp grid([{top, _column} | _] = lines) do
    top = trim_end(top)
    if rule?(top, ?-), do: rows(lines, byte_size(top), 0, [], [], [])
  end

  defp rows([], width, height, glyphs, bytes, part_separators) do
    %{
      width: width,
      height: height,
      glyphs: table(Enum.reverse(glyphs)),
      bytes: table(Enum.reverse(bytes)),
      down: table(down(glyphs, height - 1, nil, nil, [])),
      right: table(for row <- Enum.reverse(glyphs), do: right(Enum.reverse(row), width - 1, nil, nil, [])),
      part_separators: Enum.reverse(part_separators)
    }
  end

  defp rows([{text, column} | lines], width, r, glyphs, bytes, part_separators) do
    text = trim_end(text)
    rule = r == 0 or rule?(text, ?=)

    case slots(text, 0, column, rule, width, [], []) do
      nil ->
        nil

      {row_glyphs, row_bytes} ->
        part_separators = if r > 0 and rule, do: [r | part_separators], else: part_separators
        rows(lines, width, r + 1, [row_glyphs | glyphs], [row_bytes | bytes], part_separators)
    end
  end

  defp table(rows), do: rows |> Enum.map(&List.to_tuple/1) |> List.to_tuple()

  defp slots(<<>>, _byte, _column, _rule, 0, glyphs, bytes), do: {Enum.reverse(glyphs), Enum.reverse(bytes)}
  defp slots(<<>>, _byte, _column, _rule, _room, _glyphs, _bytes), do: nil

  defp slots(<<char::utf8, rest::binary>> = text, byte, column, rule, room, glyphs, bytes) do
    span = if char == ?\t, do: @tab_stop - rem(column, @tab_stop), else: Unicode.width(char)

    if span > room do
      nil
    else
      glyphs = repeat(glyphs, glyph(char, rule), span)
      slots(rest, byte + byte_size(text) - byte_size(rest), column + span, rule, room - span, glyphs, repeat(bytes, byte, span))
    end
  end

  # Not reached with valid UTF-8, which is all comrak can be given.
  defp slots(<<_byte, rest::binary>>, byte, column, rule, room, glyphs, bytes) do
    if room == 0, do: nil, else: slots(rest, byte + 1, column + 1, rule, room - 1, [:other | glyphs], [byte | bytes])
  end

  defp glyph(?+, _rule), do: :plus
  defp glyph(_char, true), do: :dash
  defp glyph(?-, _rule), do: :dash
  defp glyph(?|, _rule), do: :pipe
  defp glyph(_char, _rule), do: :other

  defp repeat(list, _item, 0), do: list
  defp repeat(list, item, count), do: repeat([item | list], item, count - 1)

  defp vertical?(glyph), do: glyph == :plus or glyph == :pipe
  defp horizontal?(glyph), do: glyph == :plus or glyph == :dash

  # For every slot, the last row its run of `+` and `|` reaches. The rows come
  # last row first.
  defp down([], _r, _below, _below_down, rows), do: rows

  defp down([row | above], r, below, below_down, rows) do
    down_row = if below == nil, do: Enum.map(row, fn _glyph -> r end), else: down_row(row, below, below_down, r)
    down(above, r - 1, row, down_row, [down_row | rows])
  end

  defp down_row([], [], [], _r), do: []

  defp down_row([glyph | row], [below | below_row], [reach | below_down], r) do
    [if(vertical?(glyph) and vertical?(below), do: reach, else: r) | down_row(row, below_row, below_down, r)]
  end

  # For every slot, the last column its run of `+` and `-` reaches. The row
  # comes last slot first.
  defp right([], _c, _next, _next_right, row), do: row

  defp right([glyph | before], c, next, next_right, row) do
    reach = if next != nil and horizontal?(glyph) and horizontal?(next), do: next_right, else: c
    right(before, c - 1, glyph, reach, [reach | row])
  end

  defp at(table, r, c), do: table |> elem(r) |> elem(c)

  ## Trace

  defp trace(grid), do: trace(grid, :gb_sets.singleton({0, 0}), %{}, [])

  defp trace(%{width: width, height: height} = grid, corners, done, rects) do
    if :gb_sets.is_empty(corners) do
      if rects != [] and Enum.all?(0..(width - 2)//1, &(Map.get(done, &1, 0) == height - 1)), do: Enum.reverse(rects)
    else
      {{top, left}, corners} = :gb_sets.take_smallest(corners)

      if top == height - 1 or left == width - 1 or Map.get(done, left, 0) > top do
        trace(grid, corners, done, rects)
      else
        with %{right: right, bottom: bottom} = rect <- find_rect(grid, top, left),
             true <- Enum.all?(left..(right - 1)//1, &(Map.get(done, &1, 0) == top)) do
          done = Enum.reduce(left..(right - 1)//1, done, &Map.put(&2, &1, bottom))
          corners = :gb_sets.add({bottom, left}, :gb_sets.add({top, right}, corners))
          trace(grid, corners, done, [rect | rects])
        else
          _ -> nil
        end
      end
    end
  end

  defp find_rect(grid, top, left) do
    state = %{corners: %{}, reach: %{}, count: 0, explored: left}
    find_rect(grid, top, left, top + 1, at(grid.down, top, left), at(grid.right, top, left), state)
  end

  defp find_rect(_grid, _top, _left, r, last, _top_end, _state) when r > last, do: nil

  defp find_rect(grid, top, left, r, last, top_end, state) do
    if at(grid.glyphs, r, left) == :plus do
      bottom_end = min(at(grid.right, r, left), top_end)
      {i, state} = explore(grid, top, r, bottom_end, partition_point(state.reach, r, 0, state.count), state)

      case state.corners do
        %{^i => right} when right <= bottom_end -> %{top: top, left: left, bottom: r, right: right}
        _ -> find_rect(grid, top, left, r + 1, last, top_end, state)
      end
    else
      find_rect(grid, top, left, r + 1, last, top_end, state)
    end
  end

  # Walks the top border to the right while no corner seen so far has a
  # vertical border that reaches row `r`.
  defp explore(grid, top, r, bottom_end, i, %{count: count, explored: explored} = state) when i == count and explored < bottom_end do
    explored = explored + 1

    if at(grid.glyphs, top, explored) == :plus do
      down = at(grid.down, top, explored)

      reach = if count == 0, do: down, else: max(down, Map.fetch!(state.reach, count - 1))

      state = %{
        state
        | corners: Map.put(state.corners, count, explored),
          reach: Map.put(state.reach, count, reach),
          count: count + 1,
          explored: explored
      }

      explore(grid, top, r, bottom_end, if(down < r, do: i + 1, else: i), state)
    else
      explore(grid, top, r, bottom_end, i, %{state | explored: explored})
    end
  end

  defp explore(_grid, _top, _r, _bottom_end, i, state), do: {i, state}

  # The first index whose reach is at least `r`. The reaches do not decrease.
  defp partition_point(_reach, _r, low, high) when low >= high, do: low

  defp partition_point(reach, r, low, high) do
    middle = div(low + high, 2)
    if Map.fetch!(reach, middle) < r, do: partition_point(reach, r, middle + 1, high), else: partition_point(reach, r, low, middle)
  end

  ## Layout

  defp build(grid, lines, rects) do
    col_bounds = bounds(Enum.flat_map(rects, &[&1.left, &1.right]))
    row_bounds = bounds(Enum.flat_map(rects, &[&1.top, &1.bottom]))
    col_index = index(col_bounds)
    row_index = index(row_bounds)

    {rule, _column} = Enum.at(lines, List.first(grid.part_separators, 0))
    alignments = alignments(trim_end(rule), col_index)

    columns =
      for {[left, right], i} <- col_bounds |> Enum.chunk_every(2, 1, :discard) |> Enum.with_index() do
        %{alignment: Map.get(alignments, i, :none), width: right - left - 1}
      end

    head_end = List.first(grid.part_separators)

    foot_start =
      case Enum.reverse(grid.part_separators) do
        [last, penultimate | _] when last == grid.height - 1 -> penultimate
        _ -> nil
      end

    cells = Enum.group_by(rects, & &1.top, &cell(grid, &1, col_index, row_index))

    rows =
      for [top, bottom] <- Enum.chunk_every(row_bounds, 2, 1, :discard) do
        section =
          cond do
            head_end != nil and top < head_end -> :head
            foot_start != nil and top >= foot_start -> :foot
            true -> :body
          end

        %{section: section, top: top, bottom: bottom, cells: Map.get(cells, top, [])}
      end

    %{columns: columns, rows: rows}
  end

  defp cell(grid, %{top: top, left: left, bottom: bottom, right: right}, col_index, row_index) do
    column = Map.fetch!(col_index, left)
    row = Map.fetch!(row_index, top)
    content = for r <- (top + 1)..(bottom - 1)//1, do: {at(grid.bytes, r, left) + 1, at(grid.bytes, r, right)}
    %{left: left, column: column, colspan: Map.fetch!(col_index, right) - column, rowspan: Map.fetch!(row_index, bottom) - row, content: content}
  end

  # A `+` to `+` segment of the alignment line gives its alignment to the
  # column that starts at its first `+`, when one does.
  defp alignments(rule, col_index) do
    pluses = for {plus, 1} <- :binary.matches(rule, "+"), do: plus

    for [first, second] <- Enum.chunk_every(pluses, 2, 1, :discard), is_map_key(col_index, first), into: %{} do
      alignment =
        case {:binary.at(rule, first + 1) == ?:, :binary.at(rule, second - 1) == ?:} do
          {true, false} -> :left
          {false, true} -> :right
          {true, true} -> :center
          {false, false} -> :none
        end

      {Map.fetch!(col_index, first), alignment}
    end
  end

  defp bounds(positions), do: positions |> Enum.sort() |> Enum.dedup()

  defp index(bounds), do: bounds |> Enum.with_index() |> Map.new()
end
