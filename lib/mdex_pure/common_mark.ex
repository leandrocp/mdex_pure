defmodule MDExPure.CommonMark do
  @moduledoc false

  import MDExPure.Strings, only: [ispunct: 1, isdigit: 1, isalpha: 1, isspace: 1, is_whitespace: 1]

  alias MDExPure.CommonMark.Analysis
  alias MDExPure.CommonMark.Tree
  alias MDExPure.Parser.Attributes
  alias MDExPure.Parser.BlockIds
  alias MDExPure.Parser.Blocks
  alias MDExPure.Parser.Cjk
  alias MDExPure.Parser.GridTable.Layout
  alias MDExPure.Parser.PhoenixHeex
  alias MDExPure.Parser.Shortcodes
  alias MDExPure.Scanners
  alias MDExPure.Strings

  @lazy_prefix_threshold 64
  @thematic_break_length 3
  @merged_run_depth 3
  @superscript_depth 8
  @code_indent 4
  @tab_stop 4
  @minimize_budget 4_194_304
  @area_factor 16
  @area_slack 65_536

  @typedoc "How `output/4` escapes what it writes, comrak's `Escaping`."
  @type escaping :: :literal | :normal | :url | :title | :wikilink_url

  @typedoc "comrak's `LineStart`: where on its line an inline starts."
  @type line_start :: :block | :continuation | nil

  @typedoc "comrak's `End`: the first or the last character of what a node writes."
  @type side :: :first | :last

  @typedoc "Which of comrak's `custom_escape` functions is in force."
  @type custom_escape :: :table | :wikilink_title | nil

  @typedoc "What a callout title saves of the writer: no line breaks, tight item, last break point, wrapping, pending line endings."
  @type title_state :: {boolean(), boolean(), non_neg_integer(), boolean(), non_neg_integer()}

  @typedoc "comrak's `CommonMarkFormatter`: the writer of one document or one grid table cell."
  @type state :: %{
          tree: Tree.t(),
          analysis: Analysis.t(),
          options: MDEx.Options.t(),
          node: Tree.id(),
          out: iodata(),
          wrap_buffer: binary(),
          window: binary(),
          prefix: binary(),
          column: non_neg_integer(),
          need_cr: non_neg_integer(),
          last_breakable: non_neg_integer(),
          begin_line: boolean(),
          begin_content: boolean(),
          no_linebreaks: boolean(),
          in_tight_list_item: boolean(),
          emphasis_delims: [char()],
          last_emphasis: {Tree.id(), char()} | nil,
          encoded_end: Tree.id() | nil,
          grid_table_indent: non_neg_integer(),
          grid_area: non_neg_integer() | nil,
          custom_escape: custom_escape(),
          in_table: boolean(),
          lazy_continuations: boolean(),
          lazy_line: boolean(),
          width: non_neg_integer(),
          footnote_ix: non_neg_integer(),
          escape_after_footnote_reference: boolean(),
          escape_title_after_definition: boolean(),
          after_dollar_math: boolean(),
          after_backtick_task_marker: boolean(),
          raw_block_open: boolean(),
          line_bullets: non_neg_integer(),
          strikethrough_depth: non_neg_integer(),
          after_tildes: boolean(),
          after_underscores: boolean(),
          prefaces_table: boolean(),
          tildes_written: [boolean()],
          ol_stack: [non_neg_integer()],
          lacks_term: [boolean()],
          allow_wrap: boolean(),
          callout_title_depth: non_neg_integer(),
          callout_title_state_stack: [title_state()],
          escape_braces: boolean(),
          tag_closes_on_line: boolean(),
          directive_depth: non_neg_integer()
        }

  @doc """
  comrak's `format_document_with_plugins`: `document` written as CommonMark.
  """
  @spec format_document(MDExPure.Document.t(), MDEx.Options.t()) :: binary()
  def format_document(document, options) do
    text = format_internal(document, options)
    if options.render.experimental_minimize_commonmark, do: minimize(text, options), else: text
  end

  @spec format_internal(MDExPure.Document.t(), MDEx.Options.t()) :: binary()
  defp format_internal(document, options) do
    tree = Tree.new(document)
    analysis = Analysis.new(tree, options)
    text = tree |> new(analysis, 0, options) |> format(0) |> rendered()
    delimiter = options.extension.front_matter_delimiter

    if is_binary(delimiter) and not writes_front_matter?(tree, options) and opens_front_matter?(text, delimiter),
      do: "\n" <> text,
      else: text
  end

  @spec writes_front_matter?(Tree.t(), MDEx.Options.t()) :: boolean()
  defp writes_front_matter?(tree, options) do
    case Tree.first_child(tree, 0) do
      nil -> false
      first -> Tree.is?(tree, first, MDEx.FrontMatter) and front_matter_holds?(tree, first, options)
    end
  end

  @spec front_matter_holds?(Tree.t(), Tree.id(), MDEx.Options.t()) :: boolean()
  defp front_matter_holds?(tree, id, options) do
    literal = Tree.value(tree, id).literal
    parent = Tree.parent(tree, id)

    Tree.previous_sibling(tree, id) == nil and parent != nil and Tree.is?(tree, parent, [MDExPure.Document, MDEx.Document]) and
      Blocks.split_off_front_matter(literal, options.extension.front_matter_delimiter) == {literal, byte_size(literal)}
  end

  @spec opens_front_matter?(binary(), binary()) :: boolean()
  defp opens_front_matter?(text, delimiter) do
    text =
      case text do
        <<0xFEFF::utf8, rest::binary>> -> rest
        _ -> text
      end

    delimiter != "" and
      case :binary.match(text, ["\r", "\n"]) do
        {stop, _} -> delimiter_line?(binary_part(text, 0, stop), delimiter)
        :nomatch -> false
      end
  end

  @spec delimiter_line?(binary(), binary()) :: boolean()
  defp delimiter_line?(line, delimiter) do
    size = byte_size(delimiter)

    case line do
      <<^delimiter::binary-size(^size), rest::binary>> -> only_spaces_or_tabs?(rest)
      _ -> false
    end
  end

  @spec only_spaces_or_tabs?(binary()) :: boolean()
  defp only_spaces_or_tabs?(<<byte, rest::binary>>) when byte in [?\s, ?\t], do: only_spaces_or_tabs?(rest)
  defp only_spaces_or_tabs?(rest), do: rest == <<>>

  @spec new(Tree.t(), Analysis.t(), Tree.id(), MDEx.Options.t()) :: state()
  defp new(tree, analysis, node, options) do
    width = options.render.width

    %{
      tree: tree,
      analysis: analysis,
      options: options,
      node: node,
      out: [],
      wrap_buffer: "",
      window: "",
      prefix: "",
      column: 0,
      need_cr: 0,
      last_breakable: 0,
      begin_line: true,
      begin_content: true,
      no_linebreaks: false,
      in_tight_list_item: false,
      emphasis_delims: [],
      last_emphasis: nil,
      encoded_end: nil,
      grid_table_indent: 0,
      grid_area: nil,
      custom_escape: nil,
      in_table: false,
      lazy_continuations: false,
      lazy_line: false,
      width: width,
      footnote_ix: 0,
      escape_after_footnote_reference: false,
      escape_title_after_definition: false,
      after_dollar_math: false,
      after_backtick_task_marker: false,
      raw_block_open: false,
      line_bullets: 0,
      strikethrough_depth: 0,
      after_tildes: false,
      after_underscores: false,
      prefaces_table: false,
      tildes_written: [],
      ol_stack: [],
      lacks_term: [],
      allow_wrap: width > 0 and not options.render.hardbreaks,
      callout_title_depth: 0,
      callout_title_state_stack: [],
      escape_braces: false,
      tag_closes_on_line: false,
      directive_depth: 0
    }
  end

  @spec rendered(state()) :: binary()
  defp rendered(st), do: IO.iodata_to_binary(st.out)

  @spec emit(state(), iodata()) :: state()
  defp emit(st, s), do: %{st | out: [st.out | s]}

  @spec write(state(), binary()) :: state()
  defp write(st, ""), do: st

  defp write(st, s) do
    window = last_two(st.window <> last_two(s))
    last_was_cr = :binary.last(window) == ?\n
    st = %{st | after_dollar_math: false, window: window}

    st =
      cond do
        st.width == 0 -> emit(st, s)
        last_was_cr -> %{emit(st, [st.wrap_buffer, s]) | wrap_buffer: ""}
        true -> %{st | wrap_buffer: st.wrap_buffer <> s}
      end

    if last_was_cr, do: %{st | column: 0, begin_line: true, begin_content: true, last_breakable: 0, tag_closes_on_line: false}, else: st
  end

  @spec last_two(binary()) :: binary()
  defp last_two(s) when byte_size(s) > 2, do: binary_part(s, byte_size(s) - 2, 2)
  defp last_two(s), do: s

  @spec write_prefix(state()) :: state()
  defp write_prefix(%{prefix: ""} = st), do: st

  defp write_prefix(st) do
    st = if st.width == 0, do: emit(st, st.prefix), else: %{st | wrap_buffer: st.wrap_buffer <> st.prefix}
    %{st | window: last_two(st.prefix)}
  end

  @spec breaks_safely?(state()) :: boolean()
  defp breaks_safely?(st) do
    head_last = if st.last_breakable > 0, do: :binary.at(st.wrap_buffer, st.last_breakable - 1)
    rest = binary_part(st.wrap_buffer, st.last_breakable + 1, byte_size(st.wrap_buffer) - st.last_breakable - 1)
    not st.tag_closes_on_line and head_last not in [?>, ?}] and starts_line_safely?(rest)
  end

  @spec lit(state(), binary()) :: state()
  defp lit(st, s), do: output(st, s, false, :literal)

  @spec output(state(), binary(), boolean(), escaping()) :: state()
  defp output(st, s, wrap, escaping) do
    empty = s == ""
    st = %{st | after_tildes: st.after_tildes and empty, after_underscores: st.after_underscores and empty}
    wrap = st.allow_wrap and wrap and not st.no_linebreaks
    st = if st.in_tight_list_item and st.need_cr > 1, do: %{st | need_cr: 1}, else: st
    st = %{st | escape_title_after_definition: st.escape_title_after_definition and st.need_cr < 2}
    st = consume_crs(st, trailing_line_feeds(st.window, byte_size(st.window), 0))
    st = %{st | raw_block_open: st.raw_block_open and empty}
    output_chars(st, s, 0, wrap, escaping)
  end

  @spec trailing_line_feeds(binary(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp trailing_line_feeds(_window, 0, count), do: count

  defp trailing_line_feeds(window, size, count) do
    if :binary.at(window, size - 1) == ?\n, do: trailing_line_feeds(window, size - 1, count + 1), else: count
  end

  @spec consume_crs(state(), non_neg_integer()) :: state()
  defp consume_crs(%{need_cr: 0} = st, _consume), do: st

  defp consume_crs(st, consume) do
    {st, consume} =
      cond do
        st.window == "" -> {st, consume}
        consume > 0 -> {prefix_line(st), consume - 1}
        true -> {st |> write("\n") |> prefix_line(), consume}
      end

    consume_crs(%{st | need_cr: st.need_cr - 1, line_bullets: 0}, consume)
  end

  @spec prefix_line(state()) :: state()
  defp prefix_line(st), do: if(st.need_cr > 1, do: %{write_prefix(st) | column: byte_size(st.prefix)}, else: st)

  @spec output_chars(state(), binary(), non_neg_integer(), boolean(), escaping()) :: state()
  defp output_chars(st, s, i, _wrap, _escaping) when i >= byte_size(s), do: st

  defp output_chars(st, s, i, wrap, :literal) when st.width == 0 and st.custom_escape == nil do
    case s do
      <<_::binary-size(^i), ?\r, ?\n, _::binary>> ->
        output_chars(st, s, i + 1, wrap, :literal)

      <<_::binary-size(^i), byte, _::binary>> when byte in [?\r, ?\n] ->
        output_char(st, s, i, wrap, :literal)

      _ ->
        st = begin_line(st)
        stop = chunk_end(s, i)
        chunk = binary_part(s, i, stop - i)

        st =
          case write(st, chunk) do
            %{begin_content: true} = st -> %{st | begin_content: digits?(chunk)}
            st -> st
          end

        st = %{
          st
          | column: st.column + byte_size(chunk),
            begin_line: false,
            escape_after_footnote_reference: false,
            escape_title_after_definition: false
        }

        output_chars(st, s, stop, wrap, :literal)
    end
  end

  defp output_chars(st, s, i, wrap, escaping) do
    case s do
      <<_::binary-size(^i), ?\r, ?\n, _::binary>> when escaping == :literal -> output_chars(st, s, i + 1, wrap, escaping)
      _ -> output_char(st, s, i, wrap, escaping)
    end
  end

  @spec chunk_end(binary(), non_neg_integer()) :: non_neg_integer()
  defp chunk_end(s, i) do
    case :binary.match(s, ["\r", "\n"], scope: {i, byte_size(s) - i}) do
      {stop, _} -> stop
      :nomatch -> byte_size(s)
    end
  end

  @spec digits?(binary()) :: boolean()
  defp digits?(<<byte, rest::binary>>) when isdigit(byte), do: digits?(rest)
  defp digits?(rest), do: rest == <<>>

  @spec begin_line(state()) :: state()
  defp begin_line(%{begin_line: false} = st), do: %{st | lazy_line: false}

  defp begin_line(%{lazy_line: true} = st) do
    indent = lazy_indent(st)
    st = if st.width == 0, do: emit(st, indent), else: %{st | wrap_buffer: st.wrap_buffer <> indent}
    %{st | column: byte_size(indent), lazy_line: false}
  end

  defp begin_line(st), do: %{write_prefix(st) | column: byte_size(st.prefix), lazy_line: false}

  @spec output_char(state(), binary(), non_neg_integer(), boolean(), escaping()) :: state()
  defp output_char(st, s, i, wrap, escaping) do
    {c, size} = char_at(s, i)
    byte = :binary.at(s, i)
    st = begin_line(st)
    encodes_pipe = c == ?| and (escaping == :wikilink_url or (escaping == :normal and st.options.extension.spoiler))

    st =
      cond do
        not custom_escapes?(st, st.node, c) or encodes_pipe -> st
        escaping == :literal and st.in_table and rem(backslashes_before(s, i, 0), 2) == 1 -> st |> write("\\") |> write("\\")
        true -> write(st, "\\")
      end

    {st, i} =
      cond do
        c == ?\s and wrap ->
          if st.begin_line do
            {st, i}
          else
            last_nonspace = byte_size(st.wrap_buffer)
            st = write(st, " ")
            st = %{st | column: st.column + 1, begin_line: false, begin_content: false}
            i = skip_spaces(s, i)
            breakable = i + 1 == byte_size(s) or starts_line_safely?(binary_part(s, i + 1, byte_size(s) - i - 1))
            {if(breakable, do: %{st | last_breakable: last_nonspace}, else: st), i}
          end

        escaping == :literal ->
          cond do
            byte in [?\n, ?\r] and st.callout_title_depth > 0 ->
              st = write(st, " ")
              {%{st | column: st.column + 1}, i}

            byte in [?\n, ?\r] ->
              st = write(st, "\n")
              {%{st | lazy_line: lazy_prefix?(st)}, i}

            true ->
              st = write(st, <<c::utf8>>)
              {%{st | column: st.column + 1, begin_line: false, begin_content: st.begin_content and isdigit(byte)}, i}
          end

        true ->
          rest = binary_part(s, i + size, byte_size(s) - i - size)
          st = outc(st, c, escaping, rest)
          {%{st | begin_line: false, begin_content: st.begin_content and isdigit(byte)}, i}
      end

    st = wrap_line(%{st | escape_after_footnote_reference: false, escape_title_after_definition: false})
    output_chars(st, s, i + size, wrap, escaping)
  end

  @spec char_at(binary(), non_neg_integer()) :: {char(), pos_integer()}
  defp char_at(s, i) do
    case s do
      <<_::binary-size(^i), c::utf8, _::binary>> -> {c, byte_size(<<c::utf8>>)}
      <<_::binary-size(^i), byte, _::binary>> -> {byte, 1}
    end
  end

  @spec backslashes_before(binary(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp backslashes_before(_s, 0, count), do: count
  defp backslashes_before(s, i, count), do: if(:binary.at(s, i - 1) == ?\\, do: backslashes_before(s, i - 1, count + 1), else: count)

  @spec skip_spaces(binary(), non_neg_integer()) :: non_neg_integer()
  defp skip_spaces(s, i) do
    if i + 1 < byte_size(s) and :binary.at(s, i + 1) == ?\s, do: skip_spaces(s, i + 1), else: i
  end

  @spec wrap_line(state()) :: state()
  defp wrap_line(st) do
    if st.width > 0 and st.column > st.width and not st.begin_line and st.last_breakable > 0 and breaks_safely?(st) do
      st = emit(st, [trim_trailing_spaces(binary_part(st.wrap_buffer, 0, st.last_breakable)), "\n"])
      rest = binary_part(st.wrap_buffer, st.last_breakable + 1, byte_size(st.wrap_buffer) - st.last_breakable - 1)
      buffer = if lazy_prefix?(st), do: lazy_indent(st) <> rest, else: st.prefix <> rest
      %{st | wrap_buffer: buffer, column: count_chars(buffer), last_breakable: 0, begin_line: false, begin_content: false}
    else
      st
    end
  end

  @spec count_chars(binary()) :: non_neg_integer()
  defp count_chars(s), do: for(<<_::utf8 <- s>>, reduce: 0, do: (count -> count + 1))

  @spec trim_trailing_spaces(binary()) :: binary()
  defp trim_trailing_spaces(s) do
    size = byte_size(s)
    if size > 0 and :binary.last(s) == ?\s, do: trim_trailing_spaces(binary_part(s, 0, size - 1)), else: s
  end

  @spec custom_escapes?(state(), Tree.id(), char()) :: boolean()
  defp custom_escapes?(%{custom_escape: nil}, _node, _c), do: false

  defp custom_escapes?(%{custom_escape: :wikilink_title} = st, node, c), do: c == ?| and not Tree.is?(st.tree, node, MDEx.WikiLink)

  defp custom_escapes?(%{custom_escape: :table} = st, node, c),
    do: c == ?| and not Tree.is?(st.tree, node, [MDEx.Table, MDEx.TableRow, MDEx.TableCell])

  @spec outc(state(), char(), :normal | :url | :title | :wikilink_url, binary()) :: state()
  defp outc(st, c, escaping, rest) do
    extension = st.options.extension
    window_last = if st.window == "", do: nil, else: :binary.last(st.window)
    follows_digit = window_last != nil and isdigit(window_last)
    first_rest = if rest == "", do: nil, else: :binary.first(rest)

    edges_line =
      st.begin_line or st.begin_content or
        if(first_rest == nil, do: not Tree.is?(st.tree, st.node, MDEx.Text), else: first_rest in [?\n, ?\r])

    marks_block =
      rest == "" and c in [?\t, ?\v, ?\f] and (c != ?\t or not st.begin_line) and marks_block?(st, following_content(st, st.node))

    nextb =
      cond do
        first_rest != nil -> first_rest
        escaping == :normal -> next_inline_first_byte(st)
        true -> 0
      end

    begins_entity = c == ?& and (isalpha(nextb) or nextb == ?#)

    needs_escaping =
      c < 0x80 and escaping != :literal and
        case escaping do
          :normal ->
            c in [?\0, ?\n, ?\r] or (edges_line and c in [?\t, ?\v, ?\f] and not marks_block) or
              c in [?*, ?_, ?[, ?], ?#, ?<, ?>, ?\\, ?`, ?~, ?!] or
              (extension.superscript and c == ?^) or (c == ?^ and rest == "" and caret_opens_inline_footnote?(st)) or
              (extension.spoiler and c == ?|) or
              (extension.highlight and c == ?=) or
              (extension.insert and c == ?+) or (extension.autolink and c == ?@) or
              (extension.autolink and ((c == ?: and nextb == ?/) or (c == ?. and String.downcase(st.window, :ascii) == "ww"))) or
              ((extension.math_dollars or extension.math_dollars_block or extension.math_code) and c == ?$) or
              (extension.ofm_comments and c == ?% and nextb == ?%) or (c == ?& and isalpha(nextb)) or
              (c == ?{ and (st.escape_braces or extension.phoenix_heex)) or
              (st.escape_after_footnote_reference and c in [?(, ?[, ?:]) or
              (st.escape_title_after_definition and c in [?", ?', ?(]) or (c == ?: and colon_begins_shortcode?(st, rest)) or
              (st.after_dollar_math and isdigit(c)) or
              (st.options.parse.smart and (c in [?', ?"] or (c in [?-, ?.] and (nextb == c or window_last == c)))) or
              (st.begin_content and c == ?: and
                 (extension.description_lists or (extension.block_directive and colons_fence_directive?(st, rest)))) or
              (st.begin_content and c in [?-, ?+, ?=] and not follows_digit) or
              (st.begin_content and c in [?., ?)] and follows_digit and (nextb == 0 or isspace(nextb)))

          :url ->
            c in [?`, ?<, ?>, ?\s, ?\\, ?), ?(] or c < 0x20 or c == 0x7F or begins_entity

          :title ->
            c in [?`, ?<, ?>, ?", ?\\, ?\n, ?\r] or begins_entity

          :wikilink_url ->
            c in [?\\, ?[, ?], ?|, ?\n, ?\r] or begins_entity
        end

    written =
      cond do
        not needs_escaping and c == 0xFEFF and escaping == :normal and st.window == "" -> "&#65279;"
        not needs_escaping -> <<c::utf8>>
        begins_entity and escaping != :normal -> "&amp;"
        c == ?| and (st.in_table or st.prefaces_table) and escaping in [:wikilink_url, :normal] -> "&#124;"
        c == 0 -> "\uFFFD"
        escaping == :url and (c == ?\s or c < 0x20 or c == 0x7F) -> "%" <> hex(c)
        c == ?` and st.after_backtick_task_marker -> "&#96;"
        c == ?[ and extension.math_latex -> "&#91;"
        c == ?( and extension.math_latex -> "&#40;"
        ispunct(c) -> <<?\\, c>>
        true -> "&##{c};"
      end

    st = write(st, written)
    %{st | column: st.column + count_chars(written)}
  end

  @spec hex(byte()) :: binary()
  defp hex(byte), do: byte |> Integer.to_string(16) |> String.pad_leading(2, "0")

  @spec colons_fence_directive?(state(), binary()) :: boolean()
  defp colons_fence_directive?(st, rest) do
    run = leading_count(rest, [?:])
    after_run = binary_part(rest, run, byte_size(rest) - run)

    line_ends =
      case Strings.ltrim_space_or_tab(after_run) do
        <<byte, _::binary>> ->
          byte in [?\n, ?\r]

        <<>> ->
          next = following_content(st, st.node)
          next == nil or Tree.is?(st.tree, next, MDEx.SoftBreak)
      end

    (run >= 2 or (after_run == "" and not line_ends)) and (not line_ends or st.directive_depth > 0)
  end

  @spec next_inline_first_byte(state()) :: byte()
  defp next_inline_first_byte(st) do
    case following_content(st, st.node) do
      nil ->
        0

      next ->
        case value(st, next) do
          %MDEx.Text{literal: literal} ->
            first_byte(literal)

          %MDEx.Escaped{} ->
            if backslashed_char(st, next), do: ?\\, else: first_byte(Tree.collect_text(st.tree, next))

          %MDEx.CommentInline{} ->
            ?%

          %MDEx.ShortCode{} = shortcode ->
            if writes_shortcode?(st, next, shortcode), do: ?:, else: 0

          _ ->
            0
        end
    end
  end

  @spec first_byte(binary()) :: byte()
  defp first_byte(<<byte, _::binary>>), do: byte
  defp first_byte(<<>>), do: 0

  @spec colon_begins_shortcode?(state(), binary()) :: boolean()
  defp colon_begins_shortcode?(st, rest) do
    if st.options.extension.shortcodes do
      len = Shortcodes.name_len(rest, 0)
      named = fn -> Shortcodes.emoji(binary_part(rest, 0, len)) != nil end

      case rest do
        <<_::binary-size(^len), byte, _::binary>> ->
          byte == ?: and named.()

        _ ->
          case next_inline_first_byte(st) do
            ?: -> named.()
            byte -> shortcode_name_byte?(byte)
          end
      end
    else
      false
    end
  end

  @spec shortcode_name_byte?(byte()) :: boolean()
  defp shortcode_name_byte?(byte), do: byte in ?a..?z or byte in ?A..?Z or byte in ?0..?9 or byte in [?+, ?_, ?-]

  @spec cr(state()) :: state()
  defp cr(%{callout_title_depth: depth} = st) when depth > 0, do: st
  defp cr(st), do: %{st | need_cr: max(st.need_cr, 1)}

  @spec blankline(state()) :: state()
  defp blankline(%{callout_title_depth: depth} = st) when depth > 0, do: st
  defp blankline(st), do: %{st | need_cr: max(st.need_cr, if(st.raw_block_open, do: 1, else: 2))}

  @spec write_title_info(state(), binary(), boolean(), boolean()) :: state()
  defp write_title_info(st, info, escape_colon, escape_brace) do
    written =
      for <<c::utf8 <- info>>, into: "" do
        case c do
          ?\n -> "&#10;"
          ?\r -> "&#13;"
          ?& -> "&amp;"
          ?\\ -> "\\\\"
          ?: when escape_colon -> "&#58;"
          ?{ when escape_brace -> "\\{"
          _ -> <<c::utf8>>
        end
      end

    lit(st, written)
  end

  @spec format(state(), Tree.id()) :: state()
  defp format(st, root) do
    st = traverse(st, [{root, :pre}])
    st = if st.wrap_buffer != "", do: emit(st, st.wrap_buffer), else: st
    if st.window != "" and :binary.last(st.window) != ?\n, do: emit(st, "\n"), else: st
  end

  @spec traverse(state(), [{Tree.id(), :pre | :post}]) :: state()
  defp traverse(st, []), do: st
  defp traverse(st, [{id, :post} | stack]), do: st |> format_node(id, false) |> elem(0) |> traverse(stack)

  defp traverse(st, [{id, :pre} | stack]) do
    case format_node(st, id, true) do
      {st, true} -> traverse(st, push_children(st, id, [{id, :post} | stack]))
      {st, false} -> traverse(st, stack)
    end
  end

  @spec push_children(state(), Tree.id(), [{Tree.id(), :pre | :post}]) :: [{Tree.id(), :pre | :post}]
  defp push_children(st, id, stack) do
    {stack, definitions} =
      st.tree
      |> Tree.reverse_children(id)
      |> Enum.reduce({stack, []}, fn child, {stack, definitions} ->
        cond do
          writes_footnote_definition?(st, child) ->
            {stack, [child | definitions]}

          empty_paragraph?(st, child) ->
            {[{child, :pre} | stack], definitions}

          true ->
            swallows =
              if Tree.is?(st.tree, child, MDEx.FootnoteDefinition) do
                case st.tree |> Tree.reverse_children(child) |> Enum.find(&(not empty_paragraph?(st, &1))) do
                  nil -> false
                  block -> stays_open?(st, block)
                end
              else
                stays_open?(st, child)
              end

            stack = if swallows, do: [{child, :pre} | stack], else: stack
            stack = push_all(definitions, stack)
            stack = if swallows, do: stack, else: [{child, :pre} | stack]
            {stack, []}
        end
      end)

    push_all(definitions, stack)
  end

  @spec push_all([Tree.id()], [{Tree.id(), :pre | :post}]) :: [{Tree.id(), :pre | :post}]
  defp push_all(reversed, stack), do: reversed |> :lists.reverse() |> Enum.reduce(stack, &[{&1, :pre} | &2])

  @spec format_node(state(), Tree.id(), boolean()) :: {state(), boolean()}
  defp format_node(st, id, entering) do
    st = %{st | node: id}
    kind = Tree.kind(st.tree, id)

    st =
      if (entering and Tree.block?(st.tree, id) and Tree.previous_sibling(st.tree, id) != nil) or (not entering and kind == MDEx.List) do
        parent = Tree.parent(st.tree, id)
        %{st | in_tight_list_item: parent != nil and tight_container?(st, parent)}
      else
        st
      end

    delimits_nothing =
      Analysis.emphasis?(kind) and not starred?(kind) and (writes_nothing?(st, id) or edges_strikethrough?(st, id))

    if delimits_nothing or notes_inline?(st, id),
      do: {st, true},
      else: format_value(st, value(st, id), id, entering)
  end

  @spec format_value(state(), MDExPure.ast_node(), Tree.id(), boolean()) :: {state(), boolean()}
  defp format_value(st, node, id, entering) do
    extension = st.options.extension

    case node do
      %MDExPure.Document{} -> {st, true}
      %{__struct__: MDEx.Document} -> {st, true}
      %MDEx.FrontMatter{} -> {format_front_matter(st, id, node, entering), true}
      %MDEx.BlockQuote{} -> {format_block_quote(st, entering), true}
      %MDEx.List{} -> {format_list(st, id, node, entering), true}
      %MDEx.ListItem{} -> {format_item(st, id, entering), true}
      %MDEx.DescriptionList{} -> {format_description_list(st, id, entering), true}
      %MDEx.DescriptionItem{} -> {format_description_item(st, id, entering), true}
      %MDEx.DescriptionTerm{} -> {st, true}
      %MDEx.DescriptionDetails{} -> {format_description_details(st, id, entering), true}
      %MDEx.Heading{} -> {format_heading(st, id, node, entering), true}
      %MDEx.CodeBlock{} -> {format_code_block(st, id, node, entering), true}
      %MDEx.HtmlBlock{} -> {format_html_block(st, node, entering), true}
      %MDEx.HeexBlock{} -> {format_heex_block(st, id, node, entering), true}
      %MDEx.ThematicBreak{} -> {format_thematic_break(st, id, entering), true}
      %MDEx.LinkReferenceDefinition{} -> {format_link_reference_definition(st, id, node, entering), true}
      %MDEx.Paragraph{} -> {format_paragraph(st, entering), true}
      %MDEx.Text{literal: literal} -> {format_text(st, literal, id, entering), true}
      %MDEx.LineBreak{} -> {format_line_break(st, entering), true}
      %MDEx.SoftBreak{} -> {format_soft_break(st, entering), true}
      %MDEx.Code{literal: literal} -> {format_code(st, id, literal, entering), true}
      %MDEx.HtmlInline{literal: literal} -> {format_html_inline(st, id, literal, entering), true}
      %MDEx.HeexInline{literal: literal} -> {format_heex_inline(st, id, literal, entering), true}
      %MDEx.Raw{literal: literal} -> {if(entering, do: lit(st, literal), else: st), true}
      %MDEx.Strong{} -> {format_emphasis(st, id, entering, true), true}
      %MDEx.Emph{} -> {format_emphasis(st, id, entering, false), true}
      %MDEx.TaskItem{} -> {format_task_item(st, id, node, entering), true}
      %MDEx.Strikethrough{} -> {format_strikethrough(st, entering), true}
      %MDEx.Highlight{} -> {write_flanked(st, "==", ?=, entering), true}
      %MDEx.Insert{} -> {write_flanked(st, "++", ?+, entering), true}
      %MDEx.Superscript{} -> {lit(st, "^"), true}
      %MDEx.Link{} -> format_link(st, id, node, entering)
      %MDEx.Image{} -> {format_image(st, id, node, entering), true}
      %MDEx.ShortCode{} -> {format_shortcode(st, id, node, entering), true}
      %{__struct__: kind} when kind in [MDEx.Table, MDEx.TableRow] and not extension.table -> {st, true}
      %MDEx.TableCell{} when not extension.table -> {format_paragraph(st, entering), true}
      %MDEx.Table{} -> {format_table(st, id, entering), true}
      %MDEx.TableRow{} -> {format_table_row(st, id, entering), true}
      %MDEx.TableCell{} -> {format_table_cell(st, id, entering), true}
      %{__struct__: kind} when kind in [MDEx.GridTable, MDEx.GridTableRow] and not extension.grid_table -> {st, true}
      %MDEx.GridTable{} -> {format_grid_table(st, id, node), false}
      %MDEx.GridTableCell{} -> {st, true}
      %MDEx.FootnoteDefinition{name: name} -> {format_footnote_definition(st, id, name, entering), true}
      %MDEx.FootnoteReference{name: name} -> {format_footnote_reference(st, name, entering), true}
      %MDEx.MultilineBlockQuote{} -> {format_block_quote(st, entering), true}
      %MDEx.Escaped{} -> {format_escaped(st, id, :normal), false}
      %MDEx.Math{} -> {format_math(st, id, node, entering), true}
      %MDEx.MathBlock{} -> {format_math_block(st, id, node, entering), true}
      %MDEx.WikiLink{} -> format_wikilink(st, id, node, entering)
      %MDEx.Underline{} -> {%{write_flanked(st, "__", ?_, entering) | after_underscores: true}, true}
      %MDEx.Subscript{} -> {write_tildes(st, "~", entering), true}
      %MDEx.SpoileredText{} -> {lit(st, "||"), true}
      %MDEx.EscapedTag{literal: literal} -> {output(st, literal, false, :normal), true}
      %MDEx.Alert{} -> {format_alert(st, node, entering), true}
      %MDEx.Callout{} -> {format_callout(st, id, node, entering), true}
      %MDEx.CalloutTitle{} -> {format_callout_title(st, id, entering), true}
      %MDEx.Subtext{} -> {format_subtext(st, entering), true}
      %MDEx.BlockDirective{} -> {format_block_directive(st, id, node, entering), true}
      %MDEx.BlockId{name: name} -> {format_block_id(st, name, entering), true}
      %MDEx.CommentInline{literal: literal} -> {format_comment_inline(st, id, literal, entering), true}
      %MDEx.MultilineComment{} -> {format_multiline_comment(st, id, node, entering), true}
    end
  end

  @spec format_block_id(state(), binary(), boolean()) :: state()
  defp format_block_id(st, _name, false), do: st

  defp format_block_id(st, name, true) do
    if st.options.extension.ofm_block_ids and block_id?(name),
      do: lit(st, "^" <> name),
      else: st |> lit("\\^") |> output(name, false, :normal)
  end

  @spec format_comment_inline(state(), Tree.id(), binary(), boolean()) :: state()
  defp format_comment_inline(st, id, literal, entering) do
    if entering and not empty?(st, id), do: lit(st, "%%" <> literal <> "%%"), else: st
  end

  @spec format_multiline_comment(state(), Tree.id(), MDEx.MultilineComment.t(), boolean()) :: state()
  defp format_multiline_comment(st, id, %{literal: literal, closed: closed}, entering) do
    if entering and st.options.extension.ofm_comments and multiline_comment_holds?(literal) do
      st = if follows_marker?(st, id), do: st, else: blankline(st)
      st = lit(st, "%%" <> literal)

      st =
        if closed or written_after?(st, id) do
          st = if String.contains?(literal, ["\n", "\r"]), do: st, else: cr(st)
          lit(st, "%%")
        else
          st
        end

      next = next_block(st, id)

      if next == nil or Tree.is?(st.tree, next, MDEx.Paragraph),
        do: %{st | begin_content: true},
        else: blankline(st)
    else
      st
    end
  end

  @spec written_after?(state(), Tree.id()) :: boolean()
  defp written_after?(st, id) do
    Enum.any?(Tree.ancestors(st.tree, id), fn ancestor ->
      Tree.next_sibling(st.tree, ancestor) != nil or (Tree.is?(st.tree, ancestor, MDEx.BlockDirective) and not unwraps?(st, ancestor))
    end)
  end

  @spec multiline_comment_holds?(binary()) :: boolean()
  defp multiline_comment_holds?(literal) do
    [first_line | _] = :binary.split(literal, ["\n", "\r"])
    not String.contains?(first_line, "%") and not String.contains?(literal, "%%") and not String.ends_with?(literal, "%")
  end

  @spec format_front_matter(state(), Tree.id(), MDEx.FrontMatter.t(), boolean()) :: state()
  defp format_front_matter(st, id, %{literal: literal}, entering) do
    if entering and front_matter_holds?(st.tree, id, st.options),
      do: st |> lit(literal) |> cr(),
      else: st
  end

  @spec format_block_quote(state(), boolean()) :: state()
  defp format_block_quote(st, true) do
    st = lit(st, "> ")
    %{st | begin_content: true, prefix: st.prefix <> "> "}
  end

  defp format_block_quote(st, false), do: leave_quote(st)

  @spec leave_quote(state()) :: state()
  defp leave_quote(st) do
    node = st.node
    parent = Tree.parent(st.tree, node)
    tight = parent != nil and tight_container?(st, parent)
    next = next_block(st, node)

    st =
      if tight and ends_in_paragraph?(st, node) and next != nil and Tree.is?(st.tree, next, MDEx.Paragraph) do
        %{st | in_tight_list_item: false} |> blankline() |> lit("")
      else
        st
      end

    st = %{st | prefix: binary_part(st.prefix, 0, byte_size(st.prefix) - 2)}
    quotes = [MDEx.BlockQuote, MDEx.MultilineBlockQuote, MDEx.Alert, MDEx.Callout]

    st =
      if tight and next != nil and Tree.is?(st.tree, next, quotes),
        do: lit(%{st | need_cr: 1}, "<!-- end list -->"),
        else: st

    blankline(st)
  end

  @spec format_list(state(), Tree.id(), MDEx.List.t(), boolean()) :: state()
  defp format_list(st, id, list, true) do
    st = if list.list_type == :ordered, do: %{st | ol_stack: [list.start | st.ol_stack]}, else: st
    previous = previous_block(st, id)
    first = Tree.first_child(st.tree, id)

    if previous != nil and Tree.is?(st.tree, previous, MDEx.Paragraph) and first != nil and bare_bullets(st, first) == 1,
      do: blankline(%{st | in_tight_list_item: false}),
      else: st
  end

  defp format_list(st, id, list, false) do
    st = if list.list_type == :ordered, do: %{st | ol_stack: tl(st.ol_stack)}, else: st

    separated =
      case next_block(st, id) do
        nil ->
          false

        next ->
          case value(st, next) do
            %{__struct__: kind} when kind in [MDEx.CodeBlock, MDEx.List] ->
              true

            %MDEx.HtmlBlock{literal: literal} ->
              item = Tree.last_child(st.tree, id)
              String.starts_with?(literal, " ") and item != nil and (bare_bullets(st, item) > 0 or opens_with_indented_code?(st, item))

            _ ->
              false
          end
      end

    st = if separated, do: st |> cr() |> lit("<!-- end list -->"), else: st
    blankline(st)
  end

  @spec ends_list_items?(state(), Tree.id()) :: boolean()
  defp ends_list_items?(st, block), do: ends_list_items?(st, block, block, block)

  @spec ends_list_items?(state(), Tree.id(), Tree.id(), Tree.id()) :: boolean()
  defp ends_list_items?(st, block, ended, at) do
    if next_block(st, at) == nil do
      parent = Tree.parent(st.tree, at)

      lists = [
        MDEx.ListItem,
        MDEx.TaskItem,
        MDEx.List,
        MDEx.DescriptionDetails,
        MDEx.DescriptionItem,
        MDEx.DescriptionList
      ]

      cond do
        parent == nil -> false
        unwraps?(st, parent) -> ends_list_items?(st, block, ended, parent)
        Tree.is?(st.tree, parent, lists) -> ends_list_items?(st, block, parent, parent)
        Tree.is?(st.tree, parent, MDEx.FootnoteDefinition) -> true
        Tree.is?(st.tree, parent, MDEx.BlockDirective) -> ended != block
        true -> false
      end
    else
      ended != block
    end
  end

  @spec following_html_block_indent(state(), Tree.id()) :: non_neg_integer()
  defp following_html_block_indent(st, item) do
    with nil <- Tree.next_sibling(st.tree, item),
         list when list != nil <- Tree.parent(st.tree, item),
         next when next != nil <- next_block(st, list),
         %MDEx.HtmlBlock{literal: literal} <- value(st, next) do
      leading_count(literal, [?\s])
    else
      _ -> 0
    end
  end

  @spec leading_count(binary(), [byte()]) :: non_neg_integer()
  defp leading_count(s, bytes), do: leading_count(s, bytes, 0)

  @spec leading_count(binary(), [byte()], non_neg_integer()) :: non_neg_integer()
  defp leading_count(<<byte, rest::binary>>, bytes, count), do: if(byte in bytes, do: leading_count(rest, bytes, count + 1), else: count)
  defp leading_count(<<>>, _bytes, count), do: count

  @spec opens_with_indented_code?(state(), Tree.id()) :: boolean()
  defp opens_with_indented_code?(st, item) do
    case Tree.first_child(st.tree, item) do
      nil ->
        false

      first ->
        case value(st, first) do
          %MDEx.CodeBlock{} = code -> writes_indented_code?(st, first, code)
          _ -> false
        end
    end
  end

  @spec opens_below_marker?(state(), Tree.id()) :: boolean()
  defp opens_below_marker?(st, item) do
    not Tree.is?(st.tree, item, MDEx.TaskItem) and
      case Tree.first_child(st.tree, item) do
        nil -> true
        first -> empty_paragraph?(st, first) or starts_after_blank_line?(value(st, first))
      end
  end

  @spec bare_bullets(state(), Tree.id()) :: non_neg_integer()
  defp bare_bullets(st, item) do
    if opens_below_marker?(st, item) do
      1
    else
      nested =
        with first when first != nil <- Tree.first_child(st.tree, item),
             %MDEx.List{list_type: :bullet} <- value(st, first) do
          Tree.first_child(st.tree, first)
        else
          _ -> nil
        end

      case nested && bare_bullets(st, nested) do
        bullets when is_integer(bullets) and bullets > 0 -> bullets + 1
        _ -> 0
      end
    end
  end

  @spec format_item(state(), Tree.id(), boolean()) :: state()
  defp format_item(st, id, entering) do
    list_id = Tree.parent(st.tree, id)
    %MDEx.List{} = list = value(st, list_id)
    min_width = if opens_with_indented_code?(st, id), do: 0, else: following_html_block_indent(st, id) + 1

    {st, marker, marker_width} =
      if list.list_type == :bullet do
        {st, nil, if(bare_bullets(st, id) == 1, do: 2, else: max(min_width, 2))}
      else
        {st, number} =
          case st.ol_stack do
            [top | rest] when entering -> {%{st | ol_stack: [top + 1 | rest]}, top}
            [top | _] -> {st, top - 1}
            [] -> {st, item_start(value(st, id), list)}
          end

        marker = Integer.to_string(number) <> if(list.delimiter == :paren, do: ") ", else: ". ")

        ol_width =
          if opens_with_indented_code?(st, id) or opens_below_marker?(st, id),
            do: 0,
            else: st.options.render.ol_width |> min(12) |> max(min_width)

        marker = String.pad_trailing(marker, ol_width)
        {st, marker, byte_size(marker)}
      end

    if entering do
      st =
        if list.list_type == :bullet do
          style = Analysis.bullet(st.options.render.list_style)
          rebulleted = MapSet.member?(st.analysis.rebulleted_lists, list_id)

          style =
            cond do
              rebulleted and style == ?- -> ?*
              rebulleted -> ?-
              true -> style
            end

          bullet =
            cond do
              st.callout_title_depth == 0 or rem(st.line_bullets, 2) == 0 -> style
              style == ?- -> ?*
              true -> ?-
            end

          st = lit(st, <<bullet>> <> spaces(marker_width - 1))
          st = %{st | line_bullets: if(bare_bullets(st, id) > 1, do: st.line_bullets + 1, else: 0)}
          if st.line_bullets == @thematic_break_length - 1, do: %{cr(st) | line_bullets: 0}, else: st
        else
          lit(st, marker)
        end

      %{st | begin_content: true, prefix: st.prefix <> spaces(marker_width)}
    else
      st = %{st | prefix: binary_part(st.prefix, 0, max(byte_size(st.prefix) - marker_width, 0))}

      if not list.tight and Tree.next_sibling(st.tree, id) != nil,
        do: blankline(st),
        else: cr(st)
    end
  end

  @spec item_start(MDExPure.ast_node(), MDEx.List.t()) :: non_neg_integer()
  defp item_start(%MDEx.ListItem{start: start}, _list), do: start
  defp item_start(_task_item, %MDEx.List{start: start}), do: start

  @spec spaces(integer()) :: binary()
  defp spaces(count) when count > 0, do: :binary.copy(" ", count)
  defp spaces(_count), do: ""

  @spec format_description_list(state(), Tree.id(), boolean()) :: state()
  defp format_description_list(st, _id, true), do: %{st | lacks_term: [true | st.lacks_term]}

  defp format_description_list(st, id, false) do
    st = %{st | lacks_term: tl(st.lacks_term)}

    joins =
      case next_block(st, id) do
        nil ->
          false

        next ->
          case value(st, next) do
            %MDEx.DescriptionList{} -> true
            %MDEx.CodeBlock{} = code -> writes_indented_code?(st, next, code)
            _ -> false
          end
      end

    if joins do
      st = if st.begin_content, do: cr(st), else: blankline(%{st | in_tight_list_item: false})
      st |> lit("<!-- end list -->") |> blankline()
    else
      st
    end
  end

  @spec format_description_item(state(), Tree.id(), boolean()) :: state()
  defp format_description_item(st, id, true) do
    case st.tree |> Tree.children(id) |> Enum.find(&Tree.is?(st.tree, &1, MDEx.DescriptionTerm)) do
      nil ->
        st

      term ->
        [_ | rest] = st.lacks_term
        %{st | lacks_term: [st.tree |> Tree.children(term) |> Enum.all?(&empty_paragraph?(st, &1)) | rest]}
    end
  end

  defp format_description_item(st, _id, false), do: st

  @spec format_description_details(state(), Tree.id(), boolean()) :: state()
  defp format_description_details(st, id, entering) do
    item = Tree.parent(st.tree, id)
    width = max(following_html_block_indent(st, item) + 1, 2)

    if entering do
      [lacks | rest] = st.lacks_term
      st = %{st | lacks_term: [false | rest]}
      st = if lacks, do: st |> lit("&#32;") |> blankline(), else: st

      st =
        case value(st, item) do
          %MDEx.DescriptionItem{tight: true} -> %{st | need_cr: min(st.need_cr, 1)}
          _ -> st
        end

      st = lit(st, ":" <> spaces(width - 1))
      %{st | begin_content: true, prefix: st.prefix <> spaces(width)}
    else
      cr(%{st | prefix: binary_part(st.prefix, 0, byte_size(st.prefix) - width)})
    end
  end

  @spec format_heading(state(), Tree.id(), MDEx.Heading.t(), boolean()) :: state()
  defp format_heading(st, id, heading, entering) do
    setext = writes_setext?(st, heading, id)
    header_attributes = st.options.extension.header_attributes

    if entering do
      st = if setext, do: st, else: %{lit(st, String.duplicate("#", heading.level) <> " ") | no_linebreaks: true}
      st = continue_lazily(st, setext)
      %{st | begin_content: true, escape_braces: header_attributes}
    else
      st = %{st | escape_braces: false}

      st =
        if header_attributes and Analysis.attribute_parts(value(st, id)) == [] and ends_in_brace?(st, id),
          do: lit(st, " {}"),
          else: format_attributes(st, id, header_attributes, true)

      st = continue_lazily(st, false)
      st = if setext, do: st |> cr() |> lit(if(heading.level == 1, do: "===", else: "---")), else: st
      blankline(%{st | no_linebreaks: false})
    end
  end

  @spec writes_setext?(state(), MDEx.Heading.t(), Tree.id()) :: boolean()
  defp writes_setext?(st, heading, id) do
    heading.level <= 2 and Enum.any?(Tree.descendants(st.tree, id), &ends_line?(st, &1)) and not writes_nothing?(st, id)
  end

  @spec ends_line?(state(), Tree.id()) :: boolean()
  defp ends_line?(st, id) do
    case value(st, id) do
      %{__struct__: kind} when kind in [MDEx.SoftBreak, MDEx.LineBreak] ->
        true

      %{__struct__: kind, literal: literal} when kind in [MDEx.HtmlInline, MDEx.Raw, MDEx.HeexInline] ->
        String.contains?(literal, ["\r", "\n"])

      _ ->
        false
    end
  end

  @typedoc "What a code block is written from: comrak's `NodeCodeBlock` fields the writer reads."
  @type code_block :: %{fenced: boolean(), info: binary(), literal: binary()}

  @spec format_code_block(state(), Tree.id(), code_block(), boolean()) :: state()
  defp format_code_block(st, _id, _code, false), do: st

  defp format_code_block(st, id, code, true) do
    st = if follows_marker?(st, id), do: st, else: blankline(st)
    %{info: info, literal: literal} = code
    fenced_code_attributes = st.options.extension.fenced_code_attributes

    st =
      cond do
        st.callout_title_depth > 0 and code.fenced ->
          fence_byte = fence_byte(st, id, info)
          ticks = :binary.copy(<<fence_byte>>, max(3, Analysis.longest_byte_sequence(literal, fence_byte) + 1))
          st = lit(st, ticks)
          st = if first_byte(info) == fence_byte, do: lit(st, " "), else: st
          st = if info != "", do: write_title_info(st, info, false, fenced_code_attributes), else: st
          format_attributes(st, id, fenced_code_attributes, info != "")

        st.callout_title_depth > 0 ->
          st |> lit("    ") |> lit(strip_suffix(literal, "\n"))

        writes_indented_code?(st, id, code) ->
          adjoins =
            case previous_block(st, id) do
              nil ->
                false

              previous ->
                case value(st, previous) do
                  %MDEx.CodeBlock{} = previous_code -> writes_indented_code?(st, previous, previous_code)
                  %MDEx.FootnoteDefinition{} -> true
                  _ -> false
                end
            end

          st = if adjoins, do: st |> lit("<!-- end code -->") |> blankline(), else: st

          continues_quote =
            st.in_tight_list_item and
              case Tree.previous_sibling(st.tree, id) do
                nil ->
                  false

                previous ->
                  case value(st, previous) do
                    %{__struct__: kind} when kind in [MDEx.BlockQuote, MDEx.Callout] -> true
                    %MDEx.Alert{multiline: multiline} -> not multiline
                    _ -> false
                  end
              end

          st = if continues_quote, do: st |> lit(">") |> cr(), else: st
          st = lit(st, "    ")
          prefix = st.prefix
          st = lit(%{st | prefix: prefix <> "    "}, literal)
          %{st | prefix: prefix}

        true ->
          fence_byte = fence_byte(st, id, info)
          ticks = :binary.copy(<<fence_byte>>, max(3, Analysis.longest_byte_sequence(literal, fence_byte) + 1))
          st = lit(st, ticks)
          st = if first_byte(info) == fence_byte, do: lit(st, " "), else: st
          st = if info != "", do: write_title_info(st, info, false, fenced_code_attributes), else: st
          st = format_attributes(st, id, fenced_code_attributes, info != "")
          st |> cr() |> lit(literal) |> cr() |> lit(ticks)
      end

    blankline(st)
  end

  @spec strip_suffix(binary(), binary()) :: binary()
  defp strip_suffix(s, suffix) do
    if String.ends_with?(s, suffix), do: binary_part(s, 0, byte_size(s) - byte_size(suffix)), else: s
  end

  @spec writes_indented_code?(state(), Tree.id(), code_block()) :: boolean()
  defp writes_indented_code?(st, id, code) do
    %{info: info, literal: literal} = code
    render = st.options.render
    attributed = st.options.extension.fenced_code_attributes and Analysis.attributes?(value(st, id))
    size = byte_size(literal)

    fenced =
      info != "" or size <= 2 or isspace(:binary.at(literal, 0)) or follows_marker?(st, id) or
        (Tree.previous_sibling(st.tree, id) != nil and st.in_tight_list_item) or
        case previous_block(st, id) do
          nil -> false
          previous -> Tree.is?(st.tree, previous, [MDEx.CodeBlock, MDEx.DescriptionList, MDEx.FootnoteDefinition])
        end or render.prefer_fenced or attributed or
        (isspace(:binary.at(literal, size - 1)) and isspace(:binary.at(literal, size - 2)))

    Analysis.keeps_default_info_off?(value(st, id), code, st.options) or not fenced
  end

  @spec fence_byte(state(), Tree.id(), binary()) :: ?` | ?~
  defp fence_byte(st, id, info) do
    attributes = if st.options.extension.fenced_code_attributes, do: Analysis.attribute_parts(value(st, id)), else: []
    if Enum.any?([info | attributes], &String.contains?(&1, "`")), do: ?~, else: ?`
  end

  @spec format_html_block(state(), MDEx.HtmlBlock.t(), boolean()) :: state()
  defp format_html_block(st, _block, false), do: st

  defp format_html_block(st, block, true) do
    st = if st.begin_content and String.starts_with?(block.literal, "<"), do: st, else: blankline(st)
    write_raw_block(st, block.literal, if(html_block_open?(block), do: html_block_closer(block)))
  end

  @spec write_raw_block(state(), binary(), binary() | nil) :: state()
  defp write_raw_block(st, literal, closer) do
    indent = leading_count(literal, [?\s, ?\t])

    literal =
      if indent >= @code_indent or String.contains?(binary_part(literal, 0, indent), "\t"),
        do: binary_part(literal, indent, byte_size(literal) - indent),
        else: literal

    st = if st.callout_title_depth > 0, do: lit(st, strip_suffix(literal, "\n")), else: lit(st, literal)
    st = if closer != nil and precedes_swallowed_block?(st, st.node), do: st |> cr() |> lit(closer), else: st
    blankline(%{st | raw_block_open: closer != nil and ends_list_items?(st, st.node)})
  end

  @spec format_heex_block(state(), Tree.id(), MDEx.HeexBlock.t(), boolean()) :: state()
  defp format_heex_block(st, _id, _block, false), do: st

  defp format_heex_block(st, id, block, true) do
    st =
      cond do
        not st.begin_content -> blankline(st)
        follows_marker?(st, id) and heex_block_leaves_marker?(block) -> cr(st)
        true -> st
      end

    previous = previous_block(st, id)
    absorbed = previous != nil and Tree.is?(st.tree, previous, [MDEx.List, MDEx.DescriptionList])

    literal =
      if absorbed or st.callout_title_depth > 0,
        do: Strings.ltrim_space_or_tab(block.literal),
        else: block.literal

    write_raw_block(st, literal, heex_block_closer(block))
  end

  @spec format_thematic_break(state(), Tree.id(), boolean()) :: state()
  defp format_thematic_break(st, _id, false), do: st

  defp format_thematic_break(st, id, true) do
    opens_item = st.begin_content and opens_item?(st, id)
    leads_task_item = leads_tight_task_item?(st, id)
    underlines = opens_item or leads_task_item or (st.in_tight_list_item and previous_block(st, id) != nil)
    st = if opens_item or leads_task_item, do: st, else: blankline(st)
    st |> lit(if(underlines, do: "_____", else: "-----")) |> blankline()
  end

  @spec format_link_reference_definition(state(), Tree.id(), MDEx.LinkReferenceDefinition.t(), boolean()) :: state()
  defp format_link_reference_definition(st, _id, _definition, false), do: st

  defp format_link_reference_definition(st, id, definition, true) do
    previous = Tree.previous_sibling(st.tree, id)
    st = if previous != nil and absorbs_following_line?(st, previous), do: blankline(%{st | in_tight_list_item: false}), else: st
    st = lit(st, "[" <> definition.label <> "]: ")
    st = if definition.url == "", do: lit(st, "<>"), else: output(st, definition.url, false, :url)

    st = if definition.title != "", do: st |> lit(" \"") |> output(definition.title, false, :title) |> lit("\""), else: st
    st = %{st | escape_title_after_definition: definition.title == ""}
    next = Tree.next_sibling(st.tree, id)

    if next != nil and Tree.is?(st.tree, next, MDEx.LinkReferenceDefinition) and long_prefix?(st),
      do: %{cr(st) | lazy_line: true},
      else: blankline(st)
  end

  @spec leads_tight_task_item?(state(), Tree.id()) :: boolean()
  defp leads_tight_task_item?(st, block) do
    parent = Analysis.written_parent(st.tree, st.analysis.blanks, block)
    previous_block(st, block) == nil and parent != nil and Tree.is?(st.tree, parent, MDEx.TaskItem) and tight_container?(st, parent)
  end

  @spec format_paragraph(state(), boolean()) :: state()
  defp format_paragraph(st, entering) do
    st = continue_lazily(st, entering)

    prefaces_table =
      entering and
        case next_block(st, st.node) do
          nil -> false
          next -> Tree.is?(st.tree, next, MDEx.Table)
        end

    st = %{st | prefaces_table: prefaces_table}
    if entering, do: st, else: blankline(%{st | after_backtick_task_marker: false})
  end

  @spec continue_lazily(state(), boolean()) :: state()
  defp continue_lazily(st, lazily), do: %{st | lazy_continuations: lazily, lazy_line: false}

  @spec lazy_prefix?(state()) :: boolean()
  defp lazy_prefix?(st), do: st.lazy_continuations and long_prefix?(st)

  @spec long_prefix?(state()) :: boolean()
  defp long_prefix?(st), do: byte_size(st.prefix) > @lazy_prefix_threshold

  @spec lazy_indent(state()) :: binary()
  defp lazy_indent(st) do
    outer = st.prefix |> binary_part(0, min(byte_size(st.prefix), @lazy_prefix_threshold)) |> leading_count([?\s])
    if outer + @code_indent > @lazy_prefix_threshold, do: "", else: spaces(outer + @code_indent)
  end

  @spec format_text(state(), binary(), Tree.id(), boolean()) :: state()
  defp format_text(st, _literal, _id, false), do: st

  defp format_text(st, literal, id, true) do
    if literal == "|" and ends_table?(st, id) do
      lit(st, literal)
    else
      parent = Tree.parent(st.tree, id)

      in_emphasis =
        parent != nil and
          (Analysis.emphasis?(Tree.kind(st.tree, parent)) or Tree.is?(st.tree, parent, MDEx.WikiLink) or ignored_as_empty?(st, parent))

      previous = previous_content(st, id)
      next = following_content(st, id)

      if literal in ["\v", "\f"] and marks_block?(st, next) do
        lit(st, literal)
      else
        leading =
          case first_char(literal) do
            nil ->
              nil

            c ->
              if (in_emphasis and previous == nil and is_whitespace(c)) or (text_line_start(st, id) != nil and c in [?\s, ?\t, ?\v, ?\f]) or
                   (word_char?(written_char(c)) and needs_punctuation_after_seen?(st, seen_before(st, id))),
                 do: c
          end

        trailing =
          case last_char(literal) do
            nil ->
              nil

            c ->
              if (in_emphasis and next == nil and is_whitespace(c)) or (line_end?(st, id) and c in [?\s, ?\t, ?\v, ?\f]) or
                   (word_char?(written_char(c)) and needs_punctuation_before_seen?(st, seen_after(st, id))),
                 do: c
          end

        leading_size = if leading, do: byte_size(<<leading::utf8>>), else: 0
        trailing_size = if trailing, do: byte_size(<<trailing::utf8>>), else: 0
        st = if trailing != nil or (leading != nil and leading_size == byte_size(literal)), do: %{st | encoded_end: id}, else: st
        st = if leading, do: lit(st, "&##{leading};"), else: st

        if leading != nil and leading_size == byte_size(literal) do
          st
        else
          body = binary_part(literal, leading_size, byte_size(literal) - leading_size - trailing_size)
          st = format_text_body(st, id, literal, body, leading, previous)
          if trailing, do: lit(st, "&##{trailing};"), else: st
        end
      end
    end
  end

  @spec needs_punctuation_after_seen?(state(), Tree.id() | nil) :: boolean()
  defp needs_punctuation_after_seen?(_st, nil), do: false
  defp needs_punctuation_after_seen?(st, previous), do: needs_punctuation_after?(st, previous)

  @spec needs_punctuation_before_seen?(state(), Tree.id() | nil) :: boolean()
  defp needs_punctuation_before_seen?(_st, nil), do: false
  defp needs_punctuation_before_seen?(st, next), do: needs_punctuation_before?(st, next)

  @spec format_text_body(state(), Tree.id(), binary(), binary(), char() | nil, Tree.id() | nil) :: state()
  defp format_text_body(st, id, literal, body, leading, previous) do
    parent = Tree.parent(st.tree, id)

    delimits_table =
      st.options.extension.table and leading == nil and body != "" and
        (ends_continuation_line?(st, id) or (fills_header_cell?(st, id) and not String.starts_with?(body, "|"))) and
        Scanners.table_start(literal <> "\n") != nil

    {st, body} =
      if delimits_table do
        {c, size} = char_at(body, 0)
        st = st |> output("\\", true, :literal) |> output(<<c::utf8>>, true, :literal)
        {st, binary_part(body, size, byte_size(body) - size)}
      else
        {st, body}
      end

    {st, body} =
      if String.starts_with?(body, "{") and previous != nil and takes_inline_attributes?(st, previous),
        do: {output(st, "\\{", true, :literal), binary_part(body, 1, byte_size(body) - 1)},
        else: {st, body}

    {st, body} =
      if String.starts_with?(body, "^") and previous == nil and parent != nil and Tree.is?(st.tree, parent, MDEx.Image),
        do: {output(st, "\\^", true, :literal), binary_part(body, 1, byte_size(body) - 1)},
        else: {st, body}

    caret =
      if st.options.extension.ofm_block_ids and parent != nil and Tree.block?(st.tree, parent),
        do: trailing_marker_caret(body)

    case caret do
      nil ->
        output(st, body, true, :normal)

      caret ->
        st
        |> output(binary_part(body, 0, caret), true, :normal)
        |> output("\\^", true, :literal)
        |> output(binary_part(body, caret + 1, byte_size(body) - caret - 1), true, :normal)
    end
  end

  @spec trailing_marker_caret(binary()) :: non_neg_integer() | nil
  defp trailing_marker_caret(literal) do
    start = BlockIds.name_start(literal, byte_size(literal))

    with true <- start > 0 and start < byte_size(literal),
         caret = start - 1,
         ?^ <- :binary.at(literal, caret),
         c when c != nil <- last_char(binary_part(literal, 0, caret)),
         true <- is_whitespace(c) do
      caret
    else
      _ -> nil
    end
  end

  @spec first_char(binary()) :: char() | nil
  defp first_char(<<>>), do: nil
  defp first_char(s), do: s |> char_at(0) |> elem(0)

  @spec last_char(binary()) :: char() | nil
  defp last_char(<<>>), do: nil

  defp last_char(s) do
    size = byte_size(s)

    Enum.find_value(1..min(4, size), fn n ->
      case binary_part(s, size - n, n) do
        <<c::utf8>> -> c
        _ -> nil
      end
    end) || :binary.last(s)
  end

  @spec ends_table?(state(), Tree.id()) :: boolean()
  defp ends_table?(st, id) do
    parent = Tree.parent(st.tree, id)

    follows_table =
      parent != nil and
        case value(st, parent) do
          %MDEx.Paragraph{} -> true
          %MDEx.Heading{} = heading -> writes_setext?(st, heading, parent)
          _ -> false
        end and
        case previous_block(st, parent) do
          nil -> false
          previous -> Tree.is?(st.tree, previous, MDEx.Table)
        end

    follows_table and previous_content(st, id) == nil and line_end?(st, id) and
      Tree.find_sibling(st.tree, id, :next, fn sibling ->
        Enum.any?(Tree.descendants(st.tree, sibling), &Tree.is?(st.tree, &1, MDEx.SpoileredText))
      end) == nil
  end

  @spec ends_continuation_line?(state(), Tree.id()) :: boolean()
  defp ends_continuation_line?(st, id), do: text_line_start(st, id) == :continuation and line_end?(st, id)

  @spec fills_header_cell?(state(), Tree.id()) :: boolean()
  defp fills_header_cell?(st, id) do
    cell = Tree.parent(st.tree, id)
    row = cell && Tree.is?(st.tree, cell, MDEx.TableCell) && Tree.parent(st.tree, cell)

    heads =
      is_integer(row) and
        case value(st, row) do
          %MDEx.TableRow{header: true} -> true
          _ -> false
        end

    heads and previous_content(st, id) == nil and following_content(st, id) == nil
  end

  @spec text_line_start(state(), Tree.id()) :: line_start()
  defp text_line_start(st, id), do: Analysis.line_start(st.tree, st.analysis.blanks, id, &writes_line_ending?(st, &1))

  @spec writes_line_ending?(state(), Tree.id()) :: boolean()
  defp writes_line_ending?(st, line_break) do
    Enum.any?(Tree.descendants(st.tree, line_break), fn id ->
      Analysis.line_break?(st.tree, id) and not skips_soft_break?(st, id) and not writes_entity?(st, id)
    end)
  end

  @spec skips_soft_break?(state(), Tree.id()) :: boolean()
  defp skips_soft_break?(st, soft_break) do
    not st.options.render.hardbreaks and Tree.is?(st.tree, soft_break, MDEx.SoftBreak) and
      case Analysis.led_block(st.tree, st.analysis.blanks, soft_break) do
        nil -> false
        block -> not follows_task_marker?(st, block)
      end
  end

  @spec follows_task_marker?(state(), Tree.id()) :: boolean()
  defp follows_task_marker?(st, block) do
    parent = Tree.parent(st.tree, block)
    Tree.previous_sibling(st.tree, block) == nil and parent != nil and Tree.is?(st.tree, parent, MDEx.TaskItem)
  end

  @spec writes_entity?(state(), Tree.id()) :: boolean()
  defp writes_entity?(st, line_break) do
    if st.options.render.hardbreaks or Tree.is?(st.tree, line_break, MDEx.LineBreak),
      do: Analysis.ends_emphasis?(st.tree, st.analysis.blanks, line_break),
      else: Analysis.edges_emphasis?(st.tree, st.analysis.blanks, line_break)
  end

  @spec writes_backslash?(state(), Tree.id()) :: boolean()
  defp writes_backslash?(st, id), do: Tree.is?(st.tree, id, MDEx.LineBreak) and not Analysis.trails_block?(st.analysis.blanks, id)

  @spec blank_line_follows?(state(), Tree.id()) :: boolean()
  defp blank_line_follows?(st, block) do
    parent = Tree.parent(st.tree, block)

    Tree.is?(st.tree, block, MDEx.Paragraph) and
      not (next_block(st, block) != nil and parent != nil and tight_container?(st, parent)) and
      not (parent != nil and Tree.is?(st.tree, parent, MDEx.DescriptionTerm))
  end

  @spec format_line_break(state(), boolean()) :: state()
  defp format_line_break(st, false), do: st

  defp format_line_break(st, true) do
    if writes_entity?(st, st.node) do
      lit(st, "&#10;")
    else
      next = Tree.next_sibling(st.tree, st.node)
      before_block = next != nil and Tree.block?(st.tree, next)
      st = if before_block or Analysis.trails_block?(st.analysis.blanks, st.node), do: st, else: lit(st, "\\")
      st = cr(st)
      %{st | lazy_line: lazy_prefix?(st)}
    end
  end

  @spec format_soft_break(state(), boolean()) :: state()
  defp format_soft_break(%{options: %{render: %{hardbreaks: true}}} = st, entering), do: format_line_break(st, entering)
  defp format_soft_break(st, false), do: st

  defp format_soft_break(st, true) do
    cond do
      skips_soft_break?(st, st.node) ->
        st

      writes_entity?(st, st.node) ->
        lit(st, "&#10;")

      not st.no_linebreaks and st.width == 0 ->
        st = cr(st)
        %{st | lazy_line: lazy_prefix?(st)}

      true ->
        output(st, " ", true, :literal)
    end
  end

  @spec write_code_span(state(), binary()) :: state()
  defp write_code_span(st, literal) do
    literal = line_endings_to_spaces(literal)
    least = if st.after_backtick_task_marker, do: 2, else: 1
    ticks = :binary.copy("`", shortest_unused_sequence(literal, ?`, least))
    all_space = only_bytes?(literal, ?\s)
    edge_space = String.starts_with?(literal, " ") or String.ends_with?(literal, " ")
    edge_backtick = String.starts_with?(literal, "`") or String.ends_with?(literal, "`")
    pad = literal == "" or edge_backtick or (not all_space and edge_space)
    st = lit(st, ticks)
    st = if pad, do: lit(st, " "), else: st
    st = lit(st, literal)
    st = if pad, do: lit(st, " "), else: st
    lit(st, ticks)
  end

  @spec only_bytes?(binary(), byte()) :: boolean()
  defp only_bytes?(<<byte, rest::binary>>, byte), do: only_bytes?(rest, byte)
  defp only_bytes?(rest, _byte), do: rest == <<>>

  @spec line_endings_to_spaces(binary()) :: binary()
  defp line_endings_to_spaces(v) do
    if String.contains?(v, ["\r", "\n"]),
      do: v |> :binary.replace("\r\n", " ", [:global]) |> :binary.replace(["\r", "\n"], " ", [:global]),
      else: v
  end

  @spec shortest_unused_sequence(binary(), byte(), pos_integer()) :: pos_integer()
  defp shortest_unused_sequence(buffer, byte, least) do
    used = runs(buffer, byte, 0, MapSet.new())
    Stream.iterate(least, &(&1 + 1)) |> Enum.find(&(not MapSet.member?(used, &1)))
  end

  @spec runs(binary(), byte(), non_neg_integer(), MapSet.t(pos_integer())) :: MapSet.t(pos_integer())
  defp runs(<<byte, rest::binary>>, byte, current, used), do: runs(rest, byte, current + 1, used)
  defp runs(<<_other, rest::binary>>, byte, current, used), do: runs(rest, byte, 0, if(current > 0, do: MapSet.put(used, current), else: used))
  defp runs(<<>>, _byte, current, used), do: if(current > 0, do: MapSet.put(used, current), else: used)

  @spec format_code(state(), Tree.id(), binary(), boolean()) :: state()
  defp format_code(st, _id, _literal, false), do: st

  defp format_code(st, id, literal, true) do
    previous = previous_content(st, id)
    st = if previous != nil and Tree.is?(st.tree, previous, MDEx.Code), do: lit(st, "<!-- end code -->"), else: st
    st |> write_code_span(literal) |> format_attributes(id, st.options.extension.inline_code_attributes, false)
  end

  @spec format_html_inline(state(), Tree.id(), binary(), boolean()) :: state()
  defp format_html_inline(st, _id, _literal, false), do: st
  defp format_html_inline(st, id, literal, true), do: write_inline_markup(st, id, literal, Analysis.opens_heex_tag?(st.options.extension, literal))

  @spec line_start(state(), Tree.id()) :: line_start()
  defp line_start(st, id) do
    start = text_line_start(st, id)

    if st.no_linebreaks do
      parent = Tree.parent(st.tree, id)
      opens_title_paragraph = st.callout_title_depth > 0 and parent != nil and Tree.is?(st.tree, parent, MDEx.Paragraph)
      if opens_title_paragraph and start == :block, do: :block
    else
      start
    end
  end

  @spec markup_line_start(state(), Tree.id()) :: line_start()
  defp markup_line_start(st, id) do
    case line_start(st, id) do
      nil ->
        if not st.no_linebreaks and (st.need_cr > 0 or st.begin_line),
          do: if(st.begin_content, do: :block, else: :continuation)

      start ->
        start
    end
  end

  @spec following_in_block(state(), Tree.id()) :: {:ok, Tree.id()} | {:error, Tree.id() | nil}
  defp following_in_block(st, inner) do
    case following_content(st, inner) do
      nil ->
        parent = Tree.parent(st.tree, inner)
        if parent != nil and not Tree.block?(st.tree, parent), do: following_in_block(st, parent), else: {:error, parent}

      next ->
        {:ok, next}
    end
  end

  @spec write_inline_markup(state(), Tree.id(), binary(), boolean()) :: state()
  defp write_inline_markup(st, id, literal, opens_block) do
    literal = literal |> :binary.replace("\r\n", "\n", [:global]) |> :binary.replace("\r", "\n", [:global])
    lines = :binary.split(literal, "\n", [:global])
    [first_line | _] = lines
    first_line_ended = first_line <> "\n"
    start = markup_line_start(st, id)
    interrupts = opens_block or Scanners.html_block_start(first_line_ended) != nil

    alone =
      Scanners.html_block_start_7(first_line_ended) != nil and
        (byte_size(first_line) < byte_size(literal) or
           case following_in_block(st, id) do
             {:ok, next} -> Analysis.breaks?(st.tree, st.analysis.blanks, next) and not writes_backslash?(st, next)
             {:error, block} -> not (block != nil and blank_line_follows?(st, block))
           end)

    if start == :block and (interrupts or alone) do
      output(st, literal, false, :normal)
    else
      lines
      |> Enum.with_index()
      |> Enum.reduce(st, fn
        {line, 0}, st -> if start == :continuation and interrupts, do: write_indented(st, line), else: lit(st, line)
        {line, _index}, st -> st |> lit("\n") |> then(&if(may_interrupt_paragraph?(line), do: write_indented(&1, line), else: lit(&1, line)))
      end)
    end
  end

  @spec may_interrupt_paragraph?(binary()) :: boolean()
  defp may_interrupt_paragraph?(line) do
    case trim_start_whitespace(line) do
      <<?|, _::binary>> = line -> for(<<byte <- line>>, do: byte in [?|, ?-, ?:, ?\s, ?\t]) |> Enum.all?()
      <<?%, _::binary>> = line -> String.starts_with?(line, "%%")
      <<byte, _::binary>> -> isdigit(byte) or byte in ~c">#-+*_=`~<{:$["
      <<>> -> false
    end
  end

  @spec marks_block?(state(), Tree.id() | nil) :: boolean()
  defp marks_block?(_st, nil), do: false

  defp marks_block?(st, id) do
    st.options.extension.ofm_block_ids and
      case value(st, id) do
        %MDEx.BlockId{name: name} -> block_id?(name)
        _ -> false
      end
  end

  @spec block_id?(binary()) :: boolean()
  defp block_id?(name), do: name != "" and BlockIds.name_start(name, byte_size(name)) == 0

  @spec write_indented(state(), binary()) :: state()
  defp write_indented(st, literal) do
    prefix = st.prefix
    st = lit(%{st | prefix: prefix <> spaces(@code_indent)}, literal)
    %{st | prefix: prefix}
  end

  @spec format_heex_inline(state(), Tree.id(), binary(), boolean()) :: state()
  defp format_heex_inline(st, _id, _literal, false), do: st

  defp format_heex_inline(st, id, literal, true) do
    if reads_as_attributes?(st, id, literal) do
      output(st, literal, false, :normal)
    else
      [first_line | _] = :binary.split(literal, ["\r", "\n"])
      start = markup_line_start(st, id)

      case start && PhoenixHeex.opens_block(first_line, start == :continuation) do
        nil ->
          write_inline_markup(st, id, literal, false)

        {kind, scan} ->
          opens_block =
            PhoenixHeex.directive?(kind) or byte_size(first_line) < byte_size(literal) or not heex_stays_inline?(st, id, scan, first_line)

          st = %{st | tag_closes_on_line: st.tag_closes_on_line or not (opens_block or kind == "expression")}
          write_inline_markup(st, id, literal, opens_block)
      end
    end
  end

  @spec reads_as_attributes?(state(), Tree.id(), binary()) :: boolean()
  defp reads_as_attributes?(st, id, literal) do
    previous = previous_content(st, id)
    previous != nil and takes_inline_attributes?(st, previous) and Attributes.parse(literal) != nil
  end

  @spec heex_stays_inline?(state(), Tree.id(), PhoenixHeex.scan(), binary()) :: boolean()
  defp heex_stays_inline?(st, id, scan, first_line) do
    {stop, scan} = PhoenixHeex.feed(scan, first_line)
    stays_inline?(st, Tree.next_sibling(st.tree, id), stop != nil, scan)
  end

  @spec stays_inline?(state(), Tree.id() | nil, boolean(), PhoenixHeex.scan()) :: boolean()
  defp stays_inline?(_st, nil, _closed, _scan), do: false

  defp stays_inline?(st, sibling, closed, scan) do
    rest = Tree.next_sibling(st.tree, sibling)

    cond do
      empty?(st, sibling) ->
        stays_inline?(st, rest, closed, scan)

      closed ->
        case value(st, sibling) do
          %MDEx.Text{literal: text} ->
            if trim_whitespace(text) == "", do: stays_inline?(st, rest, closed, scan), else: true

          %{__struct__: kind} when kind in [MDEx.SoftBreak, MDEx.LineBreak] ->
            writes_backslash?(st, sibling)

          %{__struct__: kind, literal: literal} when kind in [MDEx.HtmlInline, MDEx.HeexInline] ->
            not String.starts_with?(literal, ["\r", "\n"])

          _ ->
            true
        end

      Enum.any?(Tree.descendants(st.tree, sibling), &ends_line?(st, &1)) ->
        false

      true ->
        case value(st, sibling) do
          %MDEx.HeexInline{literal: literal} ->
            {stop, scan} = PhoenixHeex.feed(scan, literal)
            stays_inline?(st, rest, stop != nil, scan)

          _ ->
            stays_inline?(st, rest, closed, scan)
        end
    end
  end

  @spec format_emphasis(state(), Tree.id(), boolean(), boolean()) :: state()
  defp format_emphasis(st, id, entering, strong) do
    parent = Tree.parent(st.tree, id)
    quirk = strong and st.options.render.gfm_quirks and parent != nil and Tree.is?(st.tree, parent, MDEx.Strong)
    written = not quirk and not writes_nothing?(st, id)

    {st, delim} =
      if entering do
        delim =
          cond do
            written -> emphasis_delimiter(st, id, st.after_underscores and st.need_cr == 0)
            st.emphasis_delims == [] -> ?*
            true -> hd(st.emphasis_delims)
          end

        {%{st | emphasis_delims: [delim | st.emphasis_delims]}, delim}
      else
        [delim | rest] = st.emphasis_delims
        st = %{st | emphasis_delims: rest}
        {if(written, do: %{st | last_emphasis: {id, delim}}, else: st), delim}
      end

    if written do
      st = lit(st, if(strong, do: <<delim, delim>>, else: <<delim>>))
      %{st | after_underscores: delim == ?_}
    else
      st
    end
  end

  @spec emphasis_delimiter(state(), Tree.id(), boolean()) :: char()
  defp emphasis_delimiter(st, id, after_underscores) do
    underline = st.options.extension.underline

    if underline and (Tree.is?(st.tree, id, MDEx.Strong) or after_underscores or underscore_joins?(st, id)) do
      ?*
    else
      adjoining =
        case {previous_content(st, id), st.last_emphasis} do
          {previous, {previous, delim}} when previous != nil -> delim
          _ -> nil
        end

      enclosing = if edged_emphasis(st, id) != nil and st.emphasis_delims != [], do: hd(st.emphasis_delims)

      starred =
        underline and
          case following_content(st, id) do
            nil -> false
            next -> writes_stars?(st, next) and (Tree.is?(st.tree, next, MDEx.Strong) or underscore_joins?(st, next))
          end

      taken = fn delim -> adjoining == delim or enclosing == delim or (starred and delim == ?*) end
      star_costs = holds_star?(st, id) or precedes_star?(st, id)
      underscore_costs = not takes_underscore?(st, id)

      cond do
        not taken.(?*) and not star_costs -> ?*
        not taken.(?_) and not underscore_costs -> ?_
        not taken.(?*) -> ?*
        not taken.(?_) -> ?_
        true -> ?*
      end
    end
  end

  @spec written_from(state(), Tree.id() | nil, side()) :: Tree.id() | nil
  defp written_from(_st, nil, _side), do: nil

  defp written_from(st, child, side) do
    if empty?(st, child),
      do: Tree.find_sibling(st.tree, child, if(side == :first, do: :next, else: :previous), &(not empty?(st, &1))),
      else: child
  end

  @spec underscore_joins?(state(), Tree.id()) :: boolean()
  defp underscore_joins?(st, id) do
    underlined = &Tree.is?(st.tree, &1, MDEx.Underline)
    first = written_from(st, Tree.first_child(st.tree, id), :first)
    last = written_from(st, Tree.last_child(st.tree, id), :last)

    closes_into =
      case following_content(st, id) do
        nil ->
          parent = Tree.parent(st.tree, id)

          parent != nil and
            (underlined.(parent) or (starred?(Tree.kind(st.tree, parent)) and match?([?_ | _], st.emphasis_delims)))

        next ->
          underlined.(next)
      end

    (first != nil and underlined.(first)) or (last != nil and underlined.(last)) or closes_into
  end

  @spec edged_emphasis(state(), Tree.id()) :: Tree.id() | nil
  defp edged_emphasis(st, id) do
    parent = Tree.parent(st.tree, id)

    if parent != nil and starred?(Tree.kind(st.tree, parent)) do
      strong = Tree.is?(st.tree, id, MDEx.Strong)
      like = strong == Tree.is?(st.tree, parent, MDEx.Strong)

      collides =
        case {previous_content(st, id), following_content(st, id)} do
          {nil, nil} ->
            not strong

          _ when not like ->
            false

          {nil, after_id} ->
            grandparent = Tree.parent(st.tree, parent)

            outside =
              case following_content(st, parent) do
                nil -> if grandparent != nil and Tree.block?(st.tree, grandparent), do: ?\n, else: ?*
                next -> facing_char(st, next, :first)
              end

            closer_opens?(st, id, facing_char(st, after_id, :first)) or closer_opens?(st, parent, outside)

          {_before, nil} ->
            true

          {before, _after} ->
            not whitespace?(facing_char(st, before, :last))
        end

      if collides, do: parent
    end
  end

  @spec whitespace?(char()) :: boolean()
  defp whitespace?(c) when is_whitespace(c), do: true
  defp whitespace?(_c), do: false

  @spec closer_opens?(state(), Tree.id(), char()) :: boolean()
  defp closer_opens?(st, id, next), do: not whitespace?(next) and (word_char?(next) or not word_char?(inner_char(st, id, :last)))

  @spec facing_char(state(), Tree.id(), side()) :: char()
  defp facing_char(st, id, side) do
    if Analysis.breaks?(st.tree, st.analysis.blanks, id) do
      ?\n
    else
      c =
        case value(st, id) do
          _ when side == :last and st.encoded_end == id -> ?;
          %MDEx.Text{literal: literal} -> flanking_char(st, literal, side)
          %MDEx.ShortCode{emoji: emoji} = shortcode -> if writes_shortcode?(st, id, shortcode), do: ?:, else: flanking_char(st, emoji, side)
          %{__struct__: kind, literal: literal} when kind in [MDEx.HtmlInline, MDEx.Raw] -> end_of(literal, side)
          _ -> if seen_through?(st, id), do: {:inner, inner_char(st, id, side)}
        end

      case c do
        {:inner, inner} -> inner
        nil -> ?*
        c -> written_char(c)
      end
    end
  end

  @spec end_of(binary(), side()) :: char() | nil
  defp end_of(literal, :first), do: first_char(literal)
  defp end_of(literal, :last), do: last_char(literal)

  @spec flanking_char(state(), binary(), side()) :: char() | nil
  defp flanking_char(st, literal, side) do
    case end_of(literal, side) do
      nil ->
        nil

      c ->
        if side == :last and st.options.extension.cjk_friendly_emphasis and Cjk.non_emoji_general_purpose_vs?(c) do
          size = byte_size(<<c::utf8>>)
          last_char(binary_part(literal, 0, byte_size(literal) - size)) || ?*
        else
          c
        end
    end
  end

  @spec seen_through?(state(), Tree.id()) :: boolean()
  defp seen_through?(st, id) do
    Tree.is?(st.tree, id, [MDEx.Strikethrough, MDEx.Subscript, MDEx.Highlight, MDEx.Insert]) and not writes_nothing?(st, id)
  end

  @spec seen_before(state(), Tree.id()) :: Tree.id() | nil
  defp seen_before(st, id), do: seen_beside(st, id, &previous_content/2, @merged_run_depth)

  @spec seen_after(state(), Tree.id()) :: Tree.id() | nil
  defp seen_after(st, id), do: seen_beside(st, id, &following_content/2, @merged_run_depth)

  @spec seen_beside(state(), Tree.id(), (state(), Tree.id() -> Tree.id() | nil), non_neg_integer()) :: Tree.id() | nil
  defp seen_beside(_st, _inner, _beside, 0), do: nil

  defp seen_beside(st, inner, beside, depth) do
    parent = Tree.parent(st.tree, inner)

    case beside.(st, inner) do
      nil when parent != nil -> if seen_through?(st, parent), do: seen_beside(st, parent, beside, depth - 1)
      seen -> seen
    end
  end

  @spec inner_char(state(), Tree.id(), side()) :: char()
  defp inner_char(st, id, side), do: inner_char(st, id, side, @merged_run_depth)

  @spec inner_char(state(), Tree.id(), side(), non_neg_integer()) :: char()
  defp inner_char(_st, _holder, _side, 0), do: ?a

  defp inner_char(st, holder, side, depth) do
    child =
      case side do
        :first -> written_from(st, Tree.first_child(st.tree, holder), :first)
        :last -> written_from(st, Tree.last_child(st.tree, holder), :last)
      end

    cond do
      child == nil ->
        ?*

      writes_stars?(st, child) and edged_emphasis(st, child) == nil ->
        inner_char(st, child, side, depth - 1)

      seen_through?(st, child) ->
        inner_char(st, child, side, depth - 1)

      true ->
        c = facing_char(st, child, side)
        if whitespace?(c), do: ?*, else: c
    end
  end

  @spec writes_stars?(state(), Tree.id()) :: boolean()
  defp writes_stars?(st, id), do: starred?(Tree.kind(st.tree, id)) and not writes_nothing?(st, id)

  @spec takes_underscore?(state(), Tree.id()) :: boolean()
  defp takes_underscore?(st, id) do
    before = seen_before(st, id)
    after_id = seen_after(st, id)
    not (before != nil and word_char?(facing_char(st, before, :last))) and not (after_id != nil and word_char?(facing_char(st, after_id, :first)))
  end

  @spec needs_punctuation_before?(state(), Tree.id()) :: boolean()
  defp needs_punctuation_before?(st, id) do
    written = not writes_nothing?(st, id)
    stars = writes_stars?(st, id)
    underscored = (stars and emphasis_delimiter(st, id, false) == ?_) or (written and Tree.is?(st.tree, id, MDEx.Underline))
    underscored or ((stars or writes_flanked?(st, id)) and not word_char?(inner_char(st, id, :first)))
  end

  @spec writes_flanked?(state(), Tree.id()) :: boolean()
  defp writes_flanked?(st, id) do
    Tree.is?(st.tree, id, [MDEx.Strikethrough, MDEx.Highlight, MDEx.Insert]) and not writes_nothing?(st, id) and
      not edges_strikethrough?(st, id)
  end

  @spec needs_punctuation_after?(state(), Tree.id()) :: boolean()
  defp needs_punctuation_after?(st, id) do
    case st.last_emphasis do
      {^id, delim} -> delim == ?_ or not word_char?(inner_char(st, id, :last))
      _ -> false
    end
  end

  @spec holds_star?(state(), Tree.id()) :: boolean()
  defp holds_star?(st, id) do
    st.tree
    |> Tree.children(id)
    |> Enum.any?(&(writes_stars?(st, &1) and edged_emphasis(st, &1) != nil and takes_star?(st, &1)))
  end

  @spec precedes_star?(state(), Tree.id()) :: boolean()
  defp precedes_star?(st, id) do
    case following_content(st, id) do
      nil -> false
      next -> writes_stars?(st, next) and takes_star?(st, next)
    end
  end

  @spec takes_star?(state(), Tree.id()) :: boolean()
  defp takes_star?(st, id) do
    not takes_underscore?(st, id) or
      (st.options.extension.underline and (Tree.is?(st.tree, id, MDEx.Strong) or underscore_joins?(st, id)))
  end

  @spec format_task_item(state(), Tree.id(), MDEx.TaskItem.t(), boolean()) :: state()
  defp format_task_item(st, id, task, entering) do
    parent = Tree.parent(st.tree, id)
    st = if parent != nil and Tree.is?(st.tree, parent, MDEx.List), do: format_item(st, id, entering), else: st
    symbol = first_char(task.marker)

    if entering do
      shown = symbol || ?\s
      st = lit(st, "[" <> <<shown::utf8>> <> "]")

      lead =
        case Analysis.first_block(st.tree, st.analysis.blanks, id) do
          nil -> nil
          lead -> if Tree.is?(st.tree, lead, MDEx.Paragraph), do: nil, else: lead
        end

      cond do
        lead != nil and tight_container?(st, id) and interrupts_paragraph?(st, lead) ->
          cr(%{st | in_tight_list_item: true})

        lead != nil ->
          blankline(%{st | in_tight_list_item: false})

        hangs_loosely?(st, id) or (symbol == ?` and holds_backtick_span?(st, id)) ->
          blankline(%{st | in_tight_list_item: false})

        true ->
          lit(%{st | after_backtick_task_marker: symbol == ?`}, " ")
      end
    else
      %{st | after_backtick_task_marker: false}
    end
  end

  @spec hangs_loosely?(state(), Tree.id()) :: boolean()
  defp hangs_loosely?(st, item) do
    list = Tree.parent(st.tree, item)

    unspaced =
      Tree.next_sibling(st.tree, item) == nil and Tree.find_sibling(st.tree, item, :previous, &(not ends_open?(st, &1))) == nil

    blocks = st.tree |> Tree.children(item) |> Enum.count(&(not empty_paragraph?(st, &1)))
    unspaced and blocks == 1 and list != nil and not tight_container?(st, list)
  end

  @spec ends_open?(state(), Tree.id()) :: boolean()
  defp ends_open?(st, last) do
    lists = [MDEx.List, MDEx.ListItem, MDEx.TaskItem, MDEx.DescriptionList, MDEx.DescriptionItem, MDEx.DescriptionDetails]

    case st.tree |> Tree.reverse_children(last) |> Enum.find(&(not empty_paragraph?(st, &1))) do
      nil -> false
      block -> if Tree.is?(st.tree, block, lists), do: ends_open?(st, block), else: stays_open?(st, block)
    end
  end

  @spec interrupts_paragraph?(state(), Tree.id()) :: boolean()
  defp interrupts_paragraph?(st, block) do
    case value(st, block) do
      %MDEx.List{} = list ->
        first = Tree.first_child(st.tree, block)

        (list.list_type == :bullet or list.start == 1) and first != nil and
          (Tree.is?(st.tree, first, MDEx.TaskItem) or bare_bullets(st, first) != 1)

      %MDEx.CodeBlock{fenced: fenced} ->
        fenced

      %{__struct__: kind}
      when kind in [
             MDEx.ThematicBreak,
             MDEx.BlockQuote,
             MDEx.MultilineBlockQuote,
             MDEx.Alert,
             MDEx.Callout,
             MDEx.BlockDirective,
             MDEx.MultilineComment,
             MDEx.MathBlock,
             MDEx.Subtext,
             MDEx.Table
           ] ->
        true

      %MDEx.HtmlBlock{literal: literal} ->
        [first_line | _] = :binary.split(literal, ["\r", "\n"])
        Scanners.html_block_start(trim_start_whitespace(first_line) <> "\n") != nil

      %MDEx.Heading{} = heading ->
        not writes_setext?(st, heading, block)

      %MDEx.HeexBlock{literal: literal} ->
        [first_line | _] = :binary.split(literal, ["\r", "\n"])
        first_line |> Strings.ltrim_space_or_tab() |> PhoenixHeex.opens_block(true) != nil

      _ ->
        false
    end
  end

  @spec holds_backtick_span?(state(), Tree.id()) :: boolean()
  defp holds_backtick_span?(st, item) do
    case Tree.first_child(st.tree, item) do
      nil ->
        false

      lead ->
        Enum.any?(Tree.descendants(st.tree, lead), fn id ->
          case value(st, id) do
            %MDEx.Text{} ->
              false

            %MDEx.Code{literal: literal} ->
              single_backtick_run?(literal, 0)

            %MDEx.Math{dollar_math: dollar, literal: literal} ->
              not dollar or String.contains?(literal, "`")

            %{__struct__: kind, literal: literal} when kind in [MDEx.HtmlInline, MDEx.Raw, MDEx.HeexInline] ->
              String.contains?(literal, "`")

            %{__struct__: kind, url: url, title: title} when kind in [MDEx.Link, MDEx.Image] ->
              String.contains?(url <> title, "`")

            %MDEx.WikiLink{url: url} ->
              String.contains?(url, "`")

            %MDEx.FootnoteReference{name: name} ->
              String.contains?(name, "`")

            _ ->
              false
          end
        end)
    end
  end

  @spec single_backtick_run?(binary(), non_neg_integer()) :: boolean()
  defp single_backtick_run?(<<?`, rest::binary>>, run), do: single_backtick_run?(rest, run + 1)
  defp single_backtick_run?(<<_other, rest::binary>>, run), do: run == 1 or single_backtick_run?(rest, 0)
  defp single_backtick_run?(<<>>, run), do: run == 1

  @spec format_strikethrough(state(), boolean()) :: state()
  defp format_strikethrough(st, entering) do
    st = if entering, do: st, else: %{st | strikethrough_depth: st.strikethrough_depth - 1, last_emphasis: {st.node, ?~}}
    nested = rem(st.strikethrough_depth, 2) == 1 and not st.options.extension.subscript
    st = if entering, do: %{st | strikethrough_depth: st.strikethrough_depth + 1}, else: st
    write_tildes(st, if(nested, do: "~", else: "~~"), entering)
  end

  @spec write_tildes(state(), binary(), boolean()) :: state()
  defp write_tildes(st, tildes, entering) do
    {st, written} =
      if entering do
        written = not (st.after_tildes and st.need_cr == 0) and not ends_tilde_parent?(st, st.node)
        {%{st | tildes_written: [written | st.tildes_written]}, written}
      else
        [written | rest] = st.tildes_written
        {%{st | tildes_written: rest}, written}
      end

    if written, do: %{lit(st, tildes) | after_tildes: true}, else: st
  end

  @spec ends_tilde_parent?(state(), Tree.id()) :: boolean()
  defp ends_tilde_parent?(st, id) do
    parent = Tree.parent(st.tree, id)
    parent != nil and Tree.is?(st.tree, parent, [MDEx.Strikethrough, MDEx.Subscript]) and following_content(st, id) == nil
  end

  @spec write_flanked(state(), binary(), char(), boolean()) :: state()
  defp write_flanked(st, delimiters, delim, entering) do
    st = if entering, do: st, else: %{st | last_emphasis: {st.node, delim}}
    lit(st, delimiters)
  end

  @spec caret_opens_inline_footnote?(state()) :: boolean()
  defp caret_opens_inline_footnote?(%{options: %{extension: extension}} = st) do
    next = if extension.footnotes and extension.inline_footnotes, do: following_content(st, st.node)
    next != nil and writes_bracket?(st, next)
  end

  @spec notes_inline?(state(), Tree.id()) :: boolean()
  defp notes_inline?(st, id) do
    st.options.extension.inline_footnotes and Tree.is?(st.tree, id, MDEx.Superscript) and
      (opens_bracket?(st, id, @superscript_depth) or precedes_bracket?(st, id, @superscript_depth))
  end

  @spec opens_bracket?(state(), Tree.id(), non_neg_integer()) :: boolean()
  defp opens_bracket?(_st, _inner, 0), do: true

  defp opens_bracket?(st, inner, depth) do
    case st.tree |> Tree.children(inner) |> Enum.find(&(not empty?(st, &1))) do
      nil -> false
      lead -> if Tree.is?(st.tree, lead, MDEx.Superscript), do: opens_bracket?(st, lead, depth - 1), else: writes_bracket?(st, lead)
    end
  end

  @spec precedes_bracket?(state(), Tree.id(), non_neg_integer()) :: boolean()
  defp precedes_bracket?(_st, _outer, 0), do: true

  defp precedes_bracket?(st, outer, depth) do
    parent = Tree.parent(st.tree, outer)

    case following_content(st, outer) do
      nil ->
        if parent != nil and Tree.is?(st.tree, parent, MDEx.Superscript), do: precedes_bracket?(st, parent, depth - 1), else: false

      next ->
        if Tree.is?(st.tree, next, MDEx.Superscript), do: opens_bracket?(st, next, @superscript_depth), else: writes_bracket?(st, next)
    end
  end

  @spec writes_bracket?(state(), Tree.id()) :: boolean()
  defp writes_bracket?(st, id), do: Tree.is?(st.tree, id, [MDEx.Link, MDEx.WikiLink, MDEx.FootnoteReference])

  @spec edges_strikethrough?(state(), Tree.id()) :: boolean()
  defp edges_strikethrough?(st, id) do
    parent = Tree.parent(st.tree, id)

    Tree.is?(st.tree, id, MDEx.Strikethrough) and parent != nil and Tree.is?(st.tree, parent, MDEx.Strikethrough) and
      (previous_content(st, id) == nil or following_content(st, id) == nil)
  end

  @spec format_escaped(state(), Tree.id(), escaping()) :: state()
  defp format_escaped(st, id, escaping) do
    case backslashed_char(st, id) do
      nil ->
        text = Tree.collect_text(st.tree, id)
        if escaping == :normal, do: format_text(st, text, id, true), else: output(st, text, false, escaping)

      c ->
        if custom_escapes?(st, id, c), do: lit(st, <<c>>), else: lit(st, <<?\\, c>>)
    end
  end

  @spec backslashed_char(state(), Tree.id()) :: byte() | nil
  defp backslashed_char(st, id) do
    with [child] <- Tree.children(st.tree, id),
         %MDEx.Text{literal: <<c>>} when ispunct(c) <- value(st, child),
         false <- st.options.extension.math_latex and c in [?[, ?(] do
      c
    else
      _ -> nil
    end
  end

  @spec format_link(state(), Tree.id(), MDEx.Link.t(), boolean()) :: {state(), boolean()}
  defp format_link(st, id, link, entering) do
    cond do
      ignored_as_empty?(st, id) ->
        {st, true}

      MapSet.member?(st.analysis.links_holding_links, id) ->
        st =
          if entering do
            output(st, "[", false, :normal)
          else
            st = st |> lit("\\](") |> output(link.url, false, :normal)
            st = if link.title != "", do: st |> lit(" \"") |> output(link.title, false, :normal) |> lit("\""), else: st
            lit(st, ")")
          end

        {st, true}

      true ->
        autolink =
          case Map.get(st.analysis.encoded_autolinks, id) do
            nil -> if Analysis.autolink?(st.tree, id), do: "<" <> Analysis.autolink_address(link) <> ">"
            written -> written
          end

        autolink = autolink && :binary.replace(autolink, <<0>>, "\uFFFD", [:global])
        autolink = if autolink != nil and Analysis.opens_heex_tag?(st.options.extension, autolink), do: nil, else: autolink
        start = if autolink != nil and Scanners.html_block_start(autolink) != nil, do: markup_line_start(st, id)

        cond do
          autolink != nil and start == nil and entering -> {lit(st, autolink), false}
          autolink != nil and start == :continuation and entering -> {write_indented(st, autolink), false}
          autolink != nil and start in [nil, :continuation] -> {st, true}
          entering -> {lit(st, "["), true}
          true -> {write_link_end(st, id, link), true}
        end
    end
  end

  @spec ignored_as_empty?(state(), Tree.id()) :: boolean()
  defp ignored_as_empty?(st, id) do
    Analysis.ignores_empty_links?(st.options) and Tree.is?(st.tree, id, MDEx.Link) and
      Enum.all?(Tree.children(st.tree, id), fn child ->
        case value(st, child) do
          %MDEx.Text{literal: literal} -> Strings.blank?(literal)
          _ -> Analysis.breaks(st.tree, st.analysis.blanks, child) != nil
        end
      end)
  end

  @spec write_link_end(state(), Tree.id(), %{url: binary(), title: binary()}) :: state()
  defp write_link_end(st, id, link) do
    st = if text_reads_as_wikilink?(st, id), do: lit(st, " "), else: st
    st = st |> lit("](") |> write_destination(link) |> lit(")")
    format_attributes(st, id, st.options.extension.link_attributes, false)
  end

  @spec text_reads_as_wikilink?(state(), Tree.id()) :: boolean()
  defp text_reads_as_wikilink?(st, id) do
    wikilinks_mode(st) != nil and
      case st.tree |> Tree.children(id) |> Enum.reject(&empty?(st, &1)) do
        [sole] ->
          case value(st, sole) do
            %MDEx.FootnoteReference{name: name} -> footnote_reference_label(st, name) != nil
            _ -> false
          end

        _ ->
          false
      end
  end

  @spec write_destination(state(), %{url: binary(), title: binary()}) :: state()
  defp write_destination(st, %{url: url, title: ""}), do: output(st, url, false, :url)

  defp write_destination(st, %{url: url, title: title}) do
    st = if url == "", do: lit(st, "<>"), else: output(st, url, false, :url)
    st = output(st, " \"", true, :literal)

    if String.ends_with?(title, "\\"),
      do: st |> output(binary_part(title, 0, byte_size(title) - 1), false, :title) |> lit("&#92;\""),
      else: st |> output(title, false, :title) |> lit("\"")
  end

  @spec wikilinks_mode(state()) :: :url_first | :title_first | nil
  defp wikilinks_mode(st) do
    case {st.options.extension.wikilinks_title_before_pipe, st.options.extension.wikilinks_title_after_pipe} do
      {false, false} -> nil
      {true, false} -> :title_first
      _ -> :url_first
    end
  end

  @spec output_wikilink_url(state(), binary()) :: state()
  defp output_wikilink_url(st, url) do
    held = MDExPure.Strings.ltrim_slice(url)
    leading = binary_part(url, 0, byte_size(url) - byte_size(held))
    held = MDExPure.Strings.rtrim_slice(held)
    trailing = binary_part(url, byte_size(leading) + byte_size(held), byte_size(url) - byte_size(leading) - byte_size(held))
    st = lit(st, for(<<byte <- leading>>, into: "", do: "&##{byte};"))
    st = output(st, held, false, :wikilink_url)
    lit(st, for(<<byte <- trailing>>, into: "", do: "&##{byte};"))
  end

  @spec format_wikilink(state(), Tree.id(), MDEx.WikiLink.t(), boolean()) :: {state(), boolean()}
  defp format_wikilink(st, id, wikilink, entering) do
    case wikilinks_mode(st) do
      nil ->
        st =
          if entering,
            do: lit(st, if(wikilink.embed, do: "![", else: "[")),
            else: st |> lit("](") |> output(wikilink.url, false, :url) |> lit(")")

        {st, true}

      mode ->
        format_wikilink(st, id, wikilink, entering, mode)
    end
  end

  @spec format_wikilink(state(), Tree.id(), MDEx.WikiLink.t(), boolean(), :url_first | :title_first) :: {state(), boolean()}
  defp format_wikilink(st, id, wikilink, true, mode) do
    children = Tree.children(st.tree, id)
    plain_label = Enum.all?(children, &Tree.is?(st.tree, &1, [MDEx.Text, MDEx.Escaped]))
    url = wikilink.url

    title_is_url =
      children != [] and plain_label and Tree.collect_text(st.tree, id) == url and MDExPure.Strings.trim_slice(url) == url

    st = if wikilink.embed, do: lit(st, "!"), else: st
    st = lit(st, "[[")

    if title_is_url do
      st =
        Enum.reduce(children, st, fn child, st ->
          case value(st, child) do
            %MDEx.Text{literal: text} -> output(st, text, false, :wikilink_url)
            %MDEx.Escaped{} -> format_escaped(st, child, :wikilink_url)
          end
        end)

      {lit(st, "]]"), false}
    else
      st = if st.in_table, do: st, else: %{st | custom_escape: :wikilink_title}
      st = if mode == :url_first, do: st |> output_wikilink_url(url) |> lit("|"), else: st

      if plain_label do
        {st, true}
      else
        st =
          st.tree
          |> Tree.collect_text(id)
          |> :binary.split("|", [:global])
          |> Enum.with_index()
          |> Enum.reduce(st, fn {segment, i}, st ->
            st = if i > 0, do: lit(st, "\\|"), else: st
            output(st, segment, false, :normal)
          end)

        {st |> format_wikilink(id, wikilink, false, mode) |> elem(0), false}
      end
    end
  end

  defp format_wikilink(st, _id, wikilink, false, mode) do
    st = if mode == :title_first, do: st |> lit("|") |> output_wikilink_url(wikilink.url), else: st
    st = lit(st, "]]")
    {if(st.in_table, do: st, else: %{st | custom_escape: nil}), true}
  end

  @spec format_image(state(), Tree.id(), MDEx.Image.t(), boolean()) :: state()
  defp format_image(st, _id, _image, true), do: lit(st, "![")
  defp format_image(st, id, image, false), do: write_link_end(st, id, image)

  @spec takes_inline_attributes?(state(), Tree.id()) :: boolean()
  defp takes_inline_attributes?(st, id) do
    case Tree.kind(st.tree, id) do
      MDEx.Code -> st.options.extension.inline_code_attributes
      kind when kind in [MDEx.Link, MDEx.Image] -> st.options.extension.link_attributes
      _ -> false
    end
  end

  @spec format_attributes(state(), Tree.id(), boolean(), boolean()) :: state()
  defp format_attributes(st, id, enabled, space) do
    case Analysis.attribute_parts(value(st, id)) do
      parts when not enabled or parts == [] ->
        st

      parts ->
        st = if space, do: lit(st, " "), else: st
        lit(st, "{" <> Enum.join(parts, " ") <> "}")
    end
  end

  @spec ends_in_brace?(state(), Tree.id()) :: boolean()
  defp ends_in_brace?(st, last) do
    written = fn child -> not empty?(st, child) and not Analysis.trails_block?(st.analysis.blanks, child) end

    child =
      case Tree.last_child(st.tree, last) do
        nil -> nil
        child -> if written.(child), do: child, else: Tree.find_sibling(st.tree, child, :previous, written)
      end

    if child != nil do
      ends_in_brace?(st, child)
    else
      case value(st, last) do
        %{__struct__: kind, literal: literal} when kind in [MDEx.Raw, MDEx.HtmlInline, MDEx.HeexInline] -> String.ends_with?(literal, "}")
        _ -> false
      end
    end
  end

  @spec format_shortcode(state(), Tree.id(), MDEx.ShortCode.t(), boolean()) :: state()
  defp format_shortcode(st, _id, _shortcode, false), do: st

  defp format_shortcode(st, id, shortcode, true) do
    if writes_shortcode?(st, id, shortcode),
      do: lit(st, ":" <> shortcode.code <> ":"),
      else: format_text(st, shortcode.emoji, id, true)
  end

  @spec writes_shortcode?(state(), Tree.id(), MDEx.ShortCode.t()) :: boolean()
  defp writes_shortcode?(st, id, shortcode) do
    follows_reference =
      case previous_content(st, id) do
        nil ->
          false

        previous ->
          case value(st, previous) do
            %MDEx.FootnoteReference{name: name} -> footnote_reference_label(st, name) != nil
            _ -> false
          end
      end

    st.options.extension.shortcodes and not follows_reference and Shortcodes.emoji(shortcode.code) == shortcode.emoji
  end

  @spec footnote_reference_label(state(), binary()) :: binary() | nil
  defp footnote_reference_label(st, name) do
    case Analysis.spanned_footnote_label(name, st.options.extension, st.analysis.footnote_spans) do
      nil -> nil
      label -> if MapSet.member?(st.analysis.footnote_labels, Analysis.fold(label)), do: label
    end
  end

  @spec format_table(state(), Tree.id(), boolean()) :: state()
  defp format_table(st, id, entering) do
    st = %{st | in_table: entering, no_linebreaks: entering, custom_escape: if(entering, do: :table)}
    if entering and st.begin_content and opens_item?(st, id), do: st, else: blankline(st)
  end

  @spec format_table_row(state(), Tree.id(), boolean()) :: state()
  defp format_table_row(st, _id, false), do: st

  defp format_table_row(st, id, true) do
    table = Tree.parent(st.tree, id)
    follows_marker = st.begin_content and Tree.previous_sibling(st.tree, id) == nil and table != nil and opens_item?(st, table)
    st = if follows_marker, do: st, else: cr(st)
    lit(st, "|")
  end

  @spec format_table_cell(state(), Tree.id(), boolean()) :: state()
  defp format_table_cell(st, _id, true), do: lit(st, " ")

  defp format_table_cell(st, id, false) do
    st = lit(st, " |")
    row = Tree.parent(st.tree, id)
    %MDEx.TableRow{header: header} = value(st, row)

    if header and Tree.next_sibling(st.tree, id) == nil do
      %MDEx.Table{alignments: alignments} = value(st, Tree.parent(st.tree, row))

      rule =
        for alignment <- alignments, into: "|" do
          case alignment do
            :left -> " :-- |"
            :center -> " :-: |"
            :right -> " --: |"
            _ -> " --- |"
          end
        end

      st |> cr() |> lit(rule) |> cr()
    else
      st
    end
  end

  @spec format_footnote_definition(state(), Tree.id(), binary(), boolean()) :: state()
  defp format_footnote_definition(st, id, name, entering) do
    case written_label(st, id, name) do
      nil ->
        st

      label ->
        if entering do
          st = lit(%{st | footnote_ix: st.footnote_ix + 1}, "[^" <> label <> "]:\n")
          %{st | prefix: st.prefix <> "    "}
        else
          %{st | prefix: binary_part(st.prefix, 0, byte_size(st.prefix) - 4)}
        end
    end
  end

  @spec written_label(state(), Tree.id(), binary()) :: binary() | nil
  defp written_label(st, id, name) do
    Analysis.written_footnote_definition_label(st.tree, id, name, st.options, st.analysis.footnote_spans, st.analysis.footnote_references)
  end

  @spec writes_footnote_definition?(state(), Tree.id()) :: boolean()
  defp writes_footnote_definition?(st, id) do
    case value(st, id) do
      %MDEx.FootnoteDefinition{name: name} -> written_label(st, id, name) != nil
      _ -> false
    end
  end

  @spec format_footnote_reference(state(), binary(), boolean()) :: state()
  defp format_footnote_reference(st, _name, false), do: st

  defp format_footnote_reference(st, name, true) do
    case footnote_reference_label(st, name) do
      nil -> output(st, "[^" <> name <> "]", false, :normal)
      label -> %{lit(st, "[^" <> label <> "]") | escape_after_footnote_reference: true}
    end
  end

  @spec format_math(state(), Tree.id(), MDEx.Math.t(), boolean()) :: state()
  defp format_math(st, _id, _math, false), do: st

  defp format_math(st, _id, %{dollar_math: false, literal: literal}, true), do: st |> lit("$") |> write_code_span(literal) |> lit("$")

  defp format_math(st, id, math, true) do
    literal = line_endings_to_spaces(math.literal)
    extension = st.options.extension
    display = math.display_math
    dollars = extension.math_dollars and dollar_math_holds?(literal, display, extension.math_code)
    latex = extension.math_latex and latex_math_holds?(literal, display)

    precedes_digit =
      not display and
        case following_content(st, id) do
          nil ->
            false

          next ->
            case value(st, next) do
              %MDEx.Text{literal: <<byte, _::binary>>} -> isdigit(byte)
              _ -> false
            end
        end

    use_latex = latex and (math.latex or not dollars or precedes_digit)

    {start_fence, end_fence} =
      case {display, use_latex} do
        {true, true} -> {"\\[", "\\]"}
        {false, true} -> {"\\(", "\\)"}
        {true, false} -> {"$$", "$$"}
        {false, false} -> {"$", "$"}
      end

    if use_latex or dollars do
      st = st |> lit(start_fence) |> lit(literal) |> lit(end_fence)
      %{st | after_dollar_math: end_fence == "$"}
    else
      output(st, start_fence <> literal <> end_fence, false, :normal)
    end
  end

  @spec dollar_math_holds?(binary(), boolean(), boolean()) :: boolean()
  defp dollar_math_holds?("", _display, _math_code), do: false

  defp dollar_math_holds?(literal, display, math_code) do
    size = byte_size(literal)
    first = :binary.at(literal, 0)
    last = :binary.last(literal)
    escaped = fn stop -> rem(backslashes_before(literal, stop, 0), 2) == 1 end
    dollars = for i <- 0..(size - 1), :binary.at(literal, i) == ?$, do: i

    cond do
      first == ?$ or escaped.(size) ->
        false

      display ->
        Enum.all?(dollars, fn i -> escaped.(i) or (i + 1 < size and :binary.at(literal, i + 1) != ?$) end)

      true ->
        not isspace(first) and (not math_code or first != ?`) and not isspace(last) and Enum.all?(dollars, escaped)
    end
  end

  @spec latex_math_holds?(binary(), boolean()) :: boolean()
  defp latex_math_holds?(literal, display), do: latex_math_holds?(literal, if(display, do: ?], else: ?)), 0)

  @spec latex_math_holds?(binary(), byte(), non_neg_integer()) :: boolean()
  defp latex_math_holds?(literal, closer, i) do
    size = byte_size(literal)

    cond do
      i >= size -> size > 0 and i == size
      :binary.at(literal, i) != ?\\ -> latex_math_holds?(literal, closer, i + 1)
      i + 1 < size and :binary.at(literal, i + 1) == closer -> false
      true -> latex_math_holds?(literal, closer, i + 2)
    end
  end

  @spec format_math_block(state(), Tree.id(), MDEx.MathBlock.t(), boolean()) :: state()
  defp format_math_block(st, _id, _math, false), do: st

  defp format_math_block(st, id, math, true) do
    previous = previous_block(st, id)
    absorbed = previous != nil and Tree.is?(st.tree, previous, [MDEx.List, MDEx.DescriptionList])
    fence_offset = if absorbed or follows_marker?(st, id), do: 0, else: math.fence_offset

    latex = Enum.find([math.latex, not math.latex], &math_block_holds?(st, math.literal, &1, fence_offset))
    {open, close} = MDExPure.Parser.Math.block_fences(latex == true)

    cond do
      latex == nil ->
        format_code_block(st, id, %{fenced: true, info: "math", literal: math.literal}, true)

      st.callout_title_depth > 0 ->
        lit(st, open)

      true ->
        st = if follows_marker?(st, id), do: st, else: blankline(st)
        indent = spaces(fence_offset)
        prefix = st.prefix
        st = st |> lit(indent) |> lit(open)
        st = cr(%{st | prefix: prefix <> indent})
        st = lit(st, math.literal)
        st = if math.literal != "" and not String.ends_with?(math.literal, "\n"), do: cr(st), else: st
        st = lit(st, close)
        blankline(%{st | prefix: prefix})
    end
  end

  @spec math_block_holds?(state(), binary(), latex :: boolean(), non_neg_integer()) :: boolean()
  defp math_block_holds?(st, literal, latex, fence_offset) do
    extension = st.options.extension
    {_open, close} = MDExPure.Parser.Math.block_fences(latex)

    enabled =
      if latex,
        do: extension.math_latex and extension.math_latex_block,
        else: extension.math_dollars and extension.math_dollars_block

    enabled and fence_offset <= 3 and
      not Enum.any?(:binary.split(literal, ["\r", "\n"], [:global]), fn line ->
        content = Strings.ltrim_space_or_tab(line)
        start = byte_size(st.prefix) + fence_offset

        stop =
          for <<byte <- binary_part(line, 0, byte_size(line) - byte_size(content))>>, reduce: start do
            column -> if byte == ?\t, do: column + @tab_stop - rem(column, @tab_stop), else: column + 1
          end

        fence_offset + stop - start <= 3 and MDExPure.Parser.Math.block_fence?(content, close)
      end)
  end

  @spec alert_title(atom()) :: binary()
  defp alert_title(:note), do: "Note"
  defp alert_title(:tip), do: "Tip"
  defp alert_title(:important), do: "Important"
  defp alert_title(:warning), do: "Warning"
  defp alert_title(:caution), do: "Caution"

  @spec format_alert(state(), MDEx.Alert.t(), boolean()) :: state()
  defp format_alert(%{options: %{extension: %{alerts: false}}} = st, alert, true) do
    st |> format_block_quote(true) |> output(alert.title || alert_title(alert.alert_type), false, :normal) |> blankline()
  end

  defp format_alert(%{options: %{extension: %{alerts: false}}} = st, _alert, false), do: format_block_quote(st, false)

  defp format_alert(st, alert, true) do
    default = alert_title(alert.alert_type)
    st = lit(st, "> [!" <> String.upcase(default) <> "]")
    callouts = st.options.extension.ofm_callouts
    title = alert.title || if(callouts, do: default)

    st =
      case title do
        nil ->
          st

        title ->
          space = first_char(title)

          {st, title} =
            cond do
              not callouts ->
                {lit(st, " "), title}

              String.starts_with?(title, ["+", "-"]) ->
                {lit(st, "\\"), title}

              space != nil and whitespace?(space) ->
                size = byte_size(<<space::utf8>>)
                {lit(st, "&##{space};"), binary_part(title, size, byte_size(title) - size)}

              true ->
                {st, title}
            end

          write_title_info(st, title, false, false)
      end

    st = st |> lit("\n") |> lit("> ")
    %{st | begin_content: true, prefix: st.prefix <> "> "}
  end

  defp format_alert(st, _alert, false), do: leave_quote(st)

  @spec format_callout(state(), Tree.id(), MDEx.Callout.t(), boolean()) :: state()
  defp format_callout(st, id, callout, entering) do
    cond do
      not Analysis.callout_header_holds?(callout, st.options.extension) ->
        format_block_quote(st, entering)

      entering ->
        header =
          case callout.metadata do
            nil -> "[!" <> callout.callout_type <> if(callout.callout_type == "", do: " ", else: "")
            metadata -> "[!" <> callout.callout_type <> "|" <> metadata
          end

        fold =
          case callout.fold do
            :expanded -> "+"
            :collapsed -> "-"
            _ -> ""
          end

        st = st |> lit("> ") |> lit(header <> "]" <> fold)
        st = %{st | begin_content: true, prefix: st.prefix <> "> "}
        first = Tree.first_child(st.tree, id)
        has_title = first != nil and Tree.is?(st.tree, first, MDEx.CalloutTitle)

        cond do
          has_title -> st
          st.callout_title_depth > 0 -> lit(st, " ")
          true -> cr(st)
        end

      true ->
        leave_quote(st)
    end
  end

  @spec format_callout_title(state(), Tree.id(), boolean()) :: state()
  defp format_callout_title(st, id, entering) do
    parent = Tree.parent(st.tree, id)

    transparent =
      parent != nil and
        case value(st, parent) do
          %MDEx.Callout{} = callout -> not Analysis.callout_header_holds?(callout, st.options.extension)
          _ -> false
        end

    cond do
      transparent ->
        st

      entering ->
        saved = {st.no_linebreaks, st.in_tight_list_item, st.last_breakable, st.allow_wrap, st.need_cr}

        st = %{
          st
          | callout_title_state_stack: [saved | st.callout_title_state_stack],
            callout_title_depth: st.callout_title_depth + 1,
            no_linebreaks: true,
            allow_wrap: false,
            last_breakable: 0,
            need_cr: 0
        }

        %{lit(st, " ") | begin_content: true}

      true ->
        st = %{st | callout_title_depth: st.callout_title_depth - 1}

        st =
          case st.callout_title_state_stack do
            [{no_linebreaks, tight, last_breakable, wrap, need_cr} | rest] ->
              %{
                st
                | callout_title_state_stack: rest,
                  no_linebreaks: no_linebreaks,
                  in_tight_list_item: tight,
                  last_breakable: last_breakable,
                  allow_wrap: wrap,
                  need_cr: need_cr
              }

            [] ->
              st
          end

        if st.callout_title_depth > 0, do: st, else: cr(st)
    end
  end

  @spec format_subtext(state(), boolean()) :: state()
  defp format_subtext(st, true), do: %{lit(st, "-# ") | begin_content: true, no_linebreaks: true}
  defp format_subtext(st, false), do: blankline(%{st | no_linebreaks: false})

  @spec format_block_directive(state(), Tree.id(), MDEx.BlockDirective.t(), boolean()) :: state()
  defp format_block_directive(st, id, directive, entering) do
    if unwraps?(st, id),
      do: st,
      else: format_written_directive(%{st | directive_depth: st.directive_depth + if(entering, do: 1, else: -1)}, id, directive, entering)
  end

  @spec format_written_directive(state(), Tree.id(), MDEx.BlockDirective.t(), boolean()) :: state()
  defp format_written_directive(st, id, directive, entering) do
    fence = :binary.copy(":", Map.fetch!(st.analysis.directive_fences, id))
    info = directive.info

    cond do
      entering and st.callout_title_depth > 0 ->
        %{(st |> lit(fence) |> write_title_info(info, true, false)) | begin_content: true}

      entering ->
        st = lit(st, fence)
        st = if String.starts_with?(info, ":"), do: lit(st, " "), else: st
        st = st |> write_title_info(info, false, false) |> lit("\n")
        %{st | begin_content: true}

      st.callout_title_depth == 0 ->
        st = cr(st)
        [_self | ancestors] = Tree.ancestors(st.tree, id)
        st = if Enum.any?(ancestors, &tight_container?(st, &1)), do: %{st | need_cr: min(st.need_cr, 1)}, else: st
        st |> lit(fence) |> blankline()

      true ->
        st
    end
  end

  @typedoc "A grid table cell as `grid_table.rs` lays it out: its rows and columns, end excluded, and its written lines."
  @type rect :: %{top: non_neg_integer(), left: non_neg_integer(), bottom: non_neg_integer(), right: non_neg_integer(), lines: [binary()]}

  @typedoc "The character drawn in each column of one line of a grid table; a missing key is a space, `nil` is the second column of a wide character."
  @type grid_line :: %{optional(non_neg_integer()) => binary() | nil}

  @typedoc "Where the columns and the rows of a grid table start, its width, the lines drawn with `=` and the one with the alignments."
  @type grid :: %{
          columns: [MDEx.GridTableColumn.t()],
          xs: tuple(),
          ys: tuple(),
          width: pos_integer(),
          rules: [non_neg_integer()],
          alignment_line: non_neg_integer()
        }

  @spec format_grid_table(state(), Tree.id(), MDEx.GridTable.t()) :: state()
  defp format_grid_table(st, id, table) do
    st = if st.grid_area == nil, do: %{st | grid_area: area_allowance(st)}, else: st

    {st, sections, cells} =
      st.tree
      |> Tree.children(id)
      |> Enum.with_index()
      |> Enum.reduce({st, [], []}, fn {row, r}, {st, sections, cells} ->
        %MDEx.GridTableRow{section: section} = value(st, row)

        {st, cells} =
          Enum.reduce(Tree.children(st.tree, row), {st, cells}, fn cell, {st, cells} ->
            %MDEx.GridTableCell{} = spec = value(st, cell)

            sub = %{
              new(st.tree, st.analysis, cell, st.options)
              | width: 0,
                allow_wrap: false,
                directive_depth: st.directive_depth,
                grid_area: st.grid_area
            }

            sub = format(sub, cell)
            lines = sub |> rendered() |> rust_lines() |> Enum.map(&Layout.trim_end/1) |> drop_trailing_empty()
            rect = %{top: r, left: spec.column, bottom: r + spec.rowspan, right: spec.column + spec.colspan, lines: lines}
            {%{st | grid_area: sub.grid_area}, [rect | cells]}
          end)

        {st, [section | sections], cells}
      end)

    sections = :lists.reverse(sections)
    cells = :lists.reverse(cells)
    widths = table.columns |> Enum.map(&if(&1.alignment == :none, do: max(&1.width, 1), else: max(&1.width, 3))) |> List.to_tuple()
    heights = List.to_tuple(List.duplicate(1, length(sections)))

    {widths, heights} =
      Enum.reduce(cells, {widths, heights}, fn cell, {widths, heights} ->
        widths =
          if cell.right == cell.left + 1, do: put_elem(widths, cell.left, max(elem(widths, cell.left), widest(cell.lines) + 1)), else: widths

        heights =
          if cell.bottom == cell.top + 1, do: put_elem(heights, cell.top, max(elem(heights, cell.top), length(cell.lines))), else: heights

        {widths, heights}
      end)

    {widths, heights} =
      Enum.reduce(cells, {widths, heights}, fn cell, {widths, heights} ->
        need = widest(cell.lines) + 1
        have = sum_range(widths, cell.left, cell.right) + cell.right - cell.left - 1
        widths = if have < need, do: put_elem(widths, cell.right - 1, elem(widths, cell.right - 1) + need - have), else: widths
        have = sum_range(heights, cell.top, cell.bottom) + cell.bottom - cell.top - 1
        lines = length(cell.lines)
        heights = if have < lines, do: put_elem(heights, cell.bottom - 1, elem(heights, cell.bottom - 1) + lines - have), else: heights
        {widths, heights}
      end)

    xs = offsets(widths)
    ys = offsets(heights)
    width = elem(xs, tuple_size(xs) - 1) + 1
    height = elem(ys, tuple_size(ys) - 1) + 1
    area = width * height

    if area > st.grid_area do
      format_grid_cells(st, id, cells)
    else
      st = %{st | grid_area: st.grid_area - area}
      rules = rules(sections, ys)
      grid = %{columns: table.columns, xs: xs, ys: ys, width: width, rules: rules, alignment_line: Enum.min(rules, fn -> 0 end)}
      direct_tight = direct_tight?(st, id)
      previous = Tree.previous_sibling(st.tree, id)

      indent =
        cond do
          not direct_tight -> 0
          previous != nil and Tree.is?(st.tree, previous, MDEx.GridTable) -> 3 - st.grid_table_indent
          true -> 1
        end

      st = %{st | grid_table_indent: indent}
      origin = byte_size(st.prefix) + indent
      tight = st.in_tight_list_item
      blank_before = previous != nil and (not direct_tight or absorbs?(st, previous))
      st = blankline(%{st | in_tight_list_item: not blank_before})

      {st, _pending, _active} =
        Enum.reduce(0..(height - 1), {st, cells, []}, fn y, {st, pending, active} ->
          {opened, pending} = Enum.split_while(pending, &(elem(ys, &1.top) == y))
          active = opened ++ Enum.filter(active, &(elem(ys, &1.bottom) >= y))
          {active, line} = Enum.map_reduce(active, grid_borders(grid, active, y), &place_cell_line(&1, &2, grid, y, origin))
          line = for x <- 0..(width - 1), into: "", do: Map.get(line, x, " ") || ""
          st = st |> lit(spaces(indent)) |> lit(line)
          {cr(%{st | in_tight_list_item: tight}), pending, active}
        end)

      st = blankline(st)

      if not direct_tight and Tree.next_sibling(st.tree, id) != nil,
        do: %{lit(%{st | in_tight_list_item: false}, "") | in_tight_list_item: tight},
        else: st
    end
  end

  @spec rules([atom()], tuple()) :: [non_neg_integer()]
  defp rules(sections, ys) do
    indexed = Enum.with_index(sections)
    last_head = indexed |> Enum.filter(&(elem(&1, 0) == :head)) |> List.last()
    first_foot = Enum.find(indexed, &(elem(&1, 0) == :foot))
    rules = if last_head, do: [elem(ys, elem(last_head, 1) + 1)], else: []
    if first_foot, do: [elem(ys, elem(first_foot, 1)), elem(ys, tuple_size(ys) - 1) | rules], else: rules
  end

  @spec grid_borders(grid(), [rect()], non_neg_integer()) :: grid_line()
  defp grid_borders(%{xs: xs, ys: ys} = grid, cells, y) do
    {edges, sides} = Enum.split_with(cells, &(y in [elem(ys, &1.top), elem(ys, &1.bottom)]))
    rule = if y in grid.rules, do: "=", else: "-"

    line = for cell <- sides, x <- [cell.left, cell.right], into: %{}, do: {elem(xs, x), "|"}
    line = for cell <- edges, x <- (elem(xs, cell.left) + 1)..(elem(xs, cell.right) - 1)//1, into: line, do: {x, rule}
    line = for cell <- edges, x <- [cell.left, cell.right], into: line, do: {elem(xs, x), "+"}
    if y == grid.alignment_line, do: grid_alignments(grid, line), else: line
  end

  @spec grid_alignments(grid(), grid_line()) :: grid_line()
  defp grid_alignments(%{xs: xs, width: width} = grid, line) do
    grid.columns
    |> Enum.with_index()
    |> Enum.reduce(line, fn {column, c}, line ->
      x = elem(xs, c)

      if column.alignment == :none or Map.get(line, x) != "+" do
        line
      else
        next = Enum.find((x + 1)..(width - 1)//1, &(Map.get(line, &1) == "+"))
        line = if column.alignment in [:left, :center], do: Map.put(line, x + 1, ":"), else: line
        if column.alignment in [:right, :center], do: Map.put(line, next - 1, ":"), else: line
      end
    end)
  end

  @spec place_cell_line(rect(), grid_line(), grid(), non_neg_integer(), non_neg_integer()) :: {rect(), grid_line()}
  defp place_cell_line(%{lines: [text | lines]} = cell, line, %{xs: xs, ys: ys}, y, origin) when y > elem(ys, cell.top) do
    {line, _x} =
      for <<c::utf8 <- text>>, reduce: {line, elem(xs, cell.left) + 2} do
        {line, x} ->
          span = if c == ?\t, do: @tab_stop - rem(origin + x, @tab_stop), else: MDExPure.Unicode.width(c)

          if span == 0 do
            {Map.put(line, x - 1, (Map.get(line, x - 1, " ") || "") <> <<c::utf8>>), x}
          else
            line = Map.put(line, x, <<c::utf8>>)
            {Enum.reduce((x + 1)..(x + span - 1)//1, line, &Map.put(&2, &1, nil)), x + span}
          end
      end

    {%{cell | lines: lines}, line}
  end

  defp place_cell_line(cell, line, _grid, _y, _origin), do: {cell, line}

  @spec format_grid_cells(state(), Tree.id(), [rect()]) :: state()
  defp format_grid_cells(st, id, cells) do
    tight = st.in_tight_list_item
    previous = Tree.previous_sibling(st.tree, id)
    blank_before = previous != nil and (not direct_tight?(st, id) or absorbs?(st, previous))
    st = blankline(%{st | in_tight_list_item: not blank_before})

    st =
      Enum.reduce(cells, st, fn cell, st ->
        Enum.reduce(cell.lines, blankline(st), fn
          "", st -> blankline(st)
          line, st -> cr(%{lit(st, line) | in_tight_list_item: false})
        end)
      end)

    blankline(%{st | in_tight_list_item: tight})
  end

  @spec widest([binary()]) :: non_neg_integer()
  defp widest(lines) do
    lines
    |> Enum.map(fn line -> for(<<c::utf8 <- line>>, reduce: 0, do: (sum -> sum + if(c == ?\t, do: @tab_stop, else: MDExPure.Unicode.width(c)))) end)
    |> Enum.max(fn -> 0 end)
  end

  @spec offsets(tuple()) :: tuple()
  defp offsets(sizes) do
    sizes |> Tuple.to_list() |> Enum.scan(0, &(&2 + &1 + 1)) |> then(&[0 | &1]) |> List.to_tuple()
  end

  @spec sum_range(tuple(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp sum_range(sizes, from, to), do: Enum.reduce(from..(to - 1)//1, 0, &(&2 + elem(sizes, &1)))

  @spec area_allowance(state()) :: non_neg_integer()
  defp area_allowance(st) do
    source =
      Enum.reduce(Tree.descendants(st.tree, 0), 0, fn id, sum ->
        sum +
          case value(st, id) do
            %MDEx.GridTable{columns: columns, sourcepos: %{start: {start_line, _}, end: {end_line, _}}} ->
              max(end_line - start_line + 1, 0) * (Enum.sum(for(column <- columns, do: column.width + 1)) + 1)

            %{__struct__: kind, literal: literal}
            when kind in [MDEx.Text, MDEx.HtmlInline, MDEx.Code, MDEx.CodeBlock, MDEx.HtmlBlock] ->
              byte_size(literal)

            _ ->
              0
          end
      end)

    @area_factor * source + @area_slack
  end

  @spec direct_tight?(state(), Tree.id()) :: boolean()
  defp direct_tight?(st, table) do
    parent = Tree.parent(st.tree, table)
    parent != nil and Tree.is?(st.tree, parent, [MDEx.ListItem, MDEx.TaskItem]) and tight_container?(st, parent)
  end

  @spec absorbs?(state(), Tree.id() | nil) :: boolean()
  defp absorbs?(_st, nil), do: false

  defp absorbs?(st, id) do
    case value(st, id) do
      %{__struct__: kind} when kind in [MDEx.Paragraph, MDEx.Table] ->
        true

      %MDEx.HtmlBlock{block_type: type} when type in [6, 7] ->
        true

      %MDEx.GridTable{} ->
        false

      _ ->
        last = Tree.last_child(st.tree, id)
        absorbs?(st, if(last != nil and Tree.block?(st.tree, last), do: last))
    end
  end

  @spec rust_lines(binary()) :: [binary()]
  defp rust_lines(""), do: []

  defp rust_lines(text) do
    lines = :binary.split(text, "\n", [:global])
    lines = if List.last(lines) == "", do: Enum.drop(lines, -1), else: lines
    Enum.map(lines, &strip_suffix(&1, "\r"))
  end

  @spec drop_trailing_empty([binary()]) :: [binary()]
  defp drop_trailing_empty(lines), do: lines |> :lists.reverse() |> Enum.drop_while(&(&1 == "")) |> :lists.reverse()

  @spec value(state(), Tree.id()) :: MDExPure.ast_node()
  defp value(st, id), do: Tree.value(st.tree, id)

  @spec following_content(state(), Tree.id()) :: Tree.id() | nil
  defp following_content(st, id), do: Analysis.following_content(st.tree, st.analysis.blanks, id)

  @spec previous_content(state(), Tree.id()) :: Tree.id() | nil
  defp previous_content(st, id), do: Analysis.previous_content(st.tree, st.analysis.blanks, id)

  @spec previous_block(state(), Tree.id()) :: Tree.id() | nil
  defp previous_block(st, id), do: Analysis.previous_block(st.tree, st.analysis.blanks, id)

  @spec next_block(state(), Tree.id()) :: Tree.id() | nil
  defp next_block(st, id), do: Analysis.next_block(st.tree, st.analysis.blanks, id)

  @spec empty?(state(), Tree.id()) :: boolean()
  defp empty?(st, id), do: Analysis.empty?(st.tree, st.analysis.blanks, id)

  @spec empty_paragraph?(state(), Tree.id()) :: boolean()
  defp empty_paragraph?(st, id), do: Analysis.empty_paragraph?(st.tree, st.analysis.blanks, id)

  @spec writes_nothing?(state(), Tree.id()) :: boolean()
  defp writes_nothing?(st, id), do: Analysis.writes_nothing?(st.tree, st.analysis.blanks, id)

  @spec line_end?(state(), Tree.id()) :: boolean()
  defp line_end?(st, id), do: Analysis.line_end?(st.tree, st.analysis.blanks, id)

  @spec follows_marker?(state(), Tree.id()) :: boolean()
  defp follows_marker?(st, id), do: Analysis.marked_item(st.tree, st.analysis.blanks, id) != nil

  @spec unwraps?(state(), Tree.id()) :: boolean()
  defp unwraps?(st, id), do: Analysis.unwraps?(st.analysis.blanks, id)

  @spec starred?(module()) :: boolean()
  defp starred?(kind), do: kind in [MDEx.Emph, MDEx.Strong]

  @spec tight_container?(state(), Tree.id()) :: boolean()
  defp tight_container?(st, id) do
    parent = Tree.parent(st.tree, id)

    case value(st, id) do
      %MDEx.List{tight: tight} ->
        tight

      %MDEx.DescriptionItem{tight: tight} ->
        tight

      %{__struct__: kind} when kind in [MDEx.ListItem, MDEx.TaskItem, MDEx.DescriptionDetails] ->
        parent != nil and tight_container?(st, parent)

      _ ->
        false
    end
  end

  @spec ends_in_paragraph?(state(), Tree.id()) :: boolean()
  defp ends_in_paragraph?(st, block) do
    case Tree.last_child(st.tree, block) do
      nil -> false
      child -> Tree.is?(st.tree, child, MDEx.Paragraph) or (Tree.block?(st.tree, child) and ends_in_paragraph?(st, child))
    end
  end

  @spec opens_item?(state(), Tree.id()) :: boolean()
  defp opens_item?(st, id) do
    Tree.is?(st.tree, Analysis.written_parent(st.tree, st.analysis.blanks, id), MDEx.ListItem)
  end

  @spec absorbs_following_line?(state(), Tree.id()) :: boolean()
  defp absorbs_following_line?(st, id) do
    case value(st, id) do
      %{__struct__: kind} when kind in [MDEx.Paragraph, MDEx.Table] ->
        true

      %MDEx.HtmlBlock{block_type: type} ->
        type >= 6

      _ ->
        case Tree.last_child(st.tree, id) do
          nil -> false
          last -> absorbs_following_line?(st, last)
        end
    end
  end

  @spec stays_open?(state(), Tree.id()) :: boolean()
  defp stays_open?(st, id) do
    case value(st, id) do
      %MDEx.HtmlBlock{} = block -> html_block_open?(block)
      %MDEx.HeexBlock{} = block -> heex_block_closer(block) != nil
      _ -> false
    end
  end

  @spec starts_after_blank_line?(MDExPure.ast_node()) :: boolean()
  defp starts_after_blank_line?(%MDEx.HtmlBlock{literal: literal}), do: not String.starts_with?(literal, "<")
  defp starts_after_blank_line?(%MDEx.HeexBlock{} = block), do: heex_block_leaves_marker?(block)
  defp starts_after_blank_line?(_node), do: false

  @spec heex_block_leaves_marker?(MDEx.HeexBlock.t()) :: boolean()
  defp heex_block_leaves_marker?(block), do: String.starts_with?(block.literal, [" ", "\t"])

  @spec heex_block_closer(MDEx.HeexBlock.t()) :: binary() | nil
  defp heex_block_closer(%MDEx.HeexBlock{literal: literal}) do
    literal = Strings.ltrim_space_or_tab(literal)

    with {_kind, scan} <- PhoenixHeex.open(literal) do
      literal
      |> :binary.split(["\r", "\n"], [:global])
      |> Enum.reduce_while(scan, fn line, scan ->
        case PhoenixHeex.feed(scan, Strings.ltrim_space_or_tab(line)) do
          {nil, scan} -> {:cont, scan}
          {_stop, _scan} -> {:halt, nil}
        end
      end)
      |> then(&(&1 && PhoenixHeex.closer(&1)))
    end
  end

  @spec html_block_open?(MDEx.HtmlBlock.t()) :: boolean()
  defp html_block_open?(%MDEx.HtmlBlock{block_type: type, literal: literal}) do
    last_line = literal |> rust_lines() |> List.last() || ""

    case type do
      1 -> not Scanners.html_block_end_1(last_line)
      2 -> not Scanners.html_block_end_2(last_line)
      3 -> not Scanners.html_block_end_3(last_line)
      4 -> not Scanners.html_block_end_4(last_line)
      5 -> not Scanners.html_block_end_5(last_line)
      _ -> false
    end
  end

  @spec html_block_closer(MDEx.HtmlBlock.t()) :: binary()
  defp html_block_closer(%MDEx.HtmlBlock{block_type: 1, literal: literal}) do
    <<_open, rest::binary>> = trim_start_whitespace(literal) <> " "
    "</" <> take_alpha(rest, "") <> ">"
  end

  defp html_block_closer(%MDEx.HtmlBlock{block_type: 2}), do: "-->"
  defp html_block_closer(%MDEx.HtmlBlock{block_type: 3}), do: "?>"
  defp html_block_closer(%MDEx.HtmlBlock{block_type: 4}), do: ">"
  defp html_block_closer(%MDEx.HtmlBlock{}), do: "]]>"

  @spec take_alpha(binary(), binary()) :: binary()
  defp take_alpha(<<byte, rest::binary>>, acc) when isalpha(byte), do: take_alpha(rest, <<acc::binary, byte>>)
  defp take_alpha(_rest, acc), do: acc

  @spec precedes_swallowed_block?(state(), Tree.id()) :: boolean()
  defp precedes_swallowed_block?(st, id) do
    parent = Tree.parent(st.tree, id)

    cond do
      precedes_written_block?(st, id) -> true
      parent == nil -> false
      unwraps?(st, parent) -> precedes_swallowed_block?(st, parent)
      true -> Tree.is?(st.tree, parent, MDEx.BlockDirective)
    end
  end

  @spec precedes_written_block?(state(), Tree.id()) :: boolean()
  defp precedes_written_block?(st, id) do
    Tree.find_sibling(st.tree, id, :next, fn next ->
      empty =
        empty_paragraph?(st, next) or (Tree.is?(st.tree, next, MDEx.FootnoteDefinition) and Tree.first_child(st.tree, next) == nil)

      not empty and not writes_footnote_definition?(st, next)
    end) != nil
  end

  @spec starts_line_safely?(binary()) :: boolean()
  defp starts_line_safely?(<<>>), do: false

  defp starts_line_safely?(<<first, _::binary>> = rest) do
    longest =
      cond do
        worded?(first) -> :safe
        first in ~c"\\&()\"',.;?/!@]^" -> :safe
        first in ~c"*_-+=#|[" -> :infinity
        first in ~c"`~:" -> 2
        first in ~c"$%" -> 1
        true -> :unsafe
      end

    case longest do
      :safe ->
        true

      :unsafe ->
        false

      longest ->
        run = leading_count(rest, [first])

        (longest == :infinity or run <= longest) and
          case rest do
            <<_::binary-size(^run), byte, _::binary>> -> worded?(byte) or isdigit(byte)
            _ -> false
          end
    end
  end

  @spec worded?(byte()) :: boolean()
  defp worded?(byte), do: isalpha(byte) or byte >= 0x80

  @spec word_char?(char()) :: boolean()
  defp word_char?(c), do: not whitespace?(c) and not MDExPure.Unicode.punctuation?(c)

  @spec written_char(char()) :: char()
  defp written_char(0), do: 0xFFFD
  defp written_char(c), do: c

  @spec trim_start_whitespace(binary()) :: binary()
  defp trim_start_whitespace(<<c::utf8, rest::binary>>) when is_whitespace(c), do: trim_start_whitespace(rest)
  defp trim_start_whitespace(s), do: s

  @spec trim_end_whitespace(binary()) :: binary()
  defp trim_end_whitespace(s) do
    case last_char(s) do
      c when is_integer(c) and is_whitespace(c) -> trim_end_whitespace(binary_part(s, 0, byte_size(s) - byte_size(<<c::utf8>>)))
      _ -> s
    end
  end

  @spec trim_whitespace(binary()) :: binary()
  defp trim_whitespace(s), do: s |> trim_start_whitespace() |> trim_end_whitespace()

  @spec minimize(binary(), MDEx.Options.t()) :: binary()
  defp minimize(text, options) do
    ixs = for {ix, 1} <- :binary.matches(text, "\\"), do: ix

    if length(ixs) * byte_size(text) > @minimize_budget do
      text
    else
      document = parsed_values(text, options)

      {minimized, _adjust} =
        Enum.reduce(ixs, {text, 0}, fn ix, {current, adjust} ->
          at = ix - adjust
          candidate = binary_part(current, 0, at) <> binary_part(current, at + 1, byte_size(current) - at - 1)
          if parsed_values(candidate, options) == document, do: {candidate, adjust + 1}, else: {current, adjust}
        end)

      minimized
    end
  end

  @typedoc "A node without its source position."
  @type node_value :: %{required(atom()) => term()}

  @spec parsed_values(binary(), MDEx.Options.t()) :: node_value()
  defp parsed_values(text, options), do: text |> Blocks.parse(options) |> node_value()

  @spec node_value(MDExPure.ast_node()) :: node_value()
  defp node_value(%{nodes: nodes} = node), do: %{Map.delete(node, :sourcepos) | nodes: Enum.map(nodes, &node_value/1)}
  defp node_value(node), do: Map.delete(node, :sourcepos)
end
