defmodule MDExPure.Parser.Autolink do
  @moduledoc false

  import MDExPure.Strings, only: [isalnum: 1, isalpha: 1, ispunct: 1, isspace: 1, is_whitespace: 1]

  alias MDEx.{Link, Sourcepos, Text}
  alias MDExPure.Parser.Spx
  alias MDExPure.Unicode

  @max_domain_dots 10
  @schemes ~w(http https ftp)

  defguardp link_end_assortment(byte) when byte in ~c[?!.,:*_~'"]
  defguardp www_delim(byte) when byte in ~c"*_~(["
  defguardp email_ok(byte) when isalnum(byte) or byte in ~c".+-_"

  @typedoc "What `url_match/5` and `www_match/5` keep for one inline parse: where the dead zone ends and the last extent found."
  @type state ::
          {dead_zone_end :: MDExPure.Parser.Inlines.offset(), extent_start :: MDExPure.Parser.Inlines.offset(),
           extent_end :: MDExPure.Parser.Inlines.offset()}

  @typedoc "A link around an offset: the bytes it takes before the offset and the bytes it takes from it."
  @type match :: {rewind :: non_neg_integer(), link_end :: non_neg_integer()}

  @typep offset :: MDExPure.Parser.Inlines.offset()
  @typep counts :: {open :: non_neg_integer(), close :: non_neg_integer()}
  @typep email :: {before :: non_neg_integer(), size :: pos_integer(), url :: binary()}

  @doc """
  The state `url_match/5` and `www_match/5` keep for one inline parse, as
  `{relaxed_autolink_dead_zone_end, autolink_extent_start, autolink_extent_end}`.
  """
  @spec new() :: state()
  def new, do: {0, 0, 0}

  @doc """
  comrak's `url_match`, for the ":" at `pos`. Returns `{match, state}`, where
  `match` is `nil` or `{rewind, link_end}`: the link is the `rewind` bytes
  before `pos` and the `link_end` bytes from it. With `in_footnote`, the link
  ends in front of the "]" that closes the inline footnote around it.
  """
  @spec url_match(binary(), offset(), relaxed :: boolean(), in_footnote :: boolean(), state()) :: {match() | nil, state()}
  def url_match(_input, pos, _relaxed, _in_footnote, {dead_zone_end, _, _} = state) when pos < dead_zone_end, do: {nil, state}

  def url_match(input, pos, relaxed, in_footnote, state) do
    with <<_::binary-size(^pos), "://", _, _::binary>> <- input,
         rewind = alpha_before(input, pos, 0),
         true <- relaxed or (scheme?(binary_part(input, pos - rewind, rewind)) and hostchar_at?(input, pos + 3)),
         true <- domain_delim_ok(input, pos + 3, true, relaxed, in_footnote),
         {extent, state} when extent != nil <- autolink_extent(input, pos, 3, relaxed, in_footnote, state) do
      {{rewind, autolink_delim(input, pos, extent - pos, relaxed)}, state}
    else
      {nil, state} -> {nil, state}
      _ -> {nil, state}
    end
  end

  @doc """
  comrak's `www_match`, for the "w" at `pos`. Returns what `url_match/5` does, with no bytes before `pos`.
  """
  @spec www_match(binary(), offset(), relaxed :: boolean(), in_footnote :: boolean(), state()) :: {match() | nil, state()}
  def www_match(_input, pos, _relaxed, _in_footnote, {dead_zone_end, _, _} = state) when pos < dead_zone_end, do: {nil, state}

  def www_match(input, pos, relaxed, in_footnote, state) do
    with true <- pos == 0 or www_before?(:binary.at(input, pos - 1)),
         <<_::binary-size(^pos), "www.", _::binary>> <- input,
         true <- domain_delim_ok(input, pos + 4, relaxed, relaxed, in_footnote),
         {extent, state} when extent != nil <- autolink_extent(input, pos, 4, relaxed, in_footnote, state) do
      {{0, autolink_delim(input, pos, extent - pos, relaxed)}, state}
    else
      {nil, state} -> {nil, state}
      _ -> {nil, state}
    end
  end

  @spec www_before?(byte()) :: boolean()
  defp www_before?(byte), do: isspace(byte) or www_delim(byte)

  @spec alpha_before(binary(), offset(), non_neg_integer()) :: non_neg_integer()
  defp alpha_before(input, pos, rewind) when rewind < pos do
    if isalpha(:binary.at(input, pos - rewind - 1)), do: alpha_before(input, pos, rewind + 1), else: rewind
  end

  defp alpha_before(_input, _pos, rewind), do: rewind

  @spec scheme?(binary()) :: boolean()
  defp scheme?(scheme), do: String.downcase(scheme, :ascii) in @schemes

  @spec hostchar_at?(binary(), offset()) :: boolean()
  defp hostchar_at?(input, pos) do
    case input do
      <<_::binary-size(^pos), char::utf8, _::binary>> -> valid_hostchar?(char)
      _ -> false
    end
  end

  @spec valid_hostchar?(char()) :: boolean()
  defp valid_hostchar?(char) when char < 0x80, do: not (is_whitespace(char) or ispunct(char))
  defp valid_hostchar?(char), do: not (is_whitespace(char) or Unicode.punctuation?(char))

  @spec host_size(binary(), offset()) :: non_neg_integer()
  defp host_size(input, start) do
    <<_::binary-size(^start), data::binary>> = input
    byte_size(data) - byte_size(after_host(data))
  end

  @spec after_host(binary()) :: binary()
  defp after_host(<<?\\, rest::binary>>) when rest != <<>>, do: after_host(rest)
  defp after_host(<<byte, rest::binary>>) when byte == ?_ or byte == ?. or byte == ?-, do: after_host(rest)

  defp after_host(<<char::utf8, rest::binary>> = data) do
    if valid_hostchar?(char), do: after_host(rest), else: data
  end

  defp after_host(data), do: data

  @spec valid_domain?(binary(), offset(), non_neg_integer(), boolean()) :: boolean()
  defp valid_domain?(input, start, size, allow_short) do
    {dots, uscores, prev_uscores} = domain_counts(binary_part(input, start, size), 0, 0, 0)
    dots > @max_domain_dots or (uscores == 0 and prev_uscores == 0 and (allow_short or dots > 0))
  end

  @spec domain_counts(binary(), non_neg_integer(), non_neg_integer(), non_neg_integer()) ::
          {dots :: non_neg_integer(), underscores :: non_neg_integer(), previous_underscores :: non_neg_integer()}
  defp domain_counts(<<?_, rest::binary>>, dots, uscores, prev_uscores), do: domain_counts(rest, dots, uscores + 1, prev_uscores)
  defp domain_counts(<<?., rest::binary>>, dots, uscores, _prev_uscores), do: domain_counts(rest, dots + 1, 0, uscores)
  defp domain_counts(<<_, rest::binary>>, dots, uscores, prev_uscores), do: domain_counts(rest, dots, uscores, prev_uscores)
  defp domain_counts(<<>>, dots, uscores, prev_uscores), do: {dots, uscores, prev_uscores}

  @spec domain_delim_ok(binary(), offset(), boolean(), boolean(), boolean()) :: boolean()
  defp domain_delim_ok(input, start, allow_short, relaxed, in_footnote) do
    size = host_size(input, start)
    valid = valid_domain?(input, start, size, allow_short)
    stripped = stripped_size(input, start, size)

    if stripped == size do
      valid
    else
      stripped_valid = valid_domain?(input, start, stripped, allow_short)
      if valid != stripped_valid and delim_reaches?(input, start + size, relaxed, in_footnote), do: stripped_valid, else: valid
    end
  end

  @spec stripped_size(binary(), offset(), non_neg_integer()) :: non_neg_integer()
  defp stripped_size(input, start, size) when size > 0 do
    case :binary.at(input, start + size - 1) do
      byte when byte == ?. or byte == ?_ -> stripped_size(input, start, size - 1)
      _ -> size
    end
  end

  defp stripped_size(_input, _start, 0), do: 0

  @spec delim_reaches?(binary(), offset(), boolean(), boolean()) :: boolean()
  defp delim_reaches?(input, pos, relaxed, in_footnote) do
    case input do
      <<_::binary-size(^pos), byte, _::binary>> when byte == ?< or isspace(byte) ->
        true

      <<_::binary-size(^pos), ?], _::binary>> when in_footnote ->
        true

      <<_::binary-size(^pos), byte, _::binary>> when link_end_assortment(byte) or byte == ?; or byte == ?) ->
        delim_reaches?(input, pos + 1, relaxed, in_footnote)

      <<_::binary-size(^pos), byte, _::binary>> when relaxed and (byte == ?] or byte == ?}) ->
        delim_reaches?(input, pos + 1, relaxed, in_footnote)

      <<_::binary-size(^pos), ?&, rest::binary>> ->
        name = alpha_run(rest, 0)

        case rest do
          <<_::binary-size(^name), ?;, _::binary>> when name > 0 -> delim_reaches?(input, pos + name + 2, relaxed, in_footnote)
          _ -> false
        end

      <<_::binary-size(^pos), _, _::binary>> ->
        false

      _ ->
        true
    end
  end

  @spec alpha_run(binary(), non_neg_integer()) :: non_neg_integer()
  defp alpha_run(<<byte, rest::binary>>, count) when isalpha(byte), do: alpha_run(rest, count + 1)
  defp alpha_run(_rest, count), do: count

  @spec autolink_extent(binary(), offset(), 3 | 4, boolean(), boolean(), state()) :: {offset() | nil, state()}
  defp autolink_extent(_input, pos, _skip, _relaxed, _in_footnote, {_, extent_start, extent_end} = state)
       when pos >= extent_start and pos < extent_end,
       do: {extent_end, state}

  defp autolink_extent(input, pos, skip, relaxed, in_footnote, {dead_zone_end, extent_start, extent_end}) do
    <<_::binary-size(^pos + ^skip), rest::binary>> = input

    case extent_end(rest, pos + skip, relaxed and :binary.at(input, pos + skip - 1), if(in_footnote, do: 0)) do
      {:dead_zone, stop} -> {nil, {stop, extent_start, extent_end}}
      stop -> {stop, {dead_zone_end, pos, stop}}
    end
  end

  @spec extent_end(binary(), offset(), byte() | false, open_brackets :: non_neg_integer() | nil) :: offset() | {:dead_zone, offset()}
  defp extent_end(<<byte, _::binary>>, stop, _previous, _brackets) when isspace(byte), do: stop
  defp extent_end(<<?], _::binary>>, stop, _previous, 0), do: stop
  defp extent_end(<<?(, _::binary>>, stop, ?], _brackets), do: {:dead_zone, stop}

  defp extent_end(<<byte, rest::binary>>, stop, previous, brackets) do
    brackets =
      case byte do
        ?[ when brackets != nil -> brackets + 1
        ?] when brackets != nil -> brackets - 1
        _ -> brackets
      end

    extent_end(rest, stop + 1, previous && byte, brackets)
  end

  defp extent_end(<<>>, stop, _previous, _brackets), do: stop

  @spec autolink_delim(binary(), offset(), non_neg_integer(), boolean()) :: non_neg_integer()
  defp autolink_delim(input, start, link_end, relaxed) do
    {link_end, parentheses, brackets, braces} = delim_counts(binary_part(input, start, link_end), 0, {0, 0}, {0, 0}, {0, 0})
    trim_delim(input, start, link_end, relaxed, parentheses, brackets, braces)
  end

  @spec delim_counts(binary(), non_neg_integer(), counts(), counts(), counts()) ::
          {link_end :: non_neg_integer(), parentheses :: counts(), brackets :: counts(), braces :: counts()}
  defp delim_counts(<<?<, _::binary>>, index, parentheses, brackets, braces), do: {index, parentheses, brackets, braces}

  defp delim_counts(<<?(, rest::binary>>, index, {open, close}, brackets, braces),
    do: delim_counts(rest, index + 1, {open + 1, close}, brackets, braces)

  defp delim_counts(<<?), rest::binary>>, index, {open, close}, brackets, braces),
    do: delim_counts(rest, index + 1, {open, close + 1}, brackets, braces)

  defp delim_counts(<<?[, rest::binary>>, index, parentheses, {open, close}, braces),
    do: delim_counts(rest, index + 1, parentheses, {open + 1, close}, braces)

  defp delim_counts(<<?], rest::binary>>, index, parentheses, {open, close}, braces),
    do: delim_counts(rest, index + 1, parentheses, {open, close + 1}, braces)

  defp delim_counts(<<?{, rest::binary>>, index, parentheses, brackets, {open, close}),
    do: delim_counts(rest, index + 1, parentheses, brackets, {open + 1, close})

  defp delim_counts(<<?}, rest::binary>>, index, parentheses, brackets, {open, close}),
    do: delim_counts(rest, index + 1, parentheses, brackets, {open, close + 1})

  defp delim_counts(<<_, rest::binary>>, index, parentheses, brackets, braces), do: delim_counts(rest, index + 1, parentheses, brackets, braces)
  defp delim_counts(<<>>, index, parentheses, brackets, braces), do: {index, parentheses, brackets, braces}

  @spec trim_delim(binary(), offset(), non_neg_integer(), boolean(), counts(), counts(), counts()) :: non_neg_integer()
  defp trim_delim(_input, _start, 0, _relaxed, _parentheses, _brackets, _braces), do: 0

  defp trim_delim(input, start, link_end, relaxed, parentheses, brackets, braces) do
    case :binary.at(input, start + link_end - 1) do
      byte when link_end_assortment(byte) ->
        trim_delim(input, start, link_end - 1, relaxed, parentheses, brackets, braces)

      ?; ->
        new_end = entity_start(input, start, link_end - 2)

        if new_end < link_end - 2 and :binary.at(input, start + new_end) == ?&,
          do: trim_delim(input, start, new_end, relaxed, parentheses, brackets, braces),
          else: trim_delim(input, start, link_end - 1, relaxed, parentheses, brackets, braces)

      ?) ->
        case parentheses do
          {open, close} when close > open -> trim_delim(input, start, link_end - 1, relaxed, {open, close - 1}, brackets, braces)
          _ -> link_end
        end

      ?] when relaxed ->
        case brackets do
          {open, close} when close > open -> trim_delim(input, start, link_end - 1, relaxed, parentheses, {open, close - 1}, braces)
          _ -> link_end
        end

      ?} when relaxed ->
        case braces do
          {open, close} when close > open -> trim_delim(input, start, link_end - 1, relaxed, parentheses, brackets, {open, close - 1})
          _ -> link_end
        end

      0xA9 ->
        if binary_part(input, start + link_end - 3, 3) == "\u2069", do: link_end - 3, else: link_end

      _ ->
        link_end
    end
  end

  @spec entity_start(binary(), offset(), integer()) :: integer()
  defp entity_start(input, start, new_end) when new_end > 0 do
    if isalpha(:binary.at(input, start + new_end)), do: entity_start(input, start, new_end - 1), else: new_end
  end

  defp entity_start(_input, _start, new_end), do: new_end

  @doc """
  comrak's `process_email_autolinks` for the text `postprocess_text_nodes`
  joined from `items`, a `{sourcepos, bytes}` per text it joined, and what
  `postprocess_text_nodes` then does with the texts that makes. Returns the nodes that replace the text.
  """
  @spec emails(binary(), [Spx.item(), ...], boolean()) :: [Text.t() | Link.t()]
  def emails(literal, items, relaxed) do
    {%Sourcepos{start: start}, _} = hd(items)
    {%Sourcepos{end: stop}, _} = List.last(items)
    emails(literal, %Sourcepos{start: start, end: stop}, items, relaxed)
  end

  @spec emails(binary(), Sourcepos.t(), [Spx.item()], boolean()) :: [Text.t() | Link.t()]
  defp emails(<<>>, _sourcepos, _items, _relaxed), do: []

  defp emails(literal, sourcepos, items, relaxed) do
    case find_email(literal, 0, relaxed, items) do
      nil -> [%Text{literal: literal, sourcepos: sourcepos}]
      match -> email_nodes(literal, 0, match, sourcepos, items, relaxed, true, [])
    end
  end

  @spec email_nodes(binary(), offset(), email(), Sourcepos.t(), [Spx.item(), ...], boolean(), boolean(), [Text.t() | Link.t()]) ::
          [Text.t() | Link.t(), ...]
  defp email_nodes(original, offset, {before_len, skip, url}, %Sourcepos{start: start, end: {line, initial_end_column}}, items, relaxed, first, nodes) do
    {end_column, items} = Spx.consume(items, before_len)
    [{%Sourcepos{start: {_, link_start}}, _} | _] = items
    {link_end, items} = Spx.consume(items, skip)

    before = binary_part(original, offset, before_len)
    before_sourcepos = %Sourcepos{start: start, end: {line, end_column}}

    nodes =
      cond do
        before == <<>> -> nodes
        first -> [%Text{literal: before, sourcepos: before_sourcepos} | nodes]
        true -> Enum.reverse(emails(before, before_sourcepos, [{before_sourcepos, before_len}], relaxed), nodes)
      end

    link_sourcepos = %Sourcepos{start: {line, link_start}, end: {line, link_end}}
    text = %Text{literal: binary_part(original, offset + before_len, skip), sourcepos: link_sourcepos}
    nodes = [%Link{url: url, title: "", nodes: [text], sourcepos: link_sourcepos} | nodes]
    offset = offset + before_len + skip

    case items do
      _ when offset == byte_size(original) ->
        Enum.reverse(nodes)

      [{%Sourcepos{start: {_, next_column}}, _} | _] ->
        after_sourcepos = %Sourcepos{start: {line, next_column}, end: {line, initial_end_column}}

        case find_email(original, offset, relaxed, items) do
          nil ->
            rest = binary_part(original, offset, byte_size(original) - offset)
            Enum.reverse(nodes, emails(rest, after_sourcepos, [{after_sourcepos, byte_size(rest)}], relaxed))

          match ->
            email_nodes(original, offset, match, after_sourcepos, items, relaxed, false, nodes)
        end
    end
  end

  @spec find_email(binary(), offset(), boolean(), [Spx.item()]) :: email() | nil
  defp find_email(original, offset, relaxed, items) do
    contents = binary_part(original, offset, byte_size(original) - offset)

    case :binary.match(contents, "@") do
      :nomatch -> nil
      _found -> find_email(contents, 0, :binary.compile_pattern(if(relaxed, do: ["@"], else: ["@", "[", "]"])), relaxed, 0, items, 0)
    end
  end

  @spec find_email(binary(), offset(), :binary.cp(), boolean(), integer(), [Spx.item()], offset()) :: email() | nil
  defp find_email(contents, from, pattern, relaxed, bracket_opening, items, items_pos) do
    case :binary.match(contents, pattern, scope: {from, byte_size(contents) - from}) do
      :nomatch ->
        nil

      {index, 1} ->
        case :binary.at(contents, index) do
          ?[ -> find_email(contents, index + 1, pattern, relaxed, bracket_opening + 1, items, items_pos)
          ?] -> find_email(contents, index + 1, pattern, relaxed, bracket_opening - 1, items, items_pos)
          ?@ when bracket_opening <= 0 -> find_email_at(contents, index, pattern, relaxed, bracket_opening, items, items_pos)
          ?@ -> find_email(contents, index + 1, pattern, relaxed, bracket_opening, items, items_pos)
        end
    end
  end

  @spec find_email_at(binary(), offset(), :binary.cp(), boolean(), integer(), [Spx.item()], offset()) :: email() | nil
  defp find_email_at(contents, index, pattern, relaxed, bracket_opening, items, items_pos) do
    case email_match(contents, index, relaxed) do
      nil ->
        find_email(contents, index + 1, pattern, relaxed, bracket_opening, items, items_pos)

      {rewind, link_end, url} ->
        {items, items_pos} = Spx.skip(items, items_pos, index - rewind)

        if Spx.literal?(items, items_pos, index + link_end),
          do: {index - rewind, rewind + link_end, url},
          else: find_email(contents, index + 1, pattern, relaxed, bracket_opening, items, items_pos)
    end
  end

  @spec email_match(binary(), offset(), boolean()) :: {rewind :: pos_integer(), link_end :: pos_integer(), url :: binary()} | nil
  defp email_match(contents, index, relaxed) do
    size = byte_size(contents)

    with {rewind, auto_mailto, xmpp} when rewind > 0 <- email_rewind(contents, index, 0, true, false),
         {link_end, np} when link_end >= 2 and np > 0 <- email_end(contents, index, size - index, 1, 0, xmpp),
         last = :binary.at(contents, index + link_end - 1),
         true <- isalpha(last) or last == ?.,
         link_end when link_end > 0 <- autolink_delim(contents, index, link_end, relaxed) do
      text = binary_part(contents, index - rewind, rewind + link_end)
      {rewind, link_end, if(auto_mailto, do: "mailto:" <> text, else: text)}
    else
      _ -> nil
    end
  end

  @spec email_rewind(binary(), offset(), non_neg_integer(), boolean(), boolean()) ::
          {rewind :: non_neg_integer(), auto_mailto :: boolean(), xmpp :: boolean()}
  defp email_rewind(contents, index, rewind, auto_mailto, xmpp) when rewind < index do
    cursor = index - rewind - 1

    case :binary.at(contents, cursor) do
      byte when email_ok(byte) ->
        email_rewind(contents, index, rewind + 1, auto_mailto, xmpp)

      ?: ->
        protocol = alpha_before(contents, cursor, 0)

        case binary_part(contents, cursor - protocol, protocol) do
          "mailto" -> email_rewind(contents, index, rewind + 1, false, xmpp)
          "xmpp" -> email_rewind(contents, index, rewind + 1, false, true)
          _ -> {rewind, auto_mailto, xmpp}
        end

      _ ->
        {rewind, auto_mailto, xmpp}
    end
  end

  defp email_rewind(_contents, _index, rewind, auto_mailto, xmpp), do: {rewind, auto_mailto, xmpp}

  @spec email_end(binary(), offset(), non_neg_integer(), pos_integer(), non_neg_integer(), boolean()) ::
          {link_end :: pos_integer(), dots :: non_neg_integer()} | nil
  defp email_end(contents, index, remaining, link_end, np, xmpp) when link_end < remaining do
    case :binary.at(contents, index + link_end) do
      byte when isalnum(byte) -> email_end(contents, index, remaining, link_end + 1, np, xmpp)
      ?@ -> nil
      ?. when link_end < remaining - 1 -> email_dot(contents, index, remaining, link_end, np, xmpp)
      ?/ when xmpp -> email_end(contents, index, remaining, link_end + 1, np, xmpp)
      byte when byte == ?- or byte == ?_ -> email_end(contents, index, remaining, link_end + 1, np, xmpp)
      _ -> {link_end, np}
    end
  end

  defp email_end(_contents, _index, _remaining, link_end, np, _xmpp), do: {link_end, np}

  @spec email_dot(binary(), offset(), non_neg_integer(), pos_integer(), non_neg_integer(), boolean()) ::
          {link_end :: pos_integer(), dots :: non_neg_integer()} | nil
  defp email_dot(contents, index, remaining, link_end, np, xmpp) do
    if isalnum(:binary.at(contents, index + link_end + 1)),
      do: email_end(contents, index, remaining, link_end + 1, np + 1, xmpp),
      else: {link_end, np}
  end
end
