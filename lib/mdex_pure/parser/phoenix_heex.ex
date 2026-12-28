defmodule MDExPure.Parser.PhoenixHeex do
  @moduledoc false

  alias MDExPure.Scanners
  alias MDExPure.Strings

  @directives ["directive", "comment", "multiline_comment"]
  @no_ends {nil, nil, nil, nil}
  @marks ["{", "}", "\"", "'", ">", "%", "-"]

  @typedoc "The `node` of a `MDEx.HeexBlock`: `directive`, `comment`, `multiline_comment`, `expression` or the name of a tag."
  @type kind :: binary()

  @typedoc "comrak's `Scan`: a construct that is open, and the bytes of its opener that the next `feed/2` skips."
  @type scan :: {skip :: non_neg_integer(), state()}

  @typedoc "The offsets of the bytes of an input that can start or end a HEEx construct, in order, one element per byte."
  @type positions :: tuple()

  @typedoc "Where the construct of each kind that is open at a mark ends: the offset after its closer, or `nil` without one."
  @type ends ::
          {expression :: pos_integer() | nil, tag :: pos_integer() | nil, directive :: pos_integer() | nil, multiline_comment :: pos_integer() | nil}

  @typedoc "The marks of an input and, by the index of each mark, the ends from it."
  @type marks :: {positions :: positions(), ends :: %{optional(non_neg_integer()) => ends()}}

  @typep state ::
           :directive
           | :multiline_comment
           | {:expression, depth :: non_neg_integer()}
           | {:element, name :: binary(), depth :: non_neg_integer(), tag() | nil}

  @typep tag :: :attributes | {:quote, quote_byte()} | {:expression, depth :: non_neg_integer()}
  @typep quote_byte :: ?" | ?'
  @typep string_ends :: {single_quoted :: pos_integer() | nil, double_quoted :: pos_integer() | nil}

  @spec open(binary()) :: {kind(), scan()} | nil
  def open("<%!--" <> _), do: {"multiline_comment", {5, :multiline_comment}}
  def open("<%#" <> _), do: {"comment", {3, :directive}}
  def open("<%" <> _), do: {"directive", {2, :directive}}
  def open("{" <> _), do: {"expression", {1, {:expression, 1}}}

  def open(s) do
    case Scanners.phoenix_opening_tag(s) do
      nil ->
        nil

      name_len ->
        name = binary_part(s, 1, name_len)
        {name, {1 + name_len, {:element, name, 1, :attributes}}}
    end
  end

  @doc """
  Reads the next line of the construct. Returns the offset after its closer, or `nil` when it is still open.
  """
  @spec feed(scan(), binary()) :: {pos_integer() | nil, scan()}
  def feed({skip, state}, s) do
    {stop, state} = feed(state, s, skip)
    {stop, {0, state}}
  end

  @spec feed(state(), binary(), non_neg_integer()) :: {pos_integer() | nil, state()}
  defp feed(:directive, s, pos), do: {end_of("%>", s, pos), :directive}
  defp feed(:multiline_comment, s, pos), do: {end_of("--%>", s, pos), :multiline_comment}

  defp feed({:expression, depth}, s, pos) do
    {stop, depth} = expression_end(s, pos, depth)
    {stop, {:expression, depth}}
  end

  defp feed({:element, name, depth, nil} = element, s, pos) do
    case element_token(s, pos) do
      nil -> {nil, element}
      {^name, stop, :open} -> feed({:element, name, depth + 1, :attributes}, s, stop)
      {^name, stop, :close} -> close_element(name, depth, s, stop)
      {_other, stop, _kind} -> feed(element, s, stop)
    end
  end

  defp feed({:element, name, depth, tag}, s, pos) do
    case tag_end(tag, s, pos) do
      {:unclosed, tag} -> {nil, {:element, name, depth, tag}}
      {:open, stop} -> feed({:element, name, depth, nil}, s, stop)
      {:self_closed, stop} -> close_element(name, depth, s, stop)
    end
  end

  @spec close_element(binary(), pos_integer(), binary(), pos_integer()) :: {pos_integer() | nil, state()}
  defp close_element(name, 1, _s, stop), do: {stop, {:element, name, 0, nil}}
  defp close_element(name, depth, s, stop), do: feed({:element, name, depth - 1, nil}, s, stop)

  @spec tag_end(tag(), binary(), non_neg_integer()) :: {:open | :self_closed, pos_integer()} | {:unclosed, tag()}
  defp tag_end(:attributes, s, pos) do
    case match(s, ["\\{", "\\}", ">", "/>", "\"", "'", "{"], pos) do
      nil -> {:unclosed, :attributes}
      {">", stop} -> {:open, stop}
      {"/>", stop} -> {:self_closed, stop}
      {"{", stop} -> tag_end({:expression, 1}, s, stop)
      {<<quote>>, stop} -> tag_end({:quote, quote}, s, stop)
      {_escaped_brace, stop} -> tag_end(:attributes, s, stop)
    end
  end

  defp tag_end({:quote, quote}, s, pos) do
    case end_of(<<quote>>, s, pos) do
      nil -> {:unclosed, {:quote, quote}}
      stop -> tag_end(:attributes, s, stop)
    end
  end

  defp tag_end({:expression, depth}, s, pos) do
    case expression_end(s, pos, depth) do
      {nil, depth} -> {:unclosed, {:expression, depth}}
      {stop, 0} -> tag_end(:attributes, s, stop)
    end
  end

  @spec expression_end(binary(), non_neg_integer(), pos_integer()) :: {pos_integer() | nil, non_neg_integer()}
  defp expression_end(s, pos, depth) do
    case match(s, ["\\{", "\\}", "{", "}"], pos) do
      nil -> {nil, depth}
      {"{", stop} -> expression_end(s, stop, depth + 1)
      {"}", stop} when depth == 1 -> {stop, 0}
      {"}", stop} -> expression_end(s, stop, depth - 1)
      {_escaped_brace, stop} -> expression_end(s, stop, depth)
    end
  end

  @spec element_token(binary(), non_neg_integer()) :: {name :: binary(), stop :: pos_integer(), :open | :close} | nil
  defp element_token(s, pos) do
    with {"<", after_opener} <- match(s, "<", pos) do
      start = after_opener - 1
      rest = binary_part(s, start, byte_size(s) - start)

      cond do
        name_len = Scanners.phoenix_opening_tag(rest) -> {binary_part(rest, 1, name_len), start + 1 + name_len, :open}
        name_len = Scanners.phoenix_block_closing_tag(rest) -> {binary_part(rest, 2, name_len), start + name_len + 3, :close}
        true -> element_token(s, after_opener)
      end
    end
  end

  @spec match(binary(), binary() | [binary()], non_neg_integer()) :: {matched :: binary(), stop :: pos_integer()} | nil
  defp match(s, patterns, pos) do
    case :binary.match(s, patterns, scope: {pos, byte_size(s) - pos}) do
      {start, size} -> {binary_part(s, start, size), start + size}
      :nomatch -> nil
    end
  end

  @spec end_of(binary(), binary(), non_neg_integer()) :: pos_integer() | nil
  defp end_of(closer, s, pos), do: with({^closer, stop} <- match(s, closer, pos), do: stop)

  @doc """
  What closes the construct where the scan stopped.
  """
  @spec closer(scan()) :: binary()
  def closer({_skip, :directive}), do: "%>"
  def closer({_skip, :multiline_comment}), do: "--%>"
  def closer({_skip, {:expression, depth}}), do: :binary.copy("}", depth)

  def closer({_skip, {:element, name, depth, tag}}) do
    closers = List.duplicate("</#{name}>", depth)
    Enum.join(if(tag, do: [tag_closer(tag) | tl(closers)], else: closers), "\n")
  end

  @spec tag_closer(tag()) :: binary()
  defp tag_closer(:attributes), do: "/>"
  defp tag_closer({:quote, quote}), do: <<quote, "/>">>
  defp tag_closer({:expression, depth}), do: :binary.copy("}", depth) <> "/>"

  @spec directive?(kind()) :: boolean()
  def directive?(kind), do: kind in @directives

  @spec opens_block(binary(), in_paragraph :: boolean()) :: {kind(), scan()} | nil
  def opens_block(line, in_paragraph) do
    with {kind, scan} <- open(line),
         true <- directive?(kind) or fills_line?(line, feed(scan, line), in_paragraph and kind == "expression") do
      {kind, scan}
    else
      _ -> nil
    end
  end

  @spec fills_line?(binary(), {pos_integer() | nil, scan()}, boolean()) :: boolean()
  defp fills_line?(_line, {nil, _scan}, _stays_inline), do: true

  defp fills_line?(line, {stop, _scan}, stays_inline),
    do: not stays_inline and Strings.blank_to_line_end?(binary_part(line, stop, byte_size(line) - stop))

  @spec inline_end(binary(), non_neg_integer(), marks() | nil) :: {pos_integer() | nil, marks() | nil}
  def inline_end(input, start, marks) do
    rest = binary_part(input, start, byte_size(input) - start)

    case open(rest) do
      nil ->
        name_len = Scanners.phoenix_block_closing_tag(rest)
        {name_len && start + name_len + 3, marks}

      {kind, {skip, _state}} ->
        {positions, ends} = marks = marks || marks(input)
        {positions |> ends_from(ends, start + skip) |> elem(ends_index(kind)), marks}
    end
  end

  @spec ends_index(kind()) :: 0..3
  defp ends_index("expression"), do: 0
  defp ends_index(kind) when kind in ["directive", "comment"], do: 2
  defp ends_index("multiline_comment"), do: 3
  defp ends_index(_tag), do: 1

  @spec ends_from(positions(), %{optional(non_neg_integer()) => ends()}, non_neg_integer() | nil) :: ends()
  defp ends_from(_positions, _ends, nil), do: @no_ends
  defp ends_from(positions, ends, pos), do: Map.get(ends, first_mark(positions, pos, 0, tuple_size(positions)), @no_ends)

  @spec first_mark(positions(), non_neg_integer(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp first_mark(_positions, _pos, low, high) when low >= high, do: low

  defp first_mark(positions, pos, low, high) do
    middle = div(low + high, 2)
    if elem(positions, middle) < pos, do: first_mark(positions, pos, middle + 1, high), else: first_mark(positions, pos, low, middle)
  end

  @spec marks(binary()) :: marks()
  defp marks(input) do
    found = for {pos, 1} <- :binary.matches(input, @marks), not escaped_brace?(input, pos), do: pos
    positions = List.to_tuple(found)

    {ends, _next, _string_ends} =
      found
      |> Enum.reverse()
      |> Enum.reduce({%{}, @no_ends, {nil, nil}}, fn pos, {ends, next, string_ends} ->
        index = tuple_size(positions) - map_size(ends) - 1
        {here, string_ends} = ends_at(input, pos, positions, ends, next, string_ends)
        {Map.put(ends, index, here), here, string_ends}
      end)

    {positions, ends}
  end

  @spec escaped_brace?(binary(), non_neg_integer()) :: boolean()
  defp escaped_brace?(input, pos), do: pos > 0 and binary_part(input, pos - 1, 2) in ["\\{", "\\}"]

  @spec ends_at(binary(), non_neg_integer(), positions(), %{optional(non_neg_integer()) => ends()}, ends(), string_ends()) ::
          {ends(), string_ends()}
  defp ends_at(input, pos, positions, ends, {expression, tag, directive, multiline_comment} = next, string_ends) do
    case binary_part(input, pos, min(4, byte_size(input) - pos)) do
      <<?{, _::binary>> ->
        {closed_expression, closed_tag, _, _} = ends_from(positions, ends, expression)
        {{closed_expression, closed_tag, directive, multiline_comment}, string_ends}

      <<?}, _::binary>> ->
        {{pos + 1, tag, directive, multiline_comment}, string_ends}

      <<quote, _::binary>> when quote == ?" or quote == ?' ->
        kind = if quote == ?", do: 1, else: 0
        {_, closed_tag, _, _} = ends_from(positions, ends, elem(string_ends, kind))
        {{expression, closed_tag, directive, multiline_comment}, put_elem(string_ends, kind, pos + 1)}

      <<?>, _::binary>> ->
        {{expression, pos + 1, directive, multiline_comment}, string_ends}

      "%>" <> _ ->
        {{expression, tag, pos + 2, multiline_comment}, string_ends}

      "--%>" ->
        {{expression, tag, directive, pos + 4}, string_ends}

      _percent_or_dash ->
        {next, string_ends}
    end
  end
end
