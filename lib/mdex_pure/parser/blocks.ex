defmodule MDExPure.Parser.Blocks do
  @moduledoc false

  # The block phase of comrak's parser (src/parser/mod.rs), with its function
  # names. comrak mutates a tree of nodes and follows the chain of open last
  # children. Here the open blocks are a list, the deepest block first and the
  # document last, and a block joins its parent's children when it is closed.
  #
  # `unmatched` counts the blocks at the top of that list that the current
  # line did not continue. They stay open until the line turns out not to be a
  # lazy paragraph continuation, as in comrak.

  alias MDExPure.Entity
  alias MDExPure.Parser.Inlines
  alias MDExPure.Scanners
  alias MDExPure.Strings

  @tab_stop 4
  @code_indent 4
  @max_nesting_depth 100
  @max_ref_size_floor 100_000

  @doc """
  Parses Markdown into an `MDExPure.Document`.
  """
  def parse(md, options) do
    parser = %{
      stack: [block(:document, {1, 1}, {1, 1})],
      unmatched: 0,
      line: "",
      offset: 0,
      column: 0,
      first_nonspace: 0,
      first_nonspace_column: 0,
      indent: 0,
      blank: false,
      partially_consumed_tab: false,
      thematic_break_kill_pos: 0,
      line_number: 0,
      curline_len: 0,
      curline_end_col: 0,
      last_line_length: 0,
      last_content_line_end: {0, 0},
      refmap: Inlines.new_refmap(max(byte_size(md), @max_ref_size_floor)),
      # The lines that end in "\r\n", as keys.
      crlf_lines: %{},
      options: options
    }

    parser |> feed(md, 0, byte_size(md)) |> finalize_document()
  end

  defp block(type, start, end_, data \\ %{}) do
    Map.merge(%{type: type, children: [], content: [], offsets: [], start: start, end: end_, last_line_blank: false}, data)
  end

  defp feed(p, _md, ix, size) when ix >= size, do: p

  defp feed(p, md, ix, size) do
    {eol, p} =
      case :binary.match(md, ["\r", "\n"], scope: {ix, size - ix}) do
        {pos, 1} ->
          if :binary.at(md, pos) == ?\r and pos + 1 < size and :binary.at(md, pos + 1) == ?\n,
            do: {pos + 2, %{p | crlf_lines: Map.put(p.crlf_lines, p.line_number + 1, true)}},
            else: {pos + 1, p}

        :nomatch ->
          {size, p}
      end

    p |> process_line(binary_part(md, ix, eol - ix)) |> feed(md, eol, size)
  end

  defp process_line(p, line) do
    size = byte_size(line)
    end_col = if size > 0 and :binary.last(line) == ?\n, do: size - 1, else: size
    end_col = if end_col > 0 and :binary.at(line, end_col - 1) == ?\r, do: end_col - 1, else: end_col

    p = %{
      p
      | line: line,
        curline_len: size,
        curline_end_col: end_col,
        offset: 0,
        column: 0,
        first_nonspace: 0,
        first_nonspace_column: 0,
        indent: 0,
        thematic_break_kill_pos: 0,
        blank: false,
        partially_consumed_tab: false,
        unmatched: 0
    }

    p = if p.line_number == 0 and match?(<<0xEF, 0xBB, 0xBF, _::binary>>, line), do: %{p | offset: 3}, else: p
    p = %{p | line_number: p.line_number + 1}

    p =
      case check_open_blocks(p) do
        {:done, p} -> p
        {p, all_matched} -> p |> open_new_blocks(all_matched) |> add_text_to_container()
      end

    p = %{p | last_line_length: p.curline_end_col}
    p = if p.blank, do: p, else: %{p | last_content_line_end: {p.line_number, p.curline_end_col}}
    %{p | curline_len: 0, curline_end_col: 0}
  end

  ## Check open blocks

  defp check_open_blocks(p) do
    [_document | blocks] = Enum.reverse(p.stack)
    check_open_blocks_inner(p, blocks, length(blocks))
  end

  defp check_open_blocks_inner(p, [], _unmatched), do: {%{p | unmatched: 0}, true}

  defp check_open_blocks_inner(p, [block | rest], unmatched) do
    p = find_first_nonspace(p)

    case continues(p, block, rest) do
      {true, p} -> check_open_blocks_inner(p, rest, unmatched - 1)
      {false, p} -> {%{p | unmatched: unmatched}, false}
      {:done, p} -> {:done, p}
    end
  end

  defp continues(p, %{type: :block_quote}, _rest), do: parse_block_quote_prefix(p)
  defp continues(p, %{type: :item} = item, rest), do: parse_node_item_prefix(p, item, rest)
  defp continues(p, %{type: :code_block} = code_block, _rest), do: parse_code_block_prefix(p, code_block)
  defp continues(p, %{type: :html_block, block_type: type}, _rest), do: {type <= 5 or not p.blank, p}
  defp continues(p, %{type: :paragraph}, _rest), do: {not p.blank, p}
  defp continues(p, %{type: :heading}, _rest), do: {false, p}
  defp continues(p, _block, _rest), do: {true, p}

  defp find_first_nonspace(p) do
    p =
      if p.first_nonspace <= p.offset do
        {first_nonspace, column} = skip_spaces(p.line, p.offset, p.column, @tab_stop - rem(p.column, @tab_stop))
        %{p | first_nonspace: first_nonspace, first_nonspace_column: column}
      else
        p
      end

    %{p | indent: p.first_nonspace_column - p.column, blank: line_end?(byte_at(p.line, p.first_nonspace))}
  end

  defp skip_spaces(line, pos, column, chars_to_tab) do
    case byte_at(line, pos) do
      ?\s -> skip_spaces(line, pos + 1, column + 1, if(chars_to_tab == 1, do: @tab_stop, else: chars_to_tab - 1))
      ?\t -> skip_spaces(line, pos + 1, column + chars_to_tab, @tab_stop)
      _ -> {pos, column}
    end
  end

  defp parse_block_quote_prefix(p) do
    if p.indent <= 3 and byte_at(p.line, p.first_nonspace) == ?> do
      p = advance_offset(p, p.indent + 1, true)
      {true, if(space_or_tab?(byte_at(p.line, p.offset)), do: advance_offset(p, 1, true), else: p)}
    else
      {false, p}
    end
  end

  defp parse_node_item_prefix(p, %{list: list} = item, rest) do
    cond do
      p.indent >= list.marker_offset + list.padding -> {true, advance_offset(p, list.marker_offset + list.padding, true)}
      p.blank and (item.children != [] or rest != []) -> {true, advance_offset(p, p.first_nonspace - p.offset, false)}
      true -> {false, p}
    end
  end

  defp parse_code_block_prefix(p, %{fenced: false}) do
    cond do
      p.indent >= @code_indent -> {true, advance_offset(p, @code_indent, true)}
      p.blank -> {true, advance_offset(p, p.first_nonspace - p.offset, false)}
      true -> {false, p}
    end
  end

  defp parse_code_block_prefix(p, code_block) do
    matched =
      if p.indent <= 3 and byte_at(p.line, p.first_nonspace) == code_block.fence_char,
        do: Scanners.close_code_fence(rest(p.line, p.first_nonspace)) || 0,
        else: 0

    if matched >= code_block.fence_length do
      # A fenced code block is a leaf, so it is the deepest open block.
      [top | below] = p.stack
      p = advance_offset(%{p | stack: [%{top | closed: true} | below]}, matched, false)
      {:done, close_top(p)}
    else
      {true, skip_fence_offset(p, code_block.fence_offset)}
    end
  end

  defp skip_fence_offset(p, 0), do: p

  defp skip_fence_offset(p, i) do
    if space_or_tab?(byte_at(p.line, p.offset)), do: p |> advance_offset(1, true) |> skip_fence_offset(i - 1), else: p
  end

  ## Open new blocks

  defp open_new_blocks(p, all_matched), do: open_new_blocks(p, all_matched, hd(p.stack).type == :paragraph)

  defp open_new_blocks(p, all_matched, maybe_lazy) do
    container = container(p)

    if container.type in [:code_block, :html_block] do
      p
    else
      p = find_first_nonspace(p)
      indented = p.indent >= @code_indent

      case open_new_block(p, container, indented, all_matched, maybe_lazy) do
        {true, p} -> if accepts_lines?(hd(p.stack).type), do: p, else: open_new_blocks(p, all_matched, false)
        {false, p} -> p
      end
    end
  end

  # The order comrak tries the block starts in. Each handler returns the parser
  # with the new block opened, or nil.
  defp open_new_block(p, container, indented, all_matched, maybe_lazy) do
    opened =
      if indented do
        nil
      else
        handle_blockquote(p) || handle_atx_heading(p) || handle_code_fence(p) || handle_html_block(p, container) ||
          handle_setext_heading(p, container)
      end

    if opened do
      {true, opened}
    else
      # A failed thematic break scan still records where it stopped.
      {found, p} = if indented, do: {false, p}, else: handle_thematic_break(p, container, all_matched)

      cond do
        found -> {true, p}
        opened = handle_list(p, container, indented) || handle_code_block(p, indented, maybe_lazy) -> {true, opened}
        true -> {false, p}
      end
    end
  end

  defp handle_blockquote(p) do
    if byte_at(p.line, p.first_nonspace) == ?> do
      startpos = p.first_nonspace
      p = advance_offset(p, p.first_nonspace + 1 - p.offset, false)
      p = if space_or_tab?(byte_at(p.line, p.offset)), do: advance_offset(p, 1, true), else: p
      add_child(p, :block_quote, startpos + 1)
    end
  end

  defp handle_atx_heading(p) do
    if matched = Scanners.atx_heading_start(rest(p.line, p.first_nonspace)) do
      startpos = p.first_nonspace
      level = count_byte(p.line, startpos, ?#, 0)

      p
      |> advance_offset(startpos + matched - p.offset, false)
      |> add_child(:heading, startpos + 1, %{level: level, setext: false, closed: false})
    end
  end

  defp handle_code_fence(p) do
    if matched = Scanners.open_code_fence(rest(p.line, p.first_nonspace)) do
      first_nonspace = p.first_nonspace
      offset = p.offset

      data = %{
        fenced: true,
        fence_char: :binary.at(p.line, first_nonspace),
        fence_length: matched,
        fence_offset: p.indent,
        info: "",
        literal: "",
        closed: false
      }

      p |> add_child(:code_block, first_nonspace + 1, data) |> advance_offset(first_nonspace + matched - offset, false)
    end
  end

  defp handle_html_block(p, container) do
    line = rest(p.line, p.first_nonspace)

    if matched = Scanners.html_block_start(line) || (container.type != :paragraph && Scanners.html_block_start_7(line)) do
      add_child(p, :html_block, p.first_nonspace + 1, %{block_type: matched, literal: ""})
    end
  end

  defp handle_setext_heading(p, %{type: :paragraph}) do
    setext = !option(p, :parse, :ignore_setext) && Scanners.setext_heading_line(rest(p.line, p.first_nonspace))

    if setext do
      # The paragraph was continued by this line, so it is the deepest open block.
      [paragraph | below] = p.stack
      {has_content, paragraph, p} = resolve_reference_link_definitions(p, paragraph)

      if has_content do
        heading = Map.merge(paragraph, %{type: :heading, level: setext_level(setext), setext: true, closed: false})
        advance_offset(%{p | stack: [heading | below]}, p.curline_end_col - p.offset, false)
      else
        %{p | stack: [paragraph | below]}
      end
    end
  end

  defp handle_setext_heading(_p, _container), do: nil

  defp setext_level(:equals), do: 1
  defp setext_level(:hyphen), do: 2

  defp handle_thematic_break(p, container, all_matched) do
    if not (container.type == :paragraph and not all_matched) and p.thematic_break_kill_pos <= p.first_nonspace do
      case scan_thematic_break_inner(p) do
        {_offset, true} ->
          p = add_child(p, :thematic_break, p.first_nonspace + 1)
          {true, advance_offset(p, p.curline_end_col - p.offset, false)}

        {offset, false} ->
          {false, %{p | thematic_break_kill_pos: offset}}
      end
    else
      {false, p}
    end
  end

  defp scan_thematic_break_inner(%{line: line, first_nonspace: first_nonspace}) do
    case byte_at(line, first_nonspace) do
      byte when byte in [?*, ?_, ?-] -> scan_thematic_break_inner(line, first_nonspace, first_nonspace + 1, byte, 1)
      _ -> {first_nonspace, false}
    end
  end

  defp scan_thematic_break_inner(line, first_nonspace, i, byte, count) do
    case byte_at(line, i) do
      ^byte -> scan_thematic_break_inner(line, first_nonspace, i + 1, byte, count + 1)
      next when next in [?\s, ?\t] -> scan_thematic_break_inner(line, first_nonspace, i + 1, byte, count)
      next when count >= 3 and next in [nil, ?\r, ?\n] -> {i - first_nonspace + 1, true}
      _ -> {i, false}
    end
  end

  defp handle_list(p, container, indented) do
    with true <- (not indented or container.type == :list) and p.indent < 4,
         {matched, list} <- parse_list_marker(p.line, p.first_nonspace, container.type == :paragraph),
         true <- length(p.stack) - p.unmatched <= @max_nesting_depth do
      first_nonspace = p.first_nonspace
      p = advance_offset(p, first_nonspace + matched - p.offset, false)
      {padding, p} = marker_padding(p, matched)
      list = %{list | padding: padding, marker_offset: p.indent}

      p = if container.type == :list and lists_match?(container.list, list), do: p, else: add_child(p, :list, first_nonspace + 1, %{list: list})
      add_child(p, :item, first_nonspace + 1, %{list: list})
    else
      _ -> nil
    end
  end

  defp marker_padding(p, marker_width) do
    saved = p
    p = skip_marker_spaces(p, saved.column)
    i = p.column - saved.column

    if i not in 1..4 or byte_at(p.line, p.offset) in [?\n, ?\r] do
      {marker_width + 1, if(i > 0, do: advance_offset(saved, 1, true), else: saved)}
    else
      {marker_width + i, p}
    end
  end

  defp skip_marker_spaces(p, start_column) do
    if p.column - start_column <= 5 and space_or_tab?(byte_at(p.line, p.offset)),
      do: p |> advance_offset(1, true) |> skip_marker_spaces(start_column),
      else: p
  end

  defp parse_list_marker(line, pos, interrupts_paragraph) do
    case byte_at(line, pos) do
      byte when byte in [?*, ?-, ?+] ->
        if marker_end?(line, pos + 1, interrupts_paragraph), do: {1, list(:bullet, 1, :period, byte)}

      byte when byte in ?0..?9 ->
        {start, after_digits} = list_start(line, pos, 0, 0)
        delimiter = byte_at(line, after_digits)

        if delimiter in [?., ?)] and not (interrupts_paragraph and start != 1) and marker_end?(line, after_digits + 1, interrupts_paragraph) do
          {after_digits + 1 - pos, list(:ordered, start, if(delimiter == ?., do: :period, else: :paren), 0)}
        end

      _ ->
        nil
    end
  end

  defp list(type, start, delimiter, bullet_char) do
    %{list_type: type, marker_offset: 0, padding: 0, start: start, delimiter: delimiter, bullet_char: bullet_char, tight: false, is_task_list: false}
  end

  # At most nine digits, as in comrak.
  defp list_start(line, pos, start, digits) do
    case byte_at(line, pos) do
      byte when byte in ?0..?9 and digits < 9 -> list_start(line, pos + 1, 10 * start + byte - ?0, digits + 1)
      _ -> {start, pos}
    end
  end

  # A marker ends at a space or at the end of the line. An empty item cannot
  # interrupt a paragraph.
  defp marker_end?(line, pos, interrupts_paragraph) do
    case byte_at(line, pos) do
      nil -> not interrupts_paragraph
      byte when byte in [?\s, ?\t, ?\n, ?\v, ?\f, ?\r] -> not interrupts_paragraph or not blank_from?(line, pos)
      _ -> false
    end
  end

  defp blank_from?(line, pos) do
    case byte_at(line, pos) do
      byte when byte in [?\s, ?\t] -> blank_from?(line, pos + 1)
      byte -> line_end?(byte)
    end
  end

  defp lists_match?(list, item), do: list.list_type == item.list_type and list.delimiter == item.delimiter and list.bullet_char == item.bullet_char

  defp handle_code_block(p, indented, maybe_lazy) do
    if indented and not maybe_lazy and not p.blank do
      p = advance_offset(p, @code_indent, true)
      data = %{fenced: false, fence_char: 0, fence_length: 0, fence_offset: 0, info: "", literal: "", closed: true}
      add_child(p, :code_block, p.offset + 1, data)
    end
  end

  defp advance_offset(p, count, _columns) when count <= 0, do: p

  defp advance_offset(p, count, columns) do
    case byte_at(p.line, p.offset) do
      nil ->
        p

      ?\t ->
        chars_to_tab = @tab_stop - rem(p.column, @tab_stop)

        if columns do
          partially_consumed_tab = chars_to_tab > count
          chars_to_advance = min(count, chars_to_tab)
          offset = if partially_consumed_tab, do: p.offset, else: p.offset + 1

          advance_offset(
            %{p | partially_consumed_tab: partially_consumed_tab, column: p.column + chars_to_advance, offset: offset},
            count - chars_to_advance,
            columns
          )
        else
          advance_offset(%{p | partially_consumed_tab: false, column: p.column + chars_to_tab, offset: p.offset + 1}, count - 1, columns)
        end

      _ ->
        advance_offset(%{p | partially_consumed_tab: false, offset: p.offset + 1, column: p.column + 1}, count - 1, columns)
    end
  end

  # comrak appends the child to the container and closes the unmatched blocks
  # when it adds the line's text. A new block goes on top of the open list
  # here, so they are closed first; nothing reads them in between.
  defp add_child(p, type, start_column, data \\ %{}) do
    p = p |> close_unmatched_blocks() |> make_room(type)
    %{p | stack: [block(type, {p.line_number, start_column}, {p.line_number, p.curline_end_col}, data) | p.stack]}
  end

  defp make_room(p, type) do
    if can_contain?(hd(p.stack).type, type), do: p, else: p |> close_top() |> make_room(type)
  end

  defp can_contain?(parent, child) when parent in [:document, :block_quote, :item], do: child != :item
  defp can_contain?(:list, child), do: child == :item
  defp can_contain?(_parent, _child), do: false

  defp accepts_lines?(type), do: type in [:paragraph, :heading, :code_block]

  defp close_unmatched_blocks(%{unmatched: 0} = p), do: p
  defp close_unmatched_blocks(p), do: p |> close_top() |> close_unmatched_blocks()

  defp close_top(%{stack: [block, parent | below]} = p) do
    {block, p} = finalize(p, block)
    parent = if block, do: %{parent | children: [block | parent.children]}, else: parent
    %{p | stack: [parent | below], unmatched: max(p.unmatched - 1, 0)}
  end

  defp container(p), do: Enum.at(p.stack, p.unmatched)

  ## Add text to container

  defp add_text_to_container(p) do
    p = find_first_nonspace(p)
    {unmatched, [container | ancestors]} = Enum.split(p.stack, p.unmatched)

    # The container's last child is the unmatched block right above it when
    # there is one, and its last closed child otherwise.
    {unmatched, container} =
      cond do
        not p.blank ->
          {unmatched, container}

        unmatched != [] ->
          {List.update_at(unmatched, -1, &%{&1 | last_line_blank: true}), container}

        match?([_ | _], container.children) ->
          {unmatched, update_in(container.children, fn [last | rest] -> [%{last | last_line_blank: true} | rest] end)}

        true ->
          {unmatched, container}
      end

    last_line_blank =
      p.blank and
        case container.type do
          type when type in [:block_quote, :heading, :thematic_break] -> false
          :code_block -> not container.fenced
          :item -> container.children != [] or unmatched != [] or elem(container.start, 0) != p.line_number
          _ -> true
        end

    container = %{container | last_line_blank: last_line_blank}
    ancestors = Enum.map(ancestors, &%{&1 | last_line_blank: false})
    p = %{p | stack: unmatched ++ [container | ancestors]}

    if p.unmatched > 0 and not p.blank and hd(p.stack).type == :paragraph do
      # A lazy continuation line of the deepest paragraph.
      p |> advance_offset(p.first_nonspace - p.offset, false) |> add_line(p.line)
    else
      p |> close_unmatched_blocks() |> add_text()
    end
  end

  defp add_text(%{stack: [%{type: :code_block} | _]} = p), do: add_line(p, p.line)

  defp add_text(%{stack: [%{type: :html_block, block_type: type} | _]} = p) do
    p = add_line(p, p.line)
    line = rest(p.line, p.first_nonspace)

    ends? =
      case type do
        1 -> Scanners.html_block_end_1(line)
        2 -> Scanners.html_block_end_2(line)
        3 -> Scanners.html_block_end_3(line)
        4 -> Scanners.html_block_end_4(line)
        5 -> Scanners.html_block_end_5(line)
        _ -> false
      end

    if ends?, do: close_top(p), else: p
  end

  defp add_text(%{blank: true} = p), do: p

  defp add_text(%{stack: [%{type: :heading, setext: false} = heading | below]} = p) do
    {line, closed} = chop_trailing_hashes(p.line)
    p = %{p | stack: [%{heading | closed: closed} | below]}

    # `###     ###` chops to `###`, which is shorter than first_nonspace: no text to add.
    if p.first_nonspace <= byte_size(line), do: p |> advance_offset(p.first_nonspace - p.offset, false) |> add_line(line), else: p
  end

  defp add_text(%{stack: [%{type: type} | _]} = p) when type in [:paragraph, :heading] do
    p |> advance_offset(p.first_nonspace - p.offset, false) |> add_line(p.line)
  end

  defp add_text(p) do
    p |> add_child(:paragraph, p.first_nonspace + 1) |> advance_offset(p.first_nonspace - p.offset, false) |> add_line(p.line)
  end

  defp add_line(%{stack: [block | below]} = p, line) do
    # Keep the end column of the line as written, before a tab is expanded.
    block = if not p.blank and block.type in [:code_block, :html_block], do: %{block | end: {p.line_number, p.curline_end_col}}, else: block

    {block, p} =
      if p.partially_consumed_tab do
        spaces = String.duplicate(" ", @tab_stop - rem(p.column, @tab_stop))
        {%{block | content: [spaces | block.content]}, %{p | offset: p.offset + 1}}
      else
        {block, p}
      end

    block =
      if p.offset < byte_size(line) do
        # The offsets say how much was stripped from the start of each line,
        # which is what gives inline nodes their columns.
        %{block | content: [line_text(rest(line, p.offset)) | block.content], offsets: [p.offset | block.offsets]}
      else
        block
      end

    %{p | stack: [block | below]}
  end

  defp line_text(text) do
    size = byte_size(text)

    cond do
      size >= 2 and binary_part(text, size - 2, 2) == "\r\n" -> [binary_part(text, 0, size - 2), "\n"]
      size >= 1 and :binary.last(text) == ?\r -> [binary_part(text, 0, size - 1), "\n"]
      true -> text
    end
  end

  defp chop_trailing_hashes(line) do
    line = rtrim(line)
    without_hashes = String.trim_trailing(line, "#")

    if without_hashes != line and space_or_tab?(last_byte(without_hashes)),
      do: {rtrim(without_hashes), true},
      else: {line, false}
  end

  ## Finalize

  defp finalize_document(p) do
    p = finalize_blocks(p)
    [document] = p.stack
    {document, p} = finalize(p, document)
    {node, _refmap} = to_node(document, p.refmap, %{options: p.options, crlf_lines: p.crlf_lines})
    node
  end

  defp finalize_blocks(%{stack: [_document]} = p), do: p
  defp finalize_blocks(p), do: p |> close_top() |> finalize_blocks()

  # Returns the closed block, or nil for a paragraph that held nothing but
  # link reference definitions.
  defp finalize(p, block) do
    last_content_end = block.end

    block_end =
      cond do
        block.type == :thematic_break ->
          block.end

        block.type in [:list, :item] ->
          case block.children do
            [last_child | _] -> last_child.end
            [] -> max(last_content_end, p.last_content_line_end)
          end

        p.curline_len == 0 ->
          {p.line_number, p.last_line_length}

        block.type == :document or (block.type == :code_block and block.fenced and block.closed) ->
          {p.line_number, p.curline_end_col}

        true ->
          {p.line_number - 1, p.last_line_length}
      end

    finalize(p, %{block | end: block_end}, last_content_end)
  end

  defp finalize(p, %{type: :paragraph} = paragraph, _last_content_end) do
    case resolve_reference_link_definitions(p, paragraph) do
      {true, paragraph, p} -> {paragraph, p}
      {false, _paragraph, p} -> {nil, p}
    end
  end

  defp finalize(p, %{type: :code_block} = code_block, last_content_end) do
    content = content(code_block)
    code_block = if not code_block.fenced or not code_block.closed, do: %{code_block | end: last_content_end}, else: code_block

    if code_block.fenced do
      {raw_info, literal} =
        case :binary.match(content, ["\n", "\r"]) do
          {pos, 1} ->
            skip = if :binary.at(content, pos) == ?\n, do: pos + 1, else: pos
            {binary_part(content, 0, pos), rest(content, skip)}

          :nomatch ->
            {content, ""}
        end

      info = raw_info |> Entity.unescape_html() |> trim() |> Strings.unescape()
      info = if info == "", do: option(p, :parse, :default_info_string) || "", else: info
      literal = if literal != "" and :binary.last(literal) != ?\n, do: literal <> "\n", else: literal
      {%{code_block | info: info, literal: literal}, p}
    else
      {%{code_block | literal: remove_trailing_blank_lines(content) <> "\n"}, p}
    end
  end

  defp finalize(p, %{type: :html_block} = html_block, last_content_end) do
    {%{html_block | end: last_content_end, literal: content(html_block)}, p}
  end

  defp finalize(p, %{type: :list} = list, _last_content_end) do
    {%{list | list: %{list.list | tight: determine_list_tight(list)}}, p}
  end

  defp finalize(p, block, _last_content_end), do: {block, p}

  defp content(block), do: block.content |> Enum.reverse() |> IO.iodata_to_binary()

  # Takes the link reference definitions off the start of a paragraph and
  # returns whether anything is left.
  defp resolve_reference_link_definitions(p, paragraph) do
    content = content(paragraph)
    {pos, indent, refmap} = parse_references(content, 0, 0, p.refmap)

    if pos == 0 do
      {not blank_to_line_end?(content), %{paragraph | content: [content]}, p}
    else
      consumed_lines = length(:binary.matches(binary_part(content, 0, pos), "\n"))
      content = rest(content, pos)
      offsets = paragraph.offsets |> Enum.reverse() |> Enum.drop(consumed_lines)

      {column, offsets} =
        case offsets do
          [first | others] -> {first + indent, [first + indent | others]}
          [] -> {p.first_nonspace, []}
        end

      {start_line, _column} = paragraph.start
      paragraph = %{paragraph | content: [content], offsets: Enum.reverse(offsets), start: {start_line + consumed_lines, column + 1}}
      {not blank_to_line_end?(content), paragraph, %{p | refmap: refmap}}
    end
  end

  defp parse_references(content, pos, indent, refmap) do
    with true <- byte_at(content, pos) == ?[,
         {consumed, definition} <- Inlines.parse_reference_inline(rest(content, pos)) do
      refmap =
        if definition,
          do: Inlines.refmap_insert(refmap, Strings.normalize_label(definition.label), definition.url, definition.title),
          else: refmap

      pos = pos + consumed
      indent = count_spaces(content, pos, 0)
      parse_references(content, pos + indent, indent, refmap)
    else
      _ -> {pos, indent, refmap}
    end
  end

  defp determine_list_tight(list) do
    {_has_next, tight} =
      Enum.reduce(list.children, {false, true}, fn item, {has_next, tight} ->
        {true, tight and not (item.last_line_blank and has_next) and not loosening_child?(item.children, has_next)}
      end)

    tight
  end

  # Children are held last first, so only the head has no next sibling.
  defp loosening_child?(children, item_has_next) do
    {_has_next, loosens} =
      Enum.reduce(children, {false, false}, fn child, {has_next, loosens} ->
        {true, loosens or ((item_has_next or has_next) and ends_with_blank_line?(child))}
      end)

    loosens
  end

  defp ends_with_blank_line?(%{last_line_blank: true}), do: true
  defp ends_with_blank_line?(%{type: type, children: [last_child | _]}) when type in [:list, :item], do: ends_with_blank_line?(last_child)
  defp ends_with_blank_line?(_block), do: false

  ## Nodes

  # Inlines are parsed here, after every link reference definition is known,
  # in document order, as comrak's process_inlines does.
  defp to_node(%{type: :document} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.Document{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :block_quote} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.BlockQuote{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :list} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {struct!(MDExPure.List, list_fields(block.list, nodes, block)), refmap}
  end

  defp to_node(%{type: :item} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {struct!(MDExPure.ListItem, list_fields(block.list, nodes, block)), refmap}
  end

  defp to_node(%{type: :paragraph} = block, refmap, context) do
    {nodes, refmap} = Inlines.parse_inlines(content(block), refmap, inline_position(block, context), context.options)
    {%MDExPure.Paragraph{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :heading} = block, refmap, context) do
    {nodes, refmap} = Inlines.parse_inlines(content(block), refmap, inline_position(block, context), context.options)
    {%MDExPure.Heading{nodes: nodes, level: block.level, setext: block.setext, closed: block.closed, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :code_block} = block, refmap, _context) do
    node = %MDExPure.CodeBlock{
      fenced: block.fenced,
      fence_char: if(block.fenced, do: <<block.fence_char>>, else: ""),
      fence_length: block.fence_length,
      fence_offset: block.fence_offset,
      info: block.info,
      literal: block.literal,
      closed: block.closed,
      sourcepos: sourcepos(block)
    }

    {node, refmap}
  end

  defp to_node(%{type: :html_block} = block, refmap, _context) do
    {%MDExPure.HtmlBlock{block_type: block.block_type, literal: block.literal, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :thematic_break} = block, refmap, _context) do
    {%MDExPure.ThematicBreak{sourcepos: sourcepos(block)}, refmap}
  end

  defp to_nodes(children, refmap, context) do
    children |> Enum.reverse() |> Enum.map_reduce(refmap, &to_node(&1, &2, context))
  end

  # Where the content of a block is in the document, for the source positions of its inlines.
  defp inline_position(%{start: {line, _column}, offsets: offsets}, context) do
    %{line: line, offsets: offsets |> Enum.reverse() |> List.to_tuple(), crlf_lines: context.crlf_lines}
  end

  defp list_fields(list, nodes, block) do
    bullet_char = if list.bullet_char == 0, do: "", else: <<list.bullet_char>>
    list |> Map.merge(%{nodes: nodes, bullet_char: bullet_char, sourcepos: sourcepos(block)})
  end

  defp sourcepos(block), do: %MDExPure.Sourcepos{start: block.start, end: block.end}

  ## Bytes

  defp option(p, group, key), do: p.options |> Map.fetch!(group) |> Map.get(key, false)

  defp byte_at(binary, pos) when pos < byte_size(binary), do: :binary.at(binary, pos)
  defp byte_at(_binary, _pos), do: nil

  defp last_byte(""), do: nil
  defp last_byte(binary), do: :binary.last(binary)

  defp rest(binary, pos) when pos >= byte_size(binary), do: ""
  defp rest(binary, pos), do: binary_part(binary, pos, byte_size(binary) - pos)

  defp line_end?(byte), do: byte in [nil, ?\n, ?\r]
  defp space_or_tab?(byte), do: byte in [?\s, ?\t]

  defp count_byte(binary, pos, byte, count) do
    if byte_at(binary, pos) == byte, do: count_byte(binary, pos + 1, byte, count + 1), else: count
  end

  defp count_spaces(binary, pos, count) do
    if space_or_tab?(byte_at(binary, pos)), do: count_spaces(binary, pos + 1, count + 1), else: count
  end

  defp blank_to_line_end?(content), do: blank_from?(content, 0)

  # comrak's isspace: space, tab, line feed, vertical tab, form feed, carriage return.
  defp trim(binary), do: binary |> ascii_trim_leading() |> rtrim()

  defp ascii_trim_leading(<<byte, rest::binary>>) when byte in [?\s, ?\t, ?\n, ?\v, ?\f, ?\r], do: ascii_trim_leading(rest)
  defp ascii_trim_leading(binary), do: binary

  defp rtrim(binary) do
    size = byte_size(binary)

    if size > 0 and :binary.last(binary) in [?\s, ?\t, ?\n, ?\v, ?\f, ?\r],
      do: rtrim(binary_part(binary, 0, size - 1)),
      else: binary
  end

  defp remove_trailing_blank_lines(content) do
    case last_nonblank(content, byte_size(content)) do
      0 ->
        ""

      last_nonblank ->
        case :binary.match(content, ["\n", "\r"], scope: {last_nonblank, byte_size(content) - last_nonblank}) do
          {pos, 1} -> binary_part(content, 0, pos)
          :nomatch -> content
        end
    end
  end

  defp last_nonblank(_content, 0), do: 0

  defp last_nonblank(content, pos) do
    if :binary.at(content, pos - 1) in [?\s, ?\t, ?\n, ?\r], do: last_nonblank(content, pos - 1), else: pos
  end
end
