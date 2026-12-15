defmodule MDExPure.Parser.PhoenixHeex do
  @moduledoc false

  import MDExPure.Strings, only: [is_whitespace: 1]

  alias MDExPure.Scanners

  @no_ends {nil, nil, nil, nil, nil}
  @marks ["{", "}", "\"", "'", ">", "%", "-"]

  @typedoc "The offsets of the bytes of an input that can start or end a HEEx construct, in order, one element per byte."
  @type positions :: tuple()

  @typedoc "Where the construct of each kind that is open at a mark ends: the offset after its closer, or `nil` without one."
  @type ends ::
          {expression :: pos_integer() | nil, tag :: pos_integer() | nil, directive :: pos_integer() | nil, comment :: pos_integer() | nil,
           multiline_comment :: pos_integer() | nil}

  @typedoc "The marks of an input and, by the index of each mark, the ends from it."
  @type marks :: {positions :: positions(), ends :: %{optional(non_neg_integer()) => ends()}}

  @typep quote_byte :: ?" | ?'
  @typep string_ends :: {single_quoted :: pos_integer() | nil, double_quoted :: pos_integer() | nil}

  @spec opens_tag_block(binary()) :: pos_integer() | nil
  def opens_tag_block(line) do
    with name_len when name_len != nil <- Scanners.phoenix_opening_tag(line),
         true <- blank_from?(line, closing_tag_end(line, binary_part(line, 1, name_len))),
         true <- blank_from?(line, self_closing_tag_end(line)) do
      name_len
    else
      _ -> nil
    end
  end

  @spec blank_from?(binary(), non_neg_integer() | nil) :: boolean()
  defp blank_from?(_line, nil), do: true
  defp blank_from?(line, pos), do: whitespace?(binary_part(line, pos, byte_size(line) - pos))

  @spec whitespace?(binary()) :: boolean()
  defp whitespace?(<<char::utf8, rest::binary>>) when is_whitespace(char), do: whitespace?(rest)
  defp whitespace?(rest), do: rest == <<>>

  @spec ends_block(binary(), binary(), non_neg_integer()) :: {boolean(), non_neg_integer()}
  def ends_block(node, line, depth) when node in ["directive", "comment"], do: {scan_end(line, 0, "%>"), depth}
  def ends_block("multiline_comment", line, depth), do: {scan_end(line, 0, "--%>"), depth}
  def ends_block("expression", line, depth), do: {scan_end(line, 0, "}"), depth}

  def ends_block(name, line, depth) do
    depth = if opens_same_name_tag?(line, name), do: depth + 1, else: depth

    {matched, depth} =
      case Scanners.phoenix_block_closing_tag(line) do
        nil ->
          cond do
            opens_self_closing_tag?(line, name) -> {true, depth}
            closing_tag_end(line, name) -> {true, max(depth - 1, 0)}
            true -> {false, depth}
          end

        closing_name_len ->
          if binary_part(line, 2, closing_name_len) == name, do: {true, max(depth - 1, 0)}, else: {false, depth}
      end

    {matched and depth == 0, depth}
  end

  @spec directive_end?(binary()) :: boolean()
  def directive_end?(line), do: scan_end(line, 0, "%>")

  @spec expression_end?(binary()) :: boolean()
  def expression_end?(line), do: scan_end(line, 0, "}")

  @spec scan_end(binary(), non_neg_integer(), closer :: binary()) :: boolean()
  defp scan_end(s, i, _closer) when i >= byte_size(s), do: false

  defp scan_end(s, i, closer) do
    case s do
      <<_::binary-size(^i), quote, _::binary>> when quote == ?" or quote == ?' -> scan_end(s, skip_quoted_string(s, i + 1, quote), closer)
      <<_::binary-size(^i), ^closer::binary-size(byte_size(^closer)), _::binary>> -> true
      _ -> scan_end(s, i + 1, closer)
    end
  end

  @spec skip_quoted_string(binary(), non_neg_integer(), quote_byte()) :: non_neg_integer()
  defp skip_quoted_string(s, cursor, _quote) when cursor >= byte_size(s), do: byte_size(s)

  defp skip_quoted_string(s, cursor, quote) do
    case :binary.at(s, cursor) do
      ?\\ -> skip_quoted_string(s, cursor + 2, quote)
      ^quote -> cursor + 1
      _ -> skip_quoted_string(s, cursor + 1, quote)
    end
  end

  @spec opens_same_name_tag?(binary(), binary()) :: boolean()
  defp opens_same_name_tag?(line, name), do: opens_tag_named?(line, name) and not self_closing_line?(line)
  @spec opens_self_closing_tag?(binary(), binary()) :: boolean()
  defp opens_self_closing_tag?(line, name), do: opens_tag_named?(line, name) and self_closing_line?(line)

  @spec opens_tag_named?(binary(), binary()) :: boolean()
  defp opens_tag_named?(line, name) do
    name_len = Scanners.phoenix_opening_tag(line)
    name_len == byte_size(name) and binary_part(line, 1, name_len) == name
  end

  @spec self_closing_line?(binary()) :: boolean()
  defp self_closing_line?(line), do: line |> trim_line_ends() |> String.ends_with?("/>")

  @spec trim_line_ends(binary()) :: binary()
  defp trim_line_ends(line) do
    size = byte_size(line)
    if size > 0 and :binary.last(line) in [?\r, ?\n], do: trim_line_ends(binary_part(line, 0, size - 1)), else: line
  end

  @spec closing_tag_end(binary(), binary()) :: pos_integer() | nil
  defp closing_tag_end(s, name), do: closing_tag_end(s, name, 0)

  @spec closing_tag_end(binary(), binary(), non_neg_integer()) :: pos_integer() | nil
  defp closing_tag_end(s, name, from) do
    len = byte_size(s)

    case from < len && :binary.match(s, "</", scope: {from, len - from}) do
      {i, 2} when i + 3 < len ->
        name_len = Scanners.phoenix_block_closing_tag(binary_part(s, i, len - i))

        if name_len == byte_size(name) and binary_part(s, i + 2, name_len) == name,
          do: i + 2 + name_len + 1,
          else: closing_tag_end(s, name, i + 1)

      _ ->
        nil
    end
  end

  @spec self_closing_tag_end(binary()) :: pos_integer() | nil
  defp self_closing_tag_end(<<?<, _::binary>> = s) when byte_size(s) >= 4, do: self_closing_tag_end(s, 1)
  defp self_closing_tag_end(_s), do: nil

  @spec self_closing_tag_end(binary(), non_neg_integer()) :: pos_integer() | nil
  defp self_closing_tag_end(s, i) when i + 1 >= byte_size(s), do: nil

  defp self_closing_tag_end(s, i) do
    case s do
      <<_::binary-size(^i), quote, _::binary>> when quote == ?" or quote == ?' -> self_closing_tag_end(s, skip_quoted_string(s, i + 1, quote))
      <<_::binary-size(^i), "/>", _::binary>> -> i + 2
      <<_::binary-size(^i), ?>, _::binary>> -> nil
      _ -> self_closing_tag_end(s, i + 1)
    end
  end

  @spec inline_end(binary(), non_neg_integer(), marks() | nil) :: {pos_integer() | nil, marks() | nil}
  def inline_end(input, start, marks) do
    case input do
      <<_::binary-size(^start), ?{, _::binary>> ->
        from(input, marks, start + 1, 0)

      <<_::binary-size(^start), "<%", kind, _, _::binary>> ->
        cond do
          kind == ?! and byte_size(input) - start >= 7 ->
            if match?(<<_::binary-size(^start), "<%!--", _::binary>>, input), do: from(input, marks, start + 5, 4), else: {nil, marks}

          kind == ?# ->
            from(input, marks, start + 3, 3)

          true ->
            from(input, marks, start + 2, 2)
        end

      _ ->
        rest = binary_part(input, start, byte_size(input) - start)

        cond do
          name_len = Scanners.phoenix_opening_tag(rest) -> from(input, marks, start + 1 + name_len, 1)
          name_len = Scanners.phoenix_block_closing_tag(rest) -> {start + name_len + 3, marks}
          true -> {nil, marks}
        end
    end
  end

  @spec from(binary(), marks() | nil, non_neg_integer(), kind :: 0..4) :: {pos_integer() | nil, marks()}
  defp from(input, nil, pos, kind), do: from(input, marks(input), pos, kind)
  defp from(_input, {positions, ends} = marks, pos, kind), do: {positions |> ends_from(ends, pos) |> elem(kind), marks}

  @spec ends_from(positions(), %{optional(non_neg_integer()) => ends()}, non_neg_integer()) :: ends()
  defp ends_from(positions, ends, pos), do: Map.get(ends, first_mark(positions, pos, 0, tuple_size(positions)), @no_ends)

  @spec first_mark(positions(), non_neg_integer(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp first_mark(_positions, _pos, low, high) when low >= high, do: low

  defp first_mark(positions, pos, low, high) do
    middle = div(low + high, 2)
    if elem(positions, middle) < pos, do: first_mark(positions, pos, middle + 1, high), else: first_mark(positions, pos, low, middle)
  end

  @spec marks(binary()) :: marks()
  defp marks(input) do
    found = :binary.matches(input, @marks)
    positions = found |> Enum.map(&elem(&1, 0)) |> List.to_tuple()

    {ends, _next, _string_ends} =
      found
      |> Enum.reverse()
      |> Enum.reduce({%{}, @no_ends, {nil, nil}}, fn {pos, 1}, {ends, next, string_ends} ->
        index = tuple_size(positions) - map_size(ends) - 1
        {here, string_ends} = ends_at(input, pos, positions, ends, next, string_ends)
        {Map.put(ends, index, here), here, string_ends}
      end)

    {positions, ends}
  end

  @spec ends_at(binary(), non_neg_integer(), positions(), %{optional(non_neg_integer()) => ends()}, ends(), string_ends()) ::
          {ends(), string_ends()}
  defp ends_at(input, pos, positions, ends, {expression, tag, directive, comment, multiline_comment} = next, string_ends) do
    case binary_part(input, pos, min(4, byte_size(input) - pos)) do
      <<?{, _::binary>> ->
        {closed_expression, closed_tag, _, _, _} = ends_after(positions, ends, expression)
        {{closed_expression, closed_tag, directive, comment, multiline_comment}, string_ends}

      <<?}, _::binary>> ->
        {{pos + 1, tag, directive, comment, multiline_comment}, string_ends}

      <<quote, _::binary>> when quote == ?" or quote == ?' ->
        kind = if quote == ?", do: 1, else: 0
        {closed_expression, closed_tag, closed_directive, _, _} = ends_after(positions, ends, elem(string_ends, kind))
        string_ends = if escaped?(input, pos - 1, false), do: string_ends, else: put_elem(string_ends, kind, pos + 1)
        {{closed_expression, closed_tag, closed_directive, comment, multiline_comment}, string_ends}

      <<?>, _::binary>> ->
        {{expression, pos + 1, directive, comment, multiline_comment}, string_ends}

      "%>" <> _ ->
        {{expression, tag, pos + 2, pos + 2, multiline_comment}, string_ends}

      <<?%, _, _::binary>> ->
        {{expression, tag, directive, positions |> ends_from(ends, pos + 2) |> elem(3), multiline_comment}, string_ends}

      "%" ->
        {next, string_ends}

      "--%>" ->
        {{expression, tag, directive, comment, pos + 4}, string_ends}

      dashes when dashes in ["-", "--", "--%"] ->
        {{expression, tag, directive, comment, nil}, string_ends}

      "--%" <> _ ->
        {{expression, tag, directive, comment, nil}, string_ends}

      "--" <> _ ->
        {{expression, tag, directive, comment, positions |> ends_from(ends, pos + 3) |> elem(4)}, string_ends}

      <<?-, _, _::binary>> ->
        {{expression, tag, directive, comment, positions |> ends_from(ends, pos + 2) |> elem(4)}, string_ends}
    end
  end

  @spec ends_after(positions(), %{optional(non_neg_integer()) => ends()}, pos_integer() | nil) :: ends()
  defp ends_after(_positions, _ends, nil), do: @no_ends
  defp ends_after(positions, ends, stop), do: ends_from(positions, ends, stop)

  @spec escaped?(binary(), integer(), boolean()) :: boolean()
  defp escaped?(input, pos, odd) when pos >= 0 do
    if :binary.at(input, pos) == ?\\, do: escaped?(input, pos - 1, not odd), else: odd
  end

  defp escaped?(_input, _pos, odd), do: odd
end
