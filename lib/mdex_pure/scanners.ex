defmodule MDExPure.Scanners do
  @moduledoc false

  import NimbleParsec

  @typep context :: %{}
  @typep line :: {number :: pos_integer(), start :: non_neg_integer()}

  @typep scanned ::
           {:ok, [], rest :: binary(), context(), line(), offset :: non_neg_integer()}
           | {:error, reason :: String.t(), rest :: binary(), context(), line(), offset :: non_neg_integer()}

  istring = fn string ->
    for <<char <- string>>, reduce: empty() do
      combinator -> ascii_char(combinator, Enum.uniq(~c"#{String.upcase(<<char>>)}#{String.downcase(<<char>>)}"))
    end
  end

  alpha = [?A..?Z, ?a..?z]
  alnum = [?0..?9 | alpha]
  spacechar = ascii_char([?\s, ?\t, ?\v, ?\f, ?\r, ?\n])
  line_end = choice([ascii_char([?\r, ?\n]), eos()])

  defparsecp(
    :scan_atx_heading_start,
    ignore(times(ascii_char([?#]), min: 1, max: 6) |> choice([times(ascii_char([?\s, ?\t]), min: 1), line_end]))
  )

  @doc """
  The bytes an ATX heading opener takes: the `#`s and the spaces and tabs after
  them, or the `#`s and one line ending.
  """
  @spec atx_heading_start(binary()) :: pos_integer() | nil
  def atx_heading_start(s), do: matched(scan_atx_heading_start(s))

  defparsecp(:scan_atx_subtext_start, ignore(string("-#") |> choice([times(ascii_char([?\s, ?\t]), min: 1), line_end])))

  @spec atx_subtext_start(binary()) :: pos_integer() | nil
  def atx_subtext_start(s), do: matched(scan_atx_subtext_start(s))

  defparsecp(
    :scan_open_code_fence,
    ignore(
      choice([
        times(ascii_char([?`]), min: 3) |> lookahead(repeat(ascii_char(not: ?`, not: ?\r, not: ?\n)) |> concat(line_end)),
        times(ascii_char([?~]), min: 3)
      ])
    )
  )

  @doc """
  The length of the fence that opens a code block. The rest of the line is not part of the match.
  """
  @spec open_code_fence(binary()) :: pos_integer() | nil
  def open_code_fence(s), do: matched(scan_open_code_fence(s))

  defparsecp(
    :scan_close_code_fence,
    ignore(
      choice([times(ascii_char([?`]), min: 3), times(ascii_char([?~]), min: 3)])
      |> lookahead(repeat(ascii_char([?\s, ?\t])) |> concat(line_end))
    )
  )

  @spec close_code_fence(binary()) :: pos_integer() | nil
  def close_code_fence(s), do: matched(scan_close_code_fence(s))

  defparsecp(
    :scan_open_block_directive_fence,
    ignore(times(ascii_char([?:]), min: 3) |> lookahead(repeat(ascii_char(not: ?\r, not: ?\n)) |> concat(line_end)))
  )

  @doc """
  The length of the run of three or more `:` that opens a block directive. The
  rest of the line, its info, is not part of the match.
  """
  @spec open_block_directive_fence(binary()) :: pos_integer() | nil
  def open_block_directive_fence(s), do: matched(scan_open_block_directive_fence(s))

  defparsecp(
    :scan_close_block_directive_fence,
    ignore(times(ascii_char([?:]), min: 3) |> lookahead(repeat(ascii_char([?\s, ?\t])) |> concat(line_end)))
  )

  @doc """
  The length of the run of three or more `:` that closes a block directive,
  when only spaces and tabs follow it on its line.
  """
  @spec close_block_directive_fence(binary()) :: pos_integer() | nil
  def close_block_directive_fence(s), do: matched(scan_close_block_directive_fence(s))

  defparsecp(
    :scan_html_block_start,
    choice([
      string("<!--") |> replace(2),
      string("<?") |> replace(3),
      string("<!") |> ascii_char(alpha) |> replace(4),
      string("<![") |> concat(istring.("CDATA[")) |> replace(5),
      ignore(string("<"))
      |> optional(string("/") |> replace(:closing))
      |> ascii_string(alnum, min: 1)
      |> choice([replace(spacechar, :plain), replace(string(">"), :plain), replace(string("/>"), :self_closing), replace(eos(), :plain)])
    ])
  )

  @literal_tags ~w(script pre textarea style)

  @block_tags ~w(address article aside base basefont blockquote body caption center col colgroup dd details dialog dir div dl dt fieldset
                 figcaption figure footer form frame frameset h1 h2 h3 h4 h5 h6 head header hr html iframe legend li link main menu menuitem
                 nav noframes ol optgroup option p param search section title summary table tbody td tfoot th thead tr track ul)

  @doc """
  The kind of HTML block a line starts, 1 to 6, or `nil`.
  """
  @spec html_block_start(binary()) :: 1..6 | nil
  def html_block_start(s) do
    case scan_html_block_start(s) do
      {:ok, [kind], _rest, _context, _line, _offset} -> kind
      {:ok, [name, :plain], _rest, _context, _line, _offset} -> html_block_tag(name, true)
      {:ok, [name, :self_closing], _rest, _context, _line, _offset} -> html_block_tag(name, false)
      {:ok, [:closing, name, _end], _rest, _context, _line, _offset} -> html_block_tag(name, false)
      {:error, _reason, _rest, _context, _line, _offset} -> nil
    end
  end

  @spec html_block_tag(binary(), boolean()) :: 1 | 6 | nil
  defp html_block_tag(name, literal?) do
    name = String.downcase(name, :ascii)

    cond do
      literal? and name in @literal_tags -> 1
      name in @block_tags -> 6
      true -> nil
    end
  end

  tagname = ascii_char(alpha) |> repeat(ascii_char([?- | alnum]))
  attributename = ascii_char([?_, ?: | alpha]) |> repeat(ascii_char([?:, ?., ?_, ?- | alnum]))

  unquotedvalue =
    times(ascii_char(not: ?\s, not: ?\t, not: ?\r, not: ?\n, not: ?\v, not: ?\f, not: ?", not: ?', not: ?=, not: ?<, not: ?>, not: ?`), min: 1)

  singlequotedvalue = ascii_char([?']) |> repeat(ascii_char(not: ?')) |> ascii_char([?'])
  doublequotedvalue = ascii_char([?"]) |> repeat(ascii_char(not: ?")) |> ascii_char([?"])
  attributevalue = choice([unquotedvalue, singlequotedvalue, doublequotedvalue])
  attributevaluespec = repeat(spacechar) |> ascii_char([?=]) |> repeat(spacechar) |> concat(attributevalue)
  attribute = times(spacechar, min: 1) |> concat(attributename) |> optional(attributevaluespec)
  opentag = tagname |> repeat(attribute) |> repeat(spacechar) |> optional(ascii_char([?/])) |> ascii_char([?>])
  closetag = ascii_char([?/]) |> concat(tagname) |> repeat(spacechar) |> ascii_char([?>])
  htmltag = choice([opentag, closetag])

  defparsecp(:scan_html_block_start_7, ignore(string("<") |> concat(htmltag) |> repeat(ascii_char([?\t, ?\f, ?\s])) |> concat(line_end)))

  @doc """
  7 when the line is one complete open or closing tag, or `nil`.
  """
  @spec html_block_start_7(binary()) :: 7 | nil
  def html_block_start_7(s), do: if(matched(scan_html_block_start_7(s)), do: 7)

  until = fn [first | _] = closer_start, closer ->
    repeat(choice([ascii_char(not: ?\n, not: first), lookahead_not(closer) |> ascii_char(closer_start)])) |> concat(closer)
  end

  defparsecp(
    :scan_html_block_end_1,
    ignore(until.([?<], string("</") |> choice(Enum.map(@literal_tags, istring)) |> string(">")))
  )

  defparsecp(:scan_html_block_end_2, ignore(until.([?-], string("-->"))))
  defparsecp(:scan_html_block_end_3, ignore(until.([??], string("?>"))))
  defparsecp(:scan_html_block_end_4, ignore(repeat(ascii_char(not: ?\n, not: ?>)) |> string(">")))
  defparsecp(:scan_html_block_end_5, ignore(until.([?]], string("]]>"))))

  @doc """
  Whether the line holds the end condition of an HTML block of kind 1.
  """
  @spec html_block_end_1(binary()) :: boolean()
  def html_block_end_1(s), do: matched(scan_html_block_end_1(s)) != nil
  @spec html_block_end_2(binary()) :: boolean()
  def html_block_end_2(s), do: matched(scan_html_block_end_2(s)) != nil
  @spec html_block_end_3(binary()) :: boolean()
  def html_block_end_3(s), do: matched(scan_html_block_end_3(s)) != nil
  @spec html_block_end_4(binary()) :: boolean()
  def html_block_end_4(s), do: matched(scan_html_block_end_4(s)) != nil
  @spec html_block_end_5(binary()) :: boolean()
  def html_block_end_5(s), do: matched(scan_html_block_end_5(s)) != nil

  defparsecp(
    :scan_setext_heading_line,
    choice([replace(times(ascii_char([?=]), min: 1), :equals), replace(times(ascii_char([?-]), min: 1), :hyphen)])
    |> ignore(repeat(ascii_char([?\s, ?\t])) |> concat(line_end))
  )

  @doc """
  `:equals` or `:hyphen` when the line is a setext heading underline, or `nil`.
  """
  @spec setext_heading_line(binary()) :: :equals | :hyphen | nil
  def setext_heading_line(s) do
    case scan_setext_heading_line(s) do
      {:ok, [kind], _rest, _context, _line, _offset} -> kind
      {:error, _reason, _rest, _context, _line, _offset} -> nil
    end
  end

  @doc """
  comrak's `footnote_definition`: the bytes the `[^name]:` at the start of `s` takes, with the spaces and tabs after it.
  """
  @spec footnote_definition(binary()) :: pos_integer() | nil
  def footnote_definition(<<"[^", rest::binary>>) do
    with {size, 1} when size > 0 <- :binary.match(rest, ["]", " ", "\t", "\r", "\n"]),
         <<_name::binary-size(^size), "]:", after_colon::binary>> <- rest do
      size + 4 + byte_size(after_colon) - byte_size(trim_leading_blanks(after_colon))
    else
      _ -> nil
    end
  end

  def footnote_definition(_s), do: nil

  @spec trim_leading_blanks(binary()) :: binary()
  defp trim_leading_blanks(<<byte, rest::binary>>) when byte == ?\s or byte == ?\t, do: trim_leading_blanks(rest)
  defp trim_leading_blanks(rest), do: rest

  @doc """
  comrak's `tasklist`: the bytes a task list marker takes at the start of `s`,
  with the space or tab after it, and what is between its brackets.
  """
  @spec tasklist(binary()) :: {size :: pos_integer(), symbol :: binary()} | nil
  def tasklist(<<?[, rest::binary>>) do
    with {size, 1} when size > 0 <- :binary.match(rest, ["]", "\r", "\n"]),
         <<matched::binary-size(^size), ?], after_bracket::binary>> <- rest do
      case after_bracket do
        <<byte, _::binary>> when byte == ?\s or byte == ?\t -> {size + 3, matched}
        <<>> -> {size + 2, matched}
        _ -> nil
      end
    else
      _ -> nil
    end
  end

  def tasklist(_s), do: nil

  defparsecp(:scan_scheme, ignore(ascii_char(alpha) |> times(ascii_char([?., ?+, ?- | alnum]), min: 1, max: 31) |> ascii_char([?:])))

  @doc """
  The length of a URI scheme and the `:` after it.
  """
  @spec scheme(binary()) :: pos_integer() | nil
  def scheme(s), do: matched(scan_scheme(s))

  defparsecp(
    :scan_autolink_uri,
    ignore(
      ascii_char(alpha)
      |> times(ascii_char([?., ?+, ?- | alnum]), min: 1, max: 31)
      |> ascii_char([?:])
      |> repeat(ascii_char(not: 0x01..0x20, not: ?<, not: ?>))
      |> ascii_char([?>])
    )
  )

  @doc """
  The length of an absolute URI and the `>` that closes it.
  """
  @spec autolink_uri(binary()) :: pos_integer() | nil
  def autolink_uri(s), do: matched(scan_autolink_uri(s))

  defparsecp(
    :scan_autolink_email,
    ignore(times(ascii_char(~c".!#$%&'*+/=?^_`{|}~-" ++ alnum), min: 1) |> ascii_char([?@]))
    |> ascii_string([?- | alnum], min: 1)
    |> repeat(ignore(ascii_char([?.])) |> ascii_string([?- | alnum], min: 1))
    |> ignore(ascii_char([?>]))
  )

  @doc """
  The length of an email address and the `>` that closes it.
  """
  @spec autolink_email(binary()) :: pos_integer() | nil
  def autolink_email(s) do
    with {:ok, labels, _rest, _context, _line, offset} <- scan_autolink_email(s),
         true <- Enum.all?(labels, &domain_label?/1) do
      offset
    else
      _ -> nil
    end
  end

  @spec domain_label?(binary()) :: boolean()
  defp domain_label?(label), do: byte_size(label) <= 63 and :binary.first(label) != ?- and :binary.last(label) != ?-

  defparsecp(:scan_html_tag, ignore(htmltag))

  @doc """
  The length of an open or closing tag, read from after its `<`.
  """
  @spec html_tag(binary()) :: pos_integer() | nil
  def html_tag(s), do: matched(scan_html_tag(s))

  defparsecp(
    :scan_html_comment,
    ignore(
      string("--")
      |> repeat(choice([ascii_char(not: ?-), string("--") |> ascii_char(not: ?>), string("-") |> ascii_char(not: ?-)]))
      |> string("-->")
    )
  )

  @doc """
  The length of a comment, read from after its `<!`.
  """
  @spec html_comment(binary()) :: pos_integer() | nil
  def html_comment(s), do: matched(scan_html_comment(s))

  defparsecp(
    :scan_html_processing_instruction,
    ignore(times(choice([ascii_char(not: ??, not: ?>), string("?") |> ascii_char(not: ?>), string(">")]), min: 1))
  )

  @doc """
  The length of the body of a processing instruction, read from after its `<?`.
  The `?>` that ends it is not part of the match and is not checked.
  """
  @spec html_processing_instruction(binary()) :: pos_integer() | nil
  def html_processing_instruction(s), do: matched(scan_html_processing_instruction(s))

  defparsecp(:scan_html_declaration, ignore(times(ascii_char([?A..?Z]), min: 1) |> times(spacechar, min: 1) |> repeat(ascii_char(not: ?>))))

  @doc """
  The length of the body of a declaration, read from after its `<!`. The `>` is not part of the match.
  """
  @spec html_declaration(binary()) :: pos_integer() | nil
  def html_declaration(s), do: matched(scan_html_declaration(s))

  defparsecp(
    :scan_html_cdata,
    ignore(
      istring.("CDATA[")
      |> repeat(choice([ascii_char(not: ?]), string("]]") |> ascii_char(not: ?>), string("]") |> ascii_char(not: ?])]))
    )
  )

  @doc """
  The length of the body of a CDATA section, read from after its `<![`. The `]]>` is not part of the match.
  """
  @spec html_cdata(binary()) :: pos_integer() | nil
  def html_cdata(s), do: matched(scan_html_cdata(s))

  defparsecp(:scan_spacechars, ignore(times(spacechar, min: 1)))

  @spec spacechars(binary()) :: pos_integer() | nil
  def spacechars(s), do: matched(scan_spacechars(s))

  title = fn open, close, escaped ->
    ignore(ascii_char([open]))
    |> repeat(
      choice([
        ignore(ascii_char(not: ?\\, not: open, not: close)),
        post_traverse(ignore(string(<<?\\, close>>)), {:offset, []}),
        ignore(escaped)
      ])
    )
    |> optional(replace(ascii_char([close]), :closed))
  end

  backslash = ascii_char([?\\])

  defparsecp(:scan_link_title, choice([title.(?", ?", backslash), title.(?', ?', backslash), title.(?(, ?), backslash |> optional(string("(")))]))

  @spec offset(binary(), [], context(), line(), non_neg_integer()) :: {binary(), [non_neg_integer(), ...], context()}
  defp offset(rest, [], context, _position, offset), do: {rest, [offset], context}

  @doc """
  The length of a link title with its delimiters.
  """
  @spec link_title(binary()) :: pos_integer() | nil
  def link_title(s) do
    case scan_link_title(s) do
      {:ok, closers, _rest, _context, _line, offset} ->
        case List.last(closers) do
          :closed -> offset
          escaped_closer -> escaped_closer
        end

      _ ->
        nil
    end
  end

  defparsecp(
    :scan_dangerous_url,
    choice([
      replace(istring.("data:image/") |> choice(Enum.map(~w(png gif jpeg webp), istring)), :safe),
      ignore(choice(Enum.map(~w(javascript: vbscript: file: data:), istring)))
    ])
  )

  @doc """
  The length of the scheme of a URL that is not rendered without `unsafe`.
  """
  @spec dangerous_url(binary()) :: pos_integer() | nil
  def dangerous_url(s) do
    case scan_dangerous_url(s) do
      {:ok, [], _rest, _context, _line, offset} -> offset
      _ -> nil
    end
  end

  ipv6_host =
    string("://[")
    |> times(ascii_char([?0..?9, ?a..?f, ?A..?F, ?:]), min: 1)
    |> optional(string("%25") |> times(ascii_char(alnum), min: 1))
    |> string("]")

  defparsecp(:scan_ipv6_url_start, ignore(istring.("http") |> optional(ascii_char([?s])) |> concat(ipv6_host)))

  @spec ipv6_url_start(binary()) :: pos_integer() | nil
  def ipv6_url_start(s), do: matched(scan_ipv6_url_start(s))

  defparsecp(:scan_ipv6_relaxed_url_start, ignore(times(ascii_char([?a..?z]), min: 1) |> concat(ipv6_host)))

  @spec ipv6_relaxed_url_start(binary()) :: pos_integer() | nil
  def ipv6_relaxed_url_start(s), do: matched(scan_ipv6_relaxed_url_start(s))

  defparsecp(
    :scan_entity,
    ignore(string("&"))
    |> choice([
      ignore(string("#") |> ascii_char([?x, ?X])) |> unwrap_and_tag(ascii_string([?0..?9, ?a..?f, ?A..?F], min: 1, max: 6), :hexadecimal),
      ignore(string("#")) |> unwrap_and_tag(ascii_string([?0..?9], min: 1, max: 7), :decimal),
      unwrap_and_tag(ascii_string(alnum, min: 2, max: 32), :named)
    ])
    |> ignore(string(";"))
  )

  @doc """
  The entity at the start of `s` as `{:named | :decimal | :hexadecimal, length, value}`,
  `value` being the name or the digits.
  """
  @spec entity(binary()) :: {:named | :decimal | :hexadecimal, size :: pos_integer(), value :: binary()} | nil
  def entity(s) do
    case scan_entity(s) do
      {:ok, [{type, value}], _rest, _context, _line, offset} -> {type, offset, value}
      {:error, _reason, _rest, _context, _line, _offset} -> nil
    end
  end

  table_spacechar = ascii_char([?\s, ?\t])
  table_newline = choice([string("\r\n"), ascii_char([?\r, ?\n])])

  table_delimiter =
    repeat(table_spacechar)
    |> optional(ascii_char([?:]))
    |> times(ascii_char([?-]), min: 1)
    |> optional(ascii_char([?:]))
    |> repeat(table_spacechar)

  defparsecp(
    :scan_table_start,
    ignore(
      optional(ascii_char([?|]))
      |> concat(table_delimiter)
      |> repeat(ascii_char([?|]) |> concat(table_delimiter))
      |> optional(ascii_char([?|]))
      |> repeat(table_spacechar)
      |> choice([table_newline, eos()])
    )
  )

  @doc """
  The length of the delimiter row of a table, with its line ending.
  """
  @spec table_start(binary()) :: pos_integer() | nil
  def table_start(s), do: matched(scan_table_start(s))

  defparsecp(
    :scan_table_cell,
    ignore(
      choice([
        times(
          choice([
            ascii_char([?\\]) |> ascii_char(not: ?\r, not: ?\n),
            ascii_char(not: ?|, not: ?\r, not: ?\n, not: ?\\)
          ]),
          min: 1
        )
        |> optional(ascii_char([?\\])),
        ascii_char([?\\])
      ])
    )
  )

  @doc """
  The length of a table cell that is not empty, up to the `|` or the line ending after it.
  """
  @spec table_cell(binary(), boolean()) :: pos_integer() | nil
  def table_cell(s, false), do: matched(scan_table_cell(s))

  def table_cell(s, true) do
    case spoiler_cell(s, 0, true, false, 0) do
      0 -> if match?(<<?\\, _::binary>>, s), do: 1
      matched -> if match?(<<_::binary-size(^matched), ?\\, _::binary>>, s), do: matched + 1, else: matched
    end
  end

  @spec spoiler_cell(binary(), non_neg_integer(), boolean(), boolean(), non_neg_integer()) :: non_neg_integer()
  defp spoiler_cell(_s, _pos, false, false, matched), do: matched

  defp spoiler_cell(<<byte, rest::binary>>, pos, here, next, matched) do
    pair =
      here and
        case {byte, rest} do
          {?\\, <<following, _::binary>>} -> following != ?\r and following != ?\n
          {first, <<second, _::binary>>} -> (first == ?| or first == ?') and (second == ?| or second == ?')
          _ -> false
        end

    single = here and byte != ?| and byte != ?\r and byte != ?\n and byte != ?\\
    spoiler_cell(rest, pos + 1, next or single, pair, if(here, do: pos, else: matched))
  end

  defp spoiler_cell(<<>>, pos, here, _next, matched), do: if(here, do: pos, else: matched)

  defparsecp(:scan_table_cell_end, ignore(ascii_char([?|]) |> repeat(table_spacechar)))

  @spec table_cell_end(binary()) :: pos_integer() | nil
  def table_cell_end(s), do: matched(scan_table_cell_end(s))

  defparsecp(:scan_table_row_end, ignore(repeat(table_spacechar) |> concat(table_newline)))

  @spec table_row_end(binary()) :: pos_integer() | nil
  def table_row_end(s), do: matched(scan_table_row_end(s))

  phoenix_name_char = ascii_char(for byte <- ~c"-<>{}!\"'/=\\ \t\r\n\v\f.", do: {:not, byte})
  phoenix_function_component = ascii_char([?.]) |> ascii_char([?a..?z]) |> repeat(phoenix_name_char)

  phoenix_module_component =
    ascii_char([?A..?Z])
    |> repeat(phoenix_name_char)
    |> repeat(ascii_char([?.]) |> ascii_char([?A..?Z]) |> repeat(phoenix_name_char))
    |> optional(ascii_char([?.]) |> ascii_char([?a..?z]) |> repeat(phoenix_name_char))

  phoenix_block_tag = choice([phoenix_function_component, phoenix_module_component])

  phoenix_tag_name_end = choice([ascii_char(~c" \t\r\n\v\f/>"), eos()])

  defparsecp(:scan_phoenix_opening_tag, ignore(ascii_char([?<]) |> concat(phoenix_block_tag) |> lookahead(phoenix_tag_name_end)))
  defparsecp(:scan_phoenix_block_closing_tag, ignore(string("</") |> concat(phoenix_block_tag) |> ascii_char([?>])))

  @spec phoenix_opening_tag(binary()) :: pos_integer() | nil
  def phoenix_opening_tag(s), do: with(matched when matched != nil <- matched(scan_phoenix_opening_tag(s)), do: matched - 1)

  @spec phoenix_block_closing_tag(binary()) :: pos_integer() | nil
  def phoenix_block_closing_tag(s), do: with(matched when matched != nil <- matched(scan_phoenix_block_closing_tag(s)), do: matched - 3)

  defparsecp(
    :scan_alert_type,
    choice(for type <- [:note, :tip, :important, :warning, :caution], do: replace(istring.("[!#{type}]"), type))
  )

  @spec alert_type(binary()) :: {:note | :tip | :important | :warning | :caution, pos_integer()} | nil
  def alert_type(s) do
    case scan_alert_type(s) do
      {:ok, [type], _rest, _context, _line, offset} -> {type, offset}
      {:error, _reason, _rest, _context, _line, _offset} -> nil
    end
  end

  @spec matched(scanned()) :: non_neg_integer() | nil
  defp matched({:ok, _acc, _rest, _context, _line, offset}), do: offset
  defp matched({:error, _reason, _rest, _context, _line, _offset}), do: nil
end
