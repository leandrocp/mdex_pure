defmodule MDExPure.Parser.Inlines do
  @moduledoc false

  # Port of comrak 1.4.0's src/parser/inlines.rs for CommonMark with default
  # options, of `parse_inlines`, `postprocess_text_nodes` and
  # `parse_reference_inline` in src/parser/mod.rs, and of `RefMap`.
  #
  # comrak appends nodes to a mutable tree and keeps the delimiters in a doubly
  # linked list beside it. Here the inlines of the innermost open bracket are a
  # reversed list of tokens, and each open bracket keeps the list of the scope
  # around it:
  #
  #   {:text, sourcepos, literal}
  #   {:delim, start, stop, byte, can_open, can_close, line, base}   a run of "*" or "_"
  #   {:node, struct}
  #   {:splice, tokens}                                              the tokens of a bracket that did not become a link
  #
  # `start` and `stop` are byte offsets into the subject, `stop` exclusive. The
  # byte at offset `n` of a delimiter run is at column `n + 1 + base` of `line`.
  #
  # Source positions are computed as comrak computes them, from the `line`,
  # `column_offset` and `line_offset` of the subject at the time a node is made
  # (`sourcepos/3` is comrak's `Subject::make_inline`), so that they are comrak's
  # also where they are not what one would expect.
  #
  # A bracket that closes as a link runs `process_emphasis/1` over its own
  # tokens, which are the delimiters comrak finds above `stack_bottom`.

  import Bitwise, only: [>>>: 2]
  import MDExPure.Strings, only: [ispunct: 1, isspace: 1, is_whitespace: 1]

  alias MDExPure.{
    Code,
    CommentInline,
    Emph,
    Entity,
    Escaped,
    EscapedTag,
    HeexInline,
    Highlight,
    HtmlInline,
    Image,
    Insert,
    LineBreak,
    Link,
    Scanners,
    SoftBreak,
    Sourcepos,
    SpoileredText,
    Strikethrough,
    Strings,
    Strong,
    Subscript,
    Superscript,
    Underline,
    WikiLink
  }

  alias MDExPure.{Math, ShortCode, Text, Unicode}
  alias MDExPure.Parser.{Attributes, Autolink, BlockIds, Cjk, Comments, InlineFootnotes, PhoenixHeex, Shortcodes, Spx, Table, Wikilink}
  alias MDExPure.Parser.Math, as: MathScan

  @maxbackticks 80
  @max_inline_footnote_depth 5
  @max_link_label_length 1000

  # The fields of comrak's `Subject` that default options use. `brackets` holds
  # `{image, position, bracket_after, opener, tokens}`, innermost first: `opener`
  # is the "[" or "![" text token and `tokens` the scope around the bracket.
  # An `unclosed_*` field is the offset from which no opener of that kind has a closer.
  #
  # `line` is the line of the document the parser is on and `block_line` the
  # first line of the block. `line_offsets` holds, per line of the block, the
  # bytes the block phase took from its start, and `crlf_lines` the lines of
  # the document that end in "\r\n".
  defstruct [
    :input,
    :len,
    :refmap,
    :line,
    :block_line,
    :line_offsets,
    :crlf_lines,
    :special,
    column_offset: 0,
    line_offset: 0,
    smart: false,
    keeps_escaped: false,
    ignore_empty_links: false,
    strikethrough: false,
    subscript: false,
    superscript: false,
    highlight: false,
    insert: false,
    spoiler: false,
    underline: false,
    cjk_friendly_emphasis: false,
    math_dollars: false,
    math_code: false,
    ofm_comments: false,
    math_latex: false,
    wikilinks: nil,
    wikilink_embeds: false,
    skip: [],
    before_char_walk: {0, 0},
    two_before_char_walk: {0, 0},
    after_char_walk: nil,
    autolink: false,
    shortcodes: false,
    phoenix_heex: false,
    heex_marks: nil,
    inline_code_attributes: false,
    link_attributes: false,
    rejected_attribute_openers: MapSet.new(),
    relaxed_autolinks: false,
    autolink_state: nil,
    post: false,
    escaped_pipes: {},
    footnotes: nil,
    inline_footnotes: false,
    footnote_depth: 0,
    bracket_closers: nil,
    brackets: [],
    depth: 0,
    dead_link_openers: 0,
    backticks: %{},
    scanned_for_backticks: false,
    unclosed_cdata: nil,
    unclosed_declaration: nil,
    unclosed_pi: nil,
    unclosed_comment: nil,
    unclosed_latex_inline: nil,
    unclosed_latex_display: nil
  ]

  @typedoc "A byte offset into the input of an inline parse."
  @type offset :: non_neg_integer()

  @typedoc "A line and a column of the document, both counted from 1."
  @type position :: {line :: pos_integer(), column :: integer()}

  @typedoc "A link reference definition in the reference map, with the bytes its destination and title take once expanded."
  @type link_reference :: %{url: binary(), title: binary(), size: non_neg_integer()}

  @typedoc """
  What the inline parses of a document share: the link reference definitions by
  normalized label and the bytes of them expanded so far, as in comrak's
  `RefMap`, and its `FootnoteDefs`, which is the number of the next inline
  footnote and the definitions made for the ones read so far, last first.
  """
  @type refmap :: %{
          map: %{optional(binary()) => link_reference()},
          max_ref_size: non_neg_integer(),
          ref_size: non_neg_integer(),
          footnote_next: pos_integer(),
          footnote_defs: [MDExPure.FootnoteDefinition.t()]
        }

  @typedoc "A link reference definition as `parse_reference_inline/1` reads it, with the label as written."
  @type definition :: %{label: binary(), url: binary(), title: binary()}

  @typedoc "An inline node, or a block the inline phase makes in place of a text (a task item marker)."
  @type inline :: MDExPure.ast_node()

  @typedoc "A node whose source positions `MDExPure.Parser.Table.restore/2` leaves as they are."
  @type restored :: {:restored, inline()}

  @typedoc "The marker of a task list item, and the column the text after it starts on or `nil` when there is none."
  @type task_marker :: {:task, marker :: binary(), column :: pos_integer() | nil}

  @typedoc "An element of what `parse_inlines/4` returns: a node, restored or not, or the task marker in front of them."
  @type parsed :: inline() | restored() | task_marker()

  @typedoc "The comrak options as maps: the keys the inline phase reads are booleans, the other ones are for other phases."
  @type comrak_options :: %{
          extension: %{
            optional(:strikethrough) => boolean(),
            optional(:autolink) => boolean(),
            optional(:shortcodes) => boolean(),
            optional(:phoenix_heex) => boolean(),
            optional(:subscript) => boolean(),
            optional(:superscript) => boolean(),
            optional(:highlight) => boolean(),
            optional(:insert) => boolean(),
            optional(:spoiler) => boolean(),
            optional(:underline) => boolean(),
            optional(:cjk_friendly_emphasis) => boolean(),
            optional(:math_dollars) => boolean(),
            optional(:math_code) => boolean(),
            optional(:ofm_comments) => boolean(),
            optional(:inline_footnotes) => boolean(),
            optional(:ofm_block_ids) => boolean(),
            optional(:math_latex) => boolean(),
            optional(:wikilinks_title_before_pipe) => boolean(),
            optional(:wikilinks_title_after_pipe) => boolean(),
            optional(:wikilinks_ignore_embeds) => boolean(),
            optional(:inline_code_attributes) => boolean(),
            optional(:link_attributes) => boolean(),
            optional(atom()) => term()
          },
          parse: %{
            optional(:smart) => boolean(),
            optional(:relaxed_autolinks) => boolean(),
            optional(:relaxed_tasklist_matching) => boolean(),
            optional(:escaped_char_spans) => boolean(),
            optional(atom()) => term()
          },
          render: %{
            optional(:escaped_char_spans) => boolean(),
            optional(:ignore_empty_links) => boolean(),
            optional(atom()) => term()
          }
        }

  @typedoc "A byte that `get_before_char/4` and `get_after_char/5` skip: one of a delimiter that is neither punctuation nor a letter to its neighbours."
  @type skip_byte :: ?~ | ?= | ?+

  @typedoc "The normalized labels of the footnote definitions of a document."
  @type footnotes :: MapSet.t(binary())

  @typedoc "What `options/1` returns. `MDExPure.Parser.Blocks` adds `:footnotes`, which is `nil` without the footnotes extension."
  @type options :: %{
          required(:special) => :binary.cp(),
          required(:shortcodes) => boolean(),
          required(:phoenix_heex) => boolean(),
          required(:inline_code_attributes) => boolean(),
          required(:link_attributes) => boolean(),
          required(:smart) => boolean(),
          required(:strikethrough) => boolean(),
          required(:subscript) => boolean(),
          required(:superscript) => boolean(),
          required(:highlight) => boolean(),
          required(:insert) => boolean(),
          required(:spoiler) => boolean(),
          required(:underline) => boolean(),
          required(:cjk_friendly_emphasis) => boolean(),
          required(:math_dollars) => boolean(),
          required(:math_code) => boolean(),
          required(:ofm_comments) => boolean(),
          required(:inline_footnotes) => boolean(),
          required(:ofm_block_ids) => boolean(),
          required(:math_latex) => boolean(),
          required(:wikilinks) => Wikilink.mode() | nil,
          required(:wikilink_embeds) => boolean(),
          required(:skip) => [skip_byte()],
          required(:autolink) => boolean(),
          required(:relaxed_autolinks) => boolean(),
          required(:relaxed_tasklist_matching) => boolean(),
          required(:keeps_escaped) => boolean(),
          required(:ignore_empty_links) => boolean(),
          optional(:footnotes) => footnotes() | nil
        }

  @typedoc "A tuple with one `non_neg_integer()` per line of a block: the bytes the block phase took from the start of the line."
  @type line_offsets :: tuple()

  @typedoc "The lines of the document that end in CR LF, as keys."
  @type crlf_lines :: %{optional(pos_integer()) => true}

  @typedoc "Where a task marker is looked for: at the start of a list item or as the whole of a table cell."
  @type task_kind :: :item | :cell

  @typedoc "Where the content of a block is in the document, the pipes of it that had a backslash and the task marker to look for."
  @type block :: %{
          required(:line) => pos_integer(),
          required(:offsets) => line_offsets(),
          required(:crlf_lines) => crlf_lines(),
          optional(:escaped_pipes) => [position()],
          optional(:task) => task_kind() | nil
        }

  @typep quote_byte :: ?" | ?'

  @typep emphasis_byte :: ?* | ?_ | ?~ | ?= | ?+ | ?^ | ?|

  @typep text_token :: {:text, Sourcepos.t(), binary()}

  @typep escaped_token :: {:escaped, Sourcepos.t(), binary()}

  @typep delim_token ::
           {:delim, start :: offset(), stop :: offset(), emphasis_byte() | quote_byte(), can_open :: boolean(), can_close :: boolean(),
            line :: pos_integer(), base :: integer()}

  @typep quote_token :: {:quote, position :: offset(), Sourcepos.t(), quote_byte(), can_close :: boolean()}

  @typep node_token :: {:node, inline()}

  @typep scanned_token :: text_token() | escaped_token() | delim_token() | node_token()

  @typep token :: scanned_token() | {:splice, [token()]}

  @typep resolved_token :: text_token() | escaped_token() | quote_token() | node_token()

  @typep bracket :: {image :: boolean(), position :: offset(), bracket_after :: boolean(), opener :: text_token(), outer :: [token()]}

  @typep walk :: {offset(), offset()}

  @typep autolink_match :: (binary(), offset(), boolean(), Autolink.state() -> {Autolink.match() | nil, Autolink.state()})

  @typep backticks :: %{optional(pos_integer()) => offset()}

  @typep unclosed_field ::
           :unclosed_cdata | :unclosed_declaration | :unclosed_pi | :unclosed_comment | :unclosed_latex_inline | :unclosed_latex_display

  @typep t :: %__MODULE__{
           input: binary(),
           len: non_neg_integer(),
           refmap: refmap(),
           line: pos_integer(),
           block_line: pos_integer(),
           line_offsets: line_offsets(),
           crlf_lines: crlf_lines(),
           special: :binary.cp(),
           column_offset: integer(),
           line_offset: non_neg_integer(),
           smart: boolean(),
           keeps_escaped: boolean(),
           ignore_empty_links: boolean(),
           strikethrough: boolean(),
           subscript: boolean(),
           superscript: boolean(),
           highlight: boolean(),
           insert: boolean(),
           spoiler: boolean(),
           underline: boolean(),
           cjk_friendly_emphasis: boolean(),
           math_dollars: boolean(),
           math_code: boolean(),
           ofm_comments: boolean(),
           math_latex: boolean(),
           wikilinks: Wikilink.mode() | nil,
           wikilink_embeds: boolean(),
           skip: [skip_byte()],
           before_char_walk: walk(),
           two_before_char_walk: walk(),
           after_char_walk: walk() | nil,
           autolink: boolean(),
           shortcodes: boolean(),
           phoenix_heex: boolean(),
           heex_marks: PhoenixHeex.marks() | nil,
           inline_code_attributes: boolean(),
           link_attributes: boolean(),
           rejected_attribute_openers: Attributes.rejected(),
           relaxed_autolinks: boolean(),
           autolink_state: Autolink.state(),
           post: boolean(),
           escaped_pipes: Table.positions(),
           footnotes: footnotes() | nil,
           inline_footnotes: boolean(),
           footnote_depth: non_neg_integer(),
           bracket_closers: %{optional(offset()) => offset()} | nil,
           brackets: [bracket()],
           depth: non_neg_integer(),
           dead_link_openers: non_neg_integer(),
           backticks: backticks(),
           scanned_for_backticks: boolean(),
           unclosed_cdata: offset() | nil,
           unclosed_declaration: offset() | nil,
           unclosed_pi: offset() | nil,
           unclosed_comment: offset() | nil,
           unclosed_latex_inline: offset() | nil,
           unclosed_latex_display: offset() | nil
         }

  @typep step :: {t(), offset(), [token()]}

  @typep handler :: (t(), offset(), [token()] -> step())

  @typep closer_scan(len) :: (-> {:closed, len} | :unclosed | :unopened)

  @typep math_scan :: {t(), nil} | {t(), Math.t(), offset()}

  @typep spanning_node ::
           Code.t() | MDExPure.FootnoteReference.t() | HeexInline.t() | HtmlInline.t() | Image.t() | Link.t() | Math.t() | WikiLink.t()

  @typep attributed_node :: Code.t() | Image.t() | Link.t()

  @typep opener ::
           {emphasis_byte(), position :: offset(), length :: pos_integer(), count :: pos_integer(), start :: offset(), can_close :: boolean(),
            line :: pos_integer(), base :: integer()}

  @typep closer ::
           {emphasis_byte(), position :: offset(), length :: pos_integer(), count :: pos_integer(), can_open :: boolean(), line :: pos_integer(),
            base :: integer()}

  @typep entry :: {opener(), [resolved_token()]}

  @typep openers_bottom :: %{optional({emphasis_byte(), can_open :: boolean(), 0..2}) => offset()}

  @typep post :: {relaxed :: boolean() | nil, Table.positions()}

  @typep task :: {task_kind(), relaxed_matching :: boolean()}

  @typep quotes :: %{
           required(?") => [offset()],
           required(?') => [offset()],
           required(:left) => %{optional(offset()) => true},
           required(:post) => post() | nil,
           required(:task) => task() | nil,
           required(:strikethrough) => boolean(),
           required(:subscript) => boolean(),
           required(:underline) => boolean()
         }

  @typep emphasis_state :: {[entry()], bottom :: [resolved_token()], openers_bottom(), quotes()}

  @typep text_part :: {Sourcepos.t(), literal :: binary()}

  @typep task_result :: {task_marker() | nil, [inline()]}

  @typep destination :: {url :: binary(), bytes :: non_neg_integer()}

  ## Reference map

  @doc """
  An empty reference map. `max_ref_size` is what comrak's `Parser::parse` sets:
  the byte size of the document or `MAX_REF_SIZE_FLOOR`, whichever is larger.
  """
  @spec new_refmap(non_neg_integer()) :: refmap()
  def new_refmap(max_ref_size), do: %{map: %{}, max_ref_size: max_ref_size, ref_size: 0, footnote_next: 1, footnote_defs: []}

  @doc """
  Adds a link reference definition under its normalized label. The first definition of a label wins.
  """
  @spec refmap_insert(refmap(), binary(), binary(), binary()) :: refmap()
  def refmap_insert(%{map: map} = refmap, normalized_label, url, title) do
    reference = %{url: url, title: title, size: size_with_nul_replaced(url) + size_with_nul_replaced(title)}
    %{refmap | map: Map.put_new(map, normalized_label, reference)}
  end

  # The size once every NUL is U+FFFD, which takes two bytes more.
  @spec size_with_nul_replaced(binary()) :: non_neg_integer()
  defp size_with_nul_replaced(s), do: byte_size(s) + 2 * length(:binary.matches(s, <<0>>))

  # The references a document expands are limited to `max_ref_size` bytes in
  # total, so the count goes from one inline parse to the next.
  @spec lookup(refmap(), binary()) :: {link_reference(), refmap()} | nil
  defp lookup(%{map: map, max_ref_size: max_ref_size, ref_size: ref_size} = refmap, label) do
    case map do
      %{^label => %{size: size} = reference} when size <= max_ref_size - ref_size -> {reference, %{refmap | ref_size: ref_size + size}}
      _ -> nil
    end
  end

  @doc """
  The options the inline phase reads, from `[extension: _, parse: _, render: _]` as maps.
  """
  @spec options(comrak_options()) :: options()
  def options(%{extension: extension, parse: parse, render: render}) do
    smart = Map.get(parse, :smart, false)
    strikethrough = Map.get(extension, :strikethrough, false)
    autolink = Map.get(extension, :autolink, false)
    shortcodes = Map.get(extension, :shortcodes, false)
    phoenix_heex = Map.get(extension, :phoenix_heex, false)
    subscript = Map.get(extension, :subscript, false)
    superscript = Map.get(extension, :superscript, false)
    highlight = Map.get(extension, :highlight, false)
    insert = Map.get(extension, :insert, false)
    spoiler = Map.get(extension, :spoiler, false)
    math_dollars = Map.get(extension, :math_dollars, false)
    math_code = Map.get(extension, :math_code, false)
    ofm_comments = Map.get(extension, :ofm_comments, false)
    inline_footnotes = Map.get(extension, :inline_footnotes, false)

    wikilinks =
      case {Map.get(extension, :wikilinks_title_before_pipe, false), Map.get(extension, :wikilinks_title_after_pipe, false)} do
        {false, false} -> nil
        {true, false} -> :title_first
        {_before, true} -> :url_first
      end

    skip =
      if(strikethrough or subscript, do: ~c"~", else: []) ++
        if(highlight, do: ~c"=", else: []) ++
        if(insert, do: ~c"+", else: [])

    special =
      ~c"\n_*\"`\\&<[]!" ++
        skip ++
        if(smart, do: ~c"'.->", else: []) ++
        if(superscript or inline_footnotes, do: ~c"^", else: []) ++
        if(spoiler, do: ~c"|", else: []) ++
        if(shortcodes, do: ~c":", else: []) ++
        if(phoenix_heex, do: ~c"{", else: []) ++
        if(math_dollars or math_code, do: ~c"$", else: []) ++
        if(ofm_comments, do: ~c"%", else: [])

    %{
      special: :binary.compile_pattern(for(byte <- special, do: <<byte>>) ++ if(autolink, do: ["www.", "://"], else: [])),
      shortcodes: shortcodes,
      phoenix_heex: phoenix_heex,
      inline_code_attributes: Map.get(extension, :inline_code_attributes, false),
      link_attributes: Map.get(extension, :link_attributes, false),
      smart: smart,
      strikethrough: strikethrough,
      subscript: subscript,
      superscript: superscript,
      highlight: highlight,
      insert: insert,
      spoiler: spoiler,
      underline: Map.get(extension, :underline, false),
      cjk_friendly_emphasis: Map.get(extension, :cjk_friendly_emphasis, false),
      math_dollars: math_dollars,
      math_code: math_code,
      ofm_comments: ofm_comments,
      inline_footnotes: inline_footnotes,
      ofm_block_ids: Map.get(extension, :ofm_block_ids, false),
      math_latex: Map.get(extension, :math_latex, false),
      wikilinks: wikilinks,
      wikilink_embeds: wikilinks != nil and not Map.get(extension, :wikilinks_ignore_embeds, false),
      skip: skip,
      autolink: autolink,
      relaxed_autolinks: Map.get(parse, :relaxed_autolinks, false),
      relaxed_tasklist_matching: Map.get(parse, :relaxed_tasklist_matching, false),
      keeps_escaped: Map.get(parse, :escaped_char_spans, false) or Map.get(render, :escaped_char_spans, false),
      ignore_empty_links: Map.get(render, :ignore_empty_links, false)
    }
  end

  ## Parsers

  @doc """
  Parses the content of a paragraph or heading into inline nodes.

  `block` says where the content is in the document: `:line` is the line the
  block starts on, `:offsets` a tuple with the bytes taken from the start of
  each of its lines, and `:crlf_lines` a map whose keys are the lines of the
  document that end in CR LF.

  Returns the nodes and the reference map with its `ref_size` updated.
  """
  @spec parse_inlines(binary(), refmap(), block(), options()) :: {[parsed()], refmap()}
  def parse_inlines(content, refmap, %{line: line, offsets: offsets, crlf_lines: crlf_lines} = block, options) do
    input = Strings.rtrim_slice(content)
    task = if kind = Map.get(block, :task), do: {kind, options.relaxed_tasklist_matching}

    marker = if options.ofm_block_ids and not BlockIds.ends_with_whitespace?(content), do: BlockIds.trailing_marker(input)
    input = if marker, do: binary_part(input, 0, marker.caret), else: input

    subject = %__MODULE__{
      input: input,
      len: byte_size(input),
      refmap: refmap,
      line: line,
      block_line: line,
      line_offsets: offsets,
      crlf_lines: crlf_lines,
      special: options.special,
      strikethrough: options.strikethrough,
      subscript: options.subscript,
      superscript: options.superscript,
      highlight: options.highlight,
      insert: options.insert,
      spoiler: options.spoiler,
      underline: options.underline,
      cjk_friendly_emphasis: options.cjk_friendly_emphasis,
      math_dollars: options.math_dollars,
      math_code: options.math_code,
      ofm_comments: options.ofm_comments,
      math_latex: options.math_latex,
      wikilinks: options.wikilinks,
      wikilink_embeds: options.wikilink_embeds,
      skip: options.skip,
      autolink: options.autolink,
      shortcodes: options.shortcodes,
      phoenix_heex: options.phoenix_heex,
      inline_code_attributes: options.inline_code_attributes,
      link_attributes: options.link_attributes,
      relaxed_autolinks: options.relaxed_autolinks,
      autolink_state: Autolink.new(),
      footnotes: Map.get(options, :footnotes),
      inline_footnotes: options.inline_footnotes and Map.get(options, :footnotes) != nil,
      post: options.autolink or task != nil,
      escaped_pipes: List.to_tuple(Map.get(block, :escaped_pipes, [])),
      smart: options.smart,
      keeps_escaped: options.keeps_escaped,
      ignore_empty_links: options.ignore_empty_links
    }

    {nodes, subject} = parse_subject(subject, task, block_id(marker, line, offsets))
    {nodes, subject.refmap}
  end

  @spec block_id(BlockIds.marker() | nil, pos_integer(), line_offsets()) :: [node_token()]
  defp block_id(nil, _line, _offsets), do: []

  defp block_id(%{name: name, line: marker_line, column: column}, line, offsets) do
    column = column + if(marker_line < tuple_size(offsets), do: elem(offsets, marker_line), else: 0)
    line = line + marker_line
    [{:node, %MDExPure.BlockId{name: name, sourcepos: %Sourcepos{start: {line, column}, end: {line, column + byte_size(name)}}}}]
  end

  # What comrak does with a new `Subject`: `parse_inline` until the input ends,
  # `process_emphasis(0)` and `clear_brackets`, and, for the texts, what
  # `postprocess_text_nodes` does once the document is whole. `last` is what
  # comrak appends to the block after that loop.
  @spec parse_subject(t(), task() | nil, last :: [node_token()]) :: {[parsed()], t()}
  defp parse_subject(subject, task, last) do
    {subject, tokens} = parse_inline(subject, 0, [])

    # `clear_brackets`: what is still open is text.
    tokens = Enum.reduce(subject.brackets, tokens, fn {_image, _position, _bracket_after, opener, outer}, tokens -> splice(tokens, opener, outer) end)

    post = if subject.post, do: {if(subject.autolink, do: subject.relaxed_autolinks), subject.escaped_pipes}
    {process_emphasis(flatten(last ++ tokens, []), post, task, subject), subject}
  end

  @spec parse_inline(t(), offset(), [token()]) :: {t(), [token()]}
  defp parse_inline(%{len: len} = subject, pos, tokens) when pos >= len, do: {subject, tokens}

  defp parse_inline(%{input: input, smart: smart} = subject, pos, tokens) do
    # comrak reads the offset of the line once per inline, so a node made after
    # the line changed inside one inline would still use the previous line's.
    subject =
      case elem(subject.line_offsets, subject.line - subject.block_line) do
        line_offset when line_offset == subject.line_offset -> subject
        line_offset -> %{subject | line_offset: line_offset}
      end

    {subject, pos, tokens} =
      case :binary.at(input, pos) do
        ?\n -> handle_newline(subject, pos, tokens)
        ?` -> handle_backticks(subject, pos, tokens)
        ?\\ -> handle_backslash(subject, pos, tokens)
        ?& -> handle_entity(subject, pos, tokens)
        ?< -> handle_pointy_brace(subject, pos, tokens)
        byte when byte == ?* or byte == ?_ -> handle_delim(subject, pos, tokens, byte)
        byte when smart and (byte == ?" or byte == ?') -> handle_quote(subject, pos, tokens, byte)
        ?~ when subject.strikethrough or subject.subscript -> handle_delim(subject, pos, tokens, ?~)
        ?= when subject.highlight -> handle_delim(subject, pos, tokens, ?=)
        ?+ when subject.insert -> handle_delim(subject, pos, tokens, ?+)
        ?^ when subject.inline_footnotes -> handle_caret(subject, pos, tokens)
        ?^ when subject.superscript -> handle_delim(subject, pos, tokens, ?^)
        ?| when subject.spoiler -> handle_delim(subject, pos, tokens, ?|)
        ?{ when subject.phoenix_heex -> handle_heex_inline(subject, pos, tokens, &handle_byte/3)
        ?$ when subject.math_dollars or subject.math_code -> handle_dollars(subject, pos, tokens)
        ?% when subject.ofm_comments -> handle_ofm_comment(subject, pos, tokens)
        ?: when subject.autolink -> handle_autolink(subject, pos, tokens, &Autolink.url_match/4, "", &handle_shortcodes_colon/3)
        ?: when subject.shortcodes -> handle_shortcodes_colon(subject, pos, tokens)
        ?w when subject.autolink -> handle_autolink(subject, pos, tokens, &Autolink.www_match/4, "http://", &handle_byte/3)
        ?- when smart -> handle_hyphen(subject, pos, tokens)
        ?. when smart -> handle_period(subject, pos, tokens)
        ?> when smart -> handle_guillemet_close(subject, pos, tokens)
        ?[ -> handle_open_bracket(subject, pos, tokens)
        ?] -> handle_close_bracket(subject, pos, tokens)
        ?! -> handle_bang(subject, pos, tokens)
        _ -> handle_text(subject, pos, tokens)
      end

    parse_inline(subject, pos, tokens)
  end

  @spec handle_open_bracket(t(), offset(), [token()]) :: step()
  defp handle_open_bracket(%{input: input, wikilinks: mode} = subject, pos, tokens) do
    wikilink =
      case input do
        <<_::binary-size(^pos), "[[", _::binary>> when mode != nil -> handle_wikilink(subject, pos, false)
        _ -> nil
      end

    case wikilink do
      nil -> push_bracket(subject, false, {:text, sourcepos(subject, pos, pos), "["}, pos + 1, tokens)
      {subject, pos, node} -> {subject, pos, [{:node, node} | tokens]}
    end
  end

  @spec handle_bang(t(), offset(), [token()]) :: step()
  defp handle_bang(%{input: input, wikilink_embeds: embeds} = subject, pos, tokens) do
    wikilink =
      case input do
        <<_::binary-size(^pos), "![[", _::binary>> when embeds -> handle_wikilink(subject, pos, true)
        _ -> nil
      end

    case wikilink do
      nil -> handle_image_opener(subject, pos, tokens)
      {subject, pos, node} -> {subject, pos, [{:node, node} | tokens]}
    end
  end

  # comrak asks about "^" with or without the footnotes extension.
  @spec handle_image_opener(t(), offset(), [token()]) :: step()
  defp handle_image_opener(%{input: input} = subject, pos, tokens) do
    case input do
      <<_::binary-size(^pos), "![^", _::binary>> -> {subject, pos + 1, [{:text, sourcepos(subject, pos, pos), "!"} | tokens]}
      <<_::binary-size(^pos), "![", _::binary>> -> push_bracket(subject, true, {:text, sourcepos(subject, pos, pos + 1), "!["}, pos + 2, tokens)
      _ -> {subject, pos + 1, [{:text, sourcepos(subject, pos, pos), "!"} | tokens]}
    end
  end

  # comrak's `handle_wikilink`, for the `[[` at `pos` or the `![[` of an embed.
  # The destination and the title are text: only backslash escapes and
  # entities are read in them.
  @spec handle_wikilink(t(), offset(), boolean()) :: {t(), offset(), WikiLink.t()} | nil
  defp handle_wikilink(%{input: input} = subject, pos, embed) do
    range_start = pos + 1

    case Wikilink.url_link_label(input, if(embed, do: range_start + 1, else: range_start), subject.wikilinks) do
      nil ->
        nil

      {{url_start, url_stop}, label, stop} ->
        url = input |> binary_part(url_start, url_stop - url_start) |> :binary.replace("\n", " ", [:global]) |> Strings.clean_url()
        nodes = wikilink_label(subject, label, range_start)
        node = %WikiLink{url: url, embed: embed, nodes: nodes, sourcepos: sourcepos(subject, pos, stop - 1)}
        {subject, node} = adjust_node_newlines(subject, node, stop, stop - range_start, 0)
        {%{subject | dead_link_openers: subject.depth}, stop, node}
    end
  end

  # comrak's `append_wikilink_label`, and what `postprocess_text_nodes` makes
  # of it: the texts next to each other are one text. An escaped character is
  # a text at its backslash and itself, not at itself as in `handle_escape`.
  @spec wikilink_label(t(), Wikilink.range(), offset()) :: [Text.t() | Escaped.t()]
  defp wikilink_label(subject, {start, stop}, origin), do: wikilink_label(subject, start, start, stop, origin, [])

  @spec wikilink_label(t(), offset(), offset(), offset(), offset(), [Text.t() | Escaped.t()]) :: [Text.t() | Escaped.t()]
  defp wikilink_label(subject, text_start, offset, stop, origin, nodes) when offset >= stop,
    do: Enum.reverse(wikilink_text(subject, text_start, offset, origin, nodes))

  defp wikilink_label(%{input: input} = subject, text_start, offset, stop, origin, nodes) do
    case input do
      <<_::binary-size(^offset), ?\\, byte, _::binary>> when offset + 1 < stop and ispunct(byte) ->
        nodes = wikilink_text(subject, text_start, offset, origin, nodes)
        span = wikilink_span(subject, origin, offset, offset + 2)

        nodes =
          if subject.keeps_escaped do
            character = %Text{literal: <<byte>>, sourcepos: wikilink_span(subject, origin, offset + 1, offset + 2)}
            [%Escaped{nodes: [character], sourcepos: span} | nodes]
          else
            wikilink_join(%Text{literal: <<byte>>, sourcepos: span}, nodes)
          end

        wikilink_label(subject, offset + 2, offset + 2, stop, origin, nodes)

      _ ->
        wikilink_label(subject, text_start, offset + 1, stop, origin, nodes)
    end
  end

  @spec wikilink_text(t(), offset(), offset(), offset(), [Text.t() | Escaped.t()]) :: [Text.t() | Escaped.t()]
  defp wikilink_text(_subject, start, stop, _origin, nodes) when start >= stop, do: nodes

  defp wikilink_text(%{input: input} = subject, start, stop, origin, nodes) do
    literal = Entity.unescape_html(binary_part(input, start, stop - start))
    wikilink_join(%Text{literal: literal, sourcepos: wikilink_span(subject, origin, start, stop)}, nodes)
  end

  @spec wikilink_join(Text.t(), [Text.t() | Escaped.t()]) :: [Text.t() | Escaped.t()]
  defp wikilink_join(%Text{literal: literal, sourcepos: %Sourcepos{end: stop}}, [%Text{literal: before, sourcepos: sourcepos} | nodes]),
    do: [%Text{literal: before <> literal, sourcepos: %{sourcepos | end: stop}} | nodes]

  defp wikilink_join(text, nodes), do: [text | nodes]

  # comrak's `source_span`: the position of the bytes `start` to `stop` of the
  # input, with the lines counted from `origin`.
  @spec wikilink_span(t(), offset(), offset(), offset()) :: Sourcepos.t()
  defp wikilink_span(subject, origin, start, stop),
    do: %Sourcepos{start: wikilink_position(subject, origin, start), end: wikilink_position(subject, origin, stop - 1)}

  @spec wikilink_position(t(), offset(), offset()) :: position()
  defp wikilink_position(%{input: input} = subject, origin, pos) do
    case :binary.matches(input, "\n", scope: {origin, pos - origin}) do
      [] ->
        {subject.line, pos + 1 + subject.column_offset + subject.line_offset}

      newlines ->
        {last, 1} = List.last(newlines)
        line = subject.line + length(newlines)
        {line, elem(subject.line_offsets, line - subject.block_line) + pos - last}
    end
  end

  @spec handle_autolink(t(), offset(), [token()], autolink_match(), binary(), handler()) :: step()
  defp handle_autolink(%{brackets: [_ | _], relaxed_autolinks: false} = subject, pos, tokens, _match, _prefix, otherwise),
    do: otherwise.(subject, pos, tokens)

  defp handle_autolink(%{input: input, relaxed_autolinks: relaxed} = subject, pos, tokens, match, prefix, otherwise) do
    case match.(input, pos, relaxed, subject.autolink_state) do
      {nil, state} ->
        otherwise.(%{subject | autolink_state: state}, pos, tokens)

      {{rewind, link_end}, state} ->
        literal = binary_part(input, pos - rewind, rewind + link_end)
        sourcepos = sourcepos(subject, pos - rewind, pos + link_end - 1)
        link = %Link{url: prefix <> literal, title: "", nodes: [%Text{literal: literal, sourcepos: sourcepos}], sourcepos: sourcepos}
        {%{subject | autolink_state: state}, pos + link_end, [{:node, link} | rewind_text(tokens, rewind)]}
    end
  end

  @spec handle_shortcodes_colon(t(), offset(), [token()]) :: step()
  defp handle_shortcodes_colon(%{shortcodes: true, input: input} = subject, pos, tokens) do
    len = Shortcodes.name_len(input, pos + 1)
    code = binary_part(input, pos + 1, len)

    with true <- pos + 1 + len < subject.len and :binary.at(input, pos + 1 + len) == ?:,
         emoji when is_binary(emoji) <- Shortcodes.emoji(code) do
      {subject, pos + len + 2, [{:node, %ShortCode{code: code, emoji: emoji, sourcepos: sourcepos(subject, pos, pos + len + 1)}} | tokens]}
    else
      _ -> handle_byte(subject, pos, tokens)
    end
  end

  defp handle_shortcodes_colon(subject, pos, tokens), do: handle_byte(subject, pos, tokens)

  @spec handle_byte(t(), offset(), [token()]) :: step()
  defp handle_byte(%{input: input} = subject, pos, tokens),
    do: {subject, pos + 1, [{:text, sourcepos(subject, pos, pos), binary_part(input, pos, 1)} | tokens]}

  @spec rewind_text([token()], non_neg_integer()) :: [token()]
  defp rewind_text(tokens, 0), do: tokens

  defp rewind_text([{:text, %Sourcepos{end: {line, column}} = sourcepos, literal} | tokens], rewind) when rewind < byte_size(literal),
    do: [{:text, %{sourcepos | end: {line, column - rewind}}, binary_part(literal, 0, byte_size(literal) - rewind)} | tokens]

  defp rewind_text([{:text, _sourcepos, literal} | tokens], rewind), do: rewind_text(tokens, rewind - byte_size(literal))

  @spec handle_text(t(), offset(), [token()]) :: step()
  defp handle_text(%{input: input, len: len} = subject, pos, tokens) do
    endpos =
      case :binary.match(input, subject.special, scope: {pos + 1, len - pos - 1}) do
        {endpos, _size} -> endpos
        :nomatch -> len
      end

    contents = binary_part(input, pos, endpos - pos)
    # Only "\n" can follow: a line ending is never "\r" once the block phase has read the line.
    contents = if endpos < len and :binary.at(input, endpos) == ?\n, do: Strings.rtrim_slice(contents), else: contents

    case contents do
      <<>> -> {subject, endpos, tokens}
      _ -> {subject, endpos, [{:text, sourcepos(subject, pos, pos + byte_size(contents) - 1), contents} | tokens]}
    end
  end

  @spec handle_newline(t(), offset(), [token()]) :: step()
  defp handle_newline(%{input: input} = subject, nlpos, tokens) do
    eol_end = eol_end(subject, nlpos)

    node =
      if nlpos > 1 and binary_part(input, nlpos - 2, 2) == "  ",
        do: %LineBreak{sourcepos: sourcepos(subject, nlpos - 2, eol_end)},
        else: %SoftBreak{sourcepos: sourcepos(subject, nlpos, eol_end)}

    {next_line(subject, nlpos + 1), skip_spaces(input, nlpos + 1), [{:node, node} | tokens]}
  end

  # The offset of the last byte of the line ending whose "\n" is at `nlpos`:
  # the block phase reads "\r\n" as "\n", and the "\r" counts in the columns.
  @spec eol_end(t(), offset()) :: offset()
  defp eol_end(%{crlf_lines: crlf_lines, line: line}, nlpos), do: if(is_map_key(crlf_lines, line), do: nlpos + 1, else: nlpos)

  # The line after a line ending, which starts at `pos`.
  @spec next_line(t(), offset()) :: t()
  defp next_line(subject, pos), do: %{subject | line: subject.line + 1, column_offset: -pos}

  @spec handle_backticks(t(), offset(), [token()]) :: step()
  defp handle_backticks(%{input: input} = subject, startpos, tokens) do
    openticks = take_while(input, startpos, ?`) - startpos

    case scan_to_closing_backtick(subject, startpos + openticks, openticks) do
      {nil, subject} ->
        pos = startpos + openticks
        {subject, pos, [{:text, sourcepos(subject, startpos, pos - 1), binary_part(input, startpos, openticks)} | tokens]}

      {endpos, subject} ->
        literal = Strings.normalize_code(binary_part(input, startpos + openticks, endpos - startpos - 2 * openticks))
        code = %Code{num_backticks: openticks, literal: literal, sourcepos: sourcepos(subject, startpos, endpos - 1)}
        {subject, code} = adjust_node_newlines(subject, code, endpos, endpos - startpos - openticks, openticks)

        {subject, code, endpos} =
          if subject.inline_code_attributes, do: handle_potential_attribute(subject, code, endpos), else: {subject, code, endpos}

        {subject, endpos, [{:node, code} | tokens]}
    end
  end

  @spec handle_backslash(t(), offset(), [token()]) :: step()
  defp handle_backslash(%{math_latex: true} = subject, startpos, tokens) do
    case handle_latex_math(subject, startpos) do
      {subject, nil} -> handle_escape(subject, startpos, tokens)
      {subject, math, pos} -> {subject, pos, [{:node, math} | tokens]}
    end
  end

  defp handle_backslash(subject, startpos, tokens), do: handle_escape(subject, startpos, tokens)

  # `\(` to `\)` is inline math and `\[` to `\]` display math. Math is never
  # empty, and a backslash before the closing delimiter that another backslash
  # escapes does not close it.
  @spec handle_latex_math(t(), offset()) :: math_scan()
  defp handle_latex_math(%{input: input} = subject, startpos) do
    case input do
      <<_::binary-size(^startpos), ?\\, ?(, _::binary>> -> latex_math(subject, startpos, ?), false, :unclosed_latex_inline)
      <<_::binary-size(^startpos), ?\\, ?[, _::binary>> -> latex_math(subject, startpos, ?], true, :unclosed_latex_display)
      _ -> {subject, nil}
    end
  end

  @spec latex_math(t(), offset(), ?) | ?], boolean(), :unclosed_latex_inline | :unclosed_latex_display) :: math_scan()
  defp latex_math(%{input: input} = subject, startpos, closing, display, unclosed) do
    content_start = startpos + 2
    leading_run_end = take_while(input, content_start, ?\\)

    {endpos, subject} =
      case input do
        <<_::binary-size(^leading_run_end), ^closing, _::binary>> when rem(leading_run_end - content_start, 2) == 1 ->
          {leading_run_end - 1, subject}

        _ ->
          closer(subject, unclosed, leading_run_end, fn ->
            case MathScan.closing_latex(input, leading_run_end, closing) do
              nil -> :unclosed
              found -> {:closed, found}
            end
          end)
      end

    if endpos == nil or endpos == content_start do
      {subject, nil}
    else
      pos = endpos + 2
      literal = binary_part(input, content_start, endpos - content_start)
      math = %Math{dollar_math: true, display_math: display, literal: literal, sourcepos: sourcepos(subject, startpos, pos - 1)}
      {subject, math} = adjust_node_newlines(subject, math, pos, pos - startpos - 2, 2)
      {subject, math, pos}
    end
  end

  @spec handle_dollars(t(), offset(), [token()]) :: step()
  defp handle_dollars(%{input: input} = subject, startpos, tokens) do
    content_start = take_while(input, startpos, ?$)
    opendollars = content_start - startpos

    case input do
      <<_::binary-size(^content_start), ?`, _::binary>> when opendollars == 1 and subject.math_code ->
        case handle_code_math(subject, startpos) do
          {subject, nil} -> {subject, startpos + 1, [{:text, sourcepos(subject, startpos, startpos), "$"} | tokens]}
          {subject, math, pos} -> {subject, pos, [{:node, math} | tokens]}
        end

      _ ->
        case subject.math_dollars && MathScan.closing_dollar(input, content_start, opendollars) do
          endpos when is_integer(endpos) and endpos - startpos >= opendollars * 2 + 1 ->
            literal = binary_part(input, content_start, endpos - opendollars - content_start)
            math = %Math{dollar_math: true, display_math: opendollars == 2, literal: literal, sourcepos: sourcepos(subject, startpos, endpos - 1)}
            {subject, math} = adjust_node_newlines(subject, math, endpos, endpos - startpos - opendollars, opendollars)
            {subject, endpos, [{:node, math} | tokens]}

          _ ->
            text = binary_part(input, startpos, opendollars)
            {subject, content_start, [{:text, sourcepos(subject, startpos, content_start - 1), text} | tokens]}
        end
    end
  end

  @spec handle_ofm_comment(t(), offset(), [token()]) :: step()
  defp handle_ofm_comment(%{input: input} = subject, startpos, tokens) do
    endpos =
      case input do
        <<_::binary-size(^startpos), "%%", _::binary>> -> Comments.inline_end(input, startpos + 2)
        _ -> nil
      end

    if endpos do
      literal = binary_part(input, startpos + 2, endpos - startpos - 3)
      {subject, endpos + 1, [{:node, %CommentInline{literal: literal, sourcepos: sourcepos(subject, startpos, endpos)}} | tokens]}
    else
      {subject, startpos + 1, [{:text, sourcepos(subject, startpos, startpos), "%"} | tokens]}
    end
  end

  @spec handle_caret(t(), offset(), [token()]) :: step()
  defp handle_caret(%{input: input, footnote_depth: depth} = subject, pos, tokens) do
    case input do
      <<_::binary-size(^pos), "^[", _::binary>> when depth < @max_inline_footnote_depth -> handle_inline_footnote(subject, pos, tokens)
      _ when subject.superscript -> handle_delim(subject, pos, tokens, ?^)
      _ -> handle_byte(subject, pos, tokens)
    end
  end

  # comrak's `handle_inline_footnote`, for the `^[` at `startpos`. The content
  # is parsed by a `Subject` of its own, which shares the reference map and
  # the footnote definitions and nothing else. The number of the footnote is
  # taken before the content is read, so one that is not a footnote after all
  # uses a number too.
  @spec handle_inline_footnote(t(), offset(), [token()]) :: step()
  defp handle_inline_footnote(%{input: input} = subject, startpos, tokens) do
    closers = subject.bracket_closers || Map.new(InlineFootnotes.bracket_pairs(input))
    subject = %{subject | bracket_closers: closers}
    opener = startpos + 1
    content_start = startpos + 2

    case closers do
      %{^opener => endpos} when endpos > content_start ->
        %{refmap: %{footnote_next: number} = refmap} = subject
        name = "__inline_" <> Integer.to_string(number)
        content = binary_part(input, content_start, endpos - content_start)
        nested = footnote_subject(%{subject | refmap: %{refmap | footnote_next: number + 1}}, content, content_start)
        {nodes, nested} = parse_subject(nested, nil, [])
        nodes = for node <- nodes, do: Table.restore_node(node, subject.escaped_pipes)
        subject = %{subject | refmap: nested.refmap}

        if Enum.any?(nodes, &footnote_content?/1) do
          reference = %MDExPure.FootnoteReference{name: name, texts: [], ref_num: 0, ix: 0, sourcepos: sourcepos(subject, startpos, endpos)}
          {subject, reference} = adjust_node_newlines(subject, reference, endpos + 1, endpos + 1 - startpos, 0)
          definition = footnote_definition(name, nodes, reference.sourcepos, subject.escaped_pipes)
          subject = update_in(subject.refmap.footnote_defs, &[definition | &1])
          {subject, endpos + 1, [{:node, reference} | tokens]}
        else
          handle_byte(subject, startpos, tokens)
        end

      _unclosed_or_empty ->
        handle_byte(subject, startpos, tokens)
    end
  end

  # The `Subject` for the content of the inline footnote whose content starts
  # at `content_start`: it is on the line the parser is on, and its first line
  # starts where the content does.
  @spec footnote_subject(t(), binary(), offset()) :: t()
  defp footnote_subject(subject, content, content_start) do
    adjusted_line = subject.line - subject.block_line
    first = content_start + subject.column_offset + subject.line_offset
    following = for index <- 1..length(:binary.matches(content, "\n"))//1, do: elem(subject.line_offsets, adjusted_line + index)

    %{
      subject
      | input: content,
        len: byte_size(content),
        block_line: subject.line,
        line_offsets: List.to_tuple([first | following]),
        column_offset: 0,
        line_offset: 0,
        footnote_depth: subject.footnote_depth + 1,
        bracket_closers: nil,
        before_char_walk: {0, 0},
        two_before_char_walk: {0, 0},
        after_char_walk: nil,
        heex_marks: nil,
        rejected_attribute_openers: MapSet.new(),
        autolink_state: Autolink.new(),
        brackets: [],
        depth: 0,
        dead_link_openers: 0,
        backticks: %{},
        scanned_for_backticks: false,
        unclosed_cdata: nil,
        unclosed_declaration: nil,
        unclosed_pi: nil,
        unclosed_comment: nil,
        unclosed_latex_inline: nil,
        unclosed_latex_display: nil
    }
  end

  # Whether a node of the content makes an inline footnote of it: anything
  # but a break and a text of whitespace, which is what Rust's `str::trim` removes.
  @spec footnote_content?(inline()) :: boolean()
  defp footnote_content?(%Text{literal: literal}), do: not whitespace?(literal)
  defp footnote_content?(%SoftBreak{}), do: false
  defp footnote_content?(%LineBreak{}), do: false
  defp footnote_content?(_node), do: true

  @spec whitespace?(binary()) :: boolean()
  defp whitespace?(<<char::utf8, rest::binary>>) when Strings.is_whitespace(char), do: whitespace?(rest)
  defp whitespace?(rest), do: rest == <<>>

  # The definition comrak makes for an inline footnote: it is where the
  # reference is, and its paragraph starts after the `^[` and ends with the
  # last node of the content. In a table cell, `EscapedPipes::restore` moves
  # both as blocks.
  @spec footnote_definition(binary(), [inline()], Sourcepos.t(), Table.positions()) :: MDExPure.FootnoteDefinition.t()
  defp footnote_definition(name, nodes, %Sourcepos{start: {line, column} = start, end: stop}, escaped_pipes) do
    %{sourcepos: %Sourcepos{end: content_end}} = List.last(nodes)
    paragraph_start = Table.restore_block_start(escaped_pipes, {line, column + 2})
    paragraph = %MDExPure.Paragraph{nodes: nodes, sourcepos: %Sourcepos{start: paragraph_start, end: content_end}}
    sourcepos = %Sourcepos{start: Table.restore_block_start(escaped_pipes, start), end: Table.restore_position(escaped_pipes, stop)}
    %MDExPure.FootnoteDefinition{name: name, total_references: 0, nodes: [paragraph], sourcepos: sourcepos}
  end

  @spec handle_code_math(t(), offset()) :: math_scan()
  defp handle_code_math(%{input: input} = subject, startpos) do
    content_start = take_while(input, startpos + 1, ?`)
    openticks = content_start - startpos - 1

    {endpos, subject} = scan_to_closing_backtick(subject, content_start, openticks)

    if endpos != nil and match?(<<_::binary-size(^endpos), ?$, _::binary>>, input) do
      pos = endpos + 1
      literal = Strings.normalize_code(binary_part(input, content_start, endpos - openticks - content_start))
      math = %Math{dollar_math: false, display_math: false, literal: literal, sourcepos: sourcepos(subject, startpos, pos - 1)}
      {subject, math} = adjust_node_newlines(subject, math, pos, pos - startpos - openticks - 1, openticks + 1)
      {subject, math, pos}
    else
      {subject, nil}
    end
  end

  @spec handle_escape(t(), offset(), [token()]) :: step()
  defp handle_escape(%{input: input} = subject, startpos, tokens) do
    case input do
      # comrak wraps the character in an `Escaped` node, which `postprocess_text_nodes`
      # turns back into text unless `escaped_char_spans` is set. The text is at
      # the character, without the backslash.
      <<_::binary-size(^startpos), ?\\, byte, _::binary>> when ispunct(byte) ->
        text = sourcepos(subject, startpos + 1, startpos + 1)

        token =
          cond do
            subject.keeps_escaped ->
              {:node, %Escaped{nodes: [%Text{literal: <<byte>>, sourcepos: text}], sourcepos: sourcepos(subject, startpos, startpos + 1)}}

            subject.post ->
              {:escaped, text, <<byte>>}

            true ->
              {:text, text, <<byte>>}
          end

        {subject, startpos + 2, [token | tokens]}

      <<_::binary-size(^startpos), ?\\, ?\n, _::binary>> ->
        node = %LineBreak{sourcepos: sourcepos(subject, startpos, eol_end(subject, startpos + 1))}
        {next_line(subject, startpos + 2), skip_spaces(input, startpos + 2), [{:node, node} | tokens]}

      _ ->
        {subject, startpos + 1, [{:text, sourcepos(subject, startpos, startpos), "\\"} | tokens]}
    end
  end

  @spec handle_entity(t(), offset(), [token()]) :: step()
  defp handle_entity(%{input: input, len: len} = subject, pos, tokens) do
    case Entity.unescape(binary_part(input, pos, len - pos)) do
      nil -> {subject, pos + 1, [{:text, sourcepos(subject, pos, pos), "&"} | tokens]}
      {characters, size} -> {subject, pos + size, [{:text, sourcepos(subject, pos, pos + size - 1), characters} | tokens]}
    end
  end

  @spec handle_pointy_brace(t(), offset(), [token()]) :: step()
  defp handle_pointy_brace(%{input: input, smart: true} = subject, startpos, tokens) when binary_part(input, startpos, 2) == "<<" do
    {subject, startpos + 2, [{:text, sourcepos(subject, startpos, startpos + 1), "\u00AB"} | tokens]}
  end

  defp handle_pointy_brace(%{phoenix_heex: true} = subject, startpos, tokens),
    do: handle_heex_inline(subject, startpos, tokens, &handle_html_or_autolink/3)

  defp handle_pointy_brace(subject, startpos, tokens), do: handle_html_or_autolink(subject, startpos, tokens)

  @spec handle_html_or_autolink(t(), offset(), [token()]) :: step()
  defp handle_html_or_autolink(%{input: input, len: len} = subject, startpos, tokens) do
    pos = startpos + 1
    rest = binary_part(input, pos, len - pos)

    cond do
      matchlen = Scanners.autolink_uri(rest) ->
        {subject, pos + matchlen, [make_autolink(subject, :uri, startpos, pos + matchlen) | tokens]}

      matchlen = Scanners.autolink_email(rest) ->
        {subject, pos + matchlen, [make_autolink(subject, :email, startpos, pos + matchlen) | tokens]}

      true ->
        case scan_html(subject, pos, rest) do
          {nil, subject} ->
            {subject, pos, [{:text, sourcepos(subject, startpos, startpos), "<"} | tokens]}

          {matchlen, subject} ->
            endpos = pos + matchlen
            html = %HtmlInline{literal: binary_part(input, startpos, endpos - startpos), sourcepos: sourcepos(subject, startpos, endpos - 1)}
            {subject, html} = adjust_node_newlines(subject, html, endpos, matchlen, 1)
            {subject, endpos, [{:node, html} | tokens]}
        end
    end
  end

  @spec handle_heex_inline(t(), offset(), [token()], handler()) :: step()
  defp handle_heex_inline(%{input: input} = subject, startpos, tokens, otherwise) do
    case PhoenixHeex.inline_end(input, startpos, subject.heex_marks) do
      {nil, marks} ->
        otherwise.(%{subject | heex_marks: marks}, startpos, tokens)

      {endpos, marks} ->
        heex = %HeexInline{literal: binary_part(input, startpos, endpos - startpos), sourcepos: sourcepos(subject, startpos, endpos - 1)}
        {subject, heex} = adjust_node_newlines(%{subject | heex_marks: marks}, heex, endpos, endpos - startpos, 0)
        {subject, endpos, [{:node, heex} | tokens]}
    end
  end

  @spec make_autolink(t(), :uri | :email, offset(), offset()) :: {:node, Link.t()}
  defp make_autolink(%{input: input} = subject, kind, start, stop) do
    url = binary_part(input, start + 1, stop - start - 2)
    text = %Text{literal: Entity.unescape_html(url), sourcepos: sourcepos(subject, start + 1, stop - 2)}
    {:node, %Link{url: Strings.clean_autolink(url, kind), title: "", nodes: [text], sourcepos: sourcepos(subject, start, stop - 1)}}
  end

  # The raw HTML that starts at the "<" before `pos`, as the number of bytes it
  # takes after that "<". `rest` is the input from `pos`.
  #
  # As in comrak, once a comment opener is known to have no closer, no later
  # "<!" starts a comment, a declaration or a CDATA section.
  @spec scan_html(t(), offset(), binary()) :: {matchlen :: pos_integer() | nil, t()}
  defp scan_html(%{unclosed_comment: unclosed} = subject, pos, <<?!, byte, after_byte::binary>> = rest) when unclosed == nil or pos < unclosed do
    case {byte, after_byte} do
      {?-, <<"->", _::binary>>} ->
        {4, subject}

      {?-, <<"-->", _::binary>>} ->
        {5, subject}

      {?-, <<?-, _::binary>>} ->
        closer(subject, :unclosed_comment, pos, fn ->
          case Scanners.html_comment(binary_part(rest, 1, byte_size(rest) - 1)) do
            nil -> :unclosed
            matchlen -> {:closed, matchlen + 1}
          end
        end)

      {?[, <<>>} ->
        {nil, subject}

      {?[, _} ->
        closer(subject, :unclosed_cdata, pos, fn ->
          case Scanners.html_cdata(after_byte) do
            nil -> :unopened
            # The scanner does not read the "]]>", which has to follow.
            matchlen -> if matchlen + 5 <= byte_size(rest), do: {:closed, matchlen + 5}, else: :unclosed
          end
        end)

      _ ->
        closer(subject, :unclosed_declaration, pos, fn ->
          case Scanners.html_declaration(binary_part(rest, 1, byte_size(rest) - 1)) do
            nil -> :unopened
            # 2 for the "!" and the ">", which the scanner does not read.
            matchlen -> if matchlen + 2 <= byte_size(rest), do: {:closed, matchlen + 2}, else: :unclosed
          end
        end)
    end
  end

  defp scan_html(subject, pos, <<??, _, _::binary>> = rest) do
    closer(subject, :unclosed_pi, pos, fn ->
      # 3 for the "?" and the "?>". The body can be empty.
      matchlen = Scanners.html_processing_instruction(binary_part(rest, 1, byte_size(rest) - 1)) || 0
      if matchlen + 3 <= byte_size(rest), do: {:closed, matchlen + 3}, else: :unclosed
    end)
  end

  defp scan_html(subject, _pos, <<_, _, _::binary>> = rest), do: {Scanners.html_tag(rest), subject}
  defp scan_html(subject, _pos, _rest), do: {nil, subject}

  # comrak's `Unclosed::closer`: an opener that has no closer makes every later
  # opener of its kind fail without a scan, which keeps repeated openers linear.
  @spec closer(t(), unclosed_field(), offset(), closer_scan(len)) :: {len | nil, t()} when len: non_neg_integer()
  defp closer(subject, field, opener, scan) do
    case Map.fetch!(subject, field) do
      unclosed when unclosed != nil and opener >= unclosed ->
        {nil, subject}

      _ ->
        case scan.() do
          {:closed, matchlen} -> {matchlen, subject}
          :unclosed -> {nil, Map.replace!(subject, field, opener)}
          :unopened -> {nil, subject}
        end
    end
  end

  @spec handle_delim(t(), offset(), [token()], emphasis_byte()) :: step()
  defp handle_delim(%{input: input} = subject, startpos, tokens, byte) do
    {subject, pos, can_open, can_close} = scan_delims(subject, startpos, byte)

    valid_length =
      cond do
        byte == ?~ and subject.strikethrough -> pos - startpos <= 2
        byte == ?= or byte == ?+ -> pos - startpos == 2
        true -> true
      end

    token =
      if (can_open or can_close) and valid_length,
        do: {:delim, startpos, pos, byte, can_open, can_close, subject.line, subject.column_offset + subject.line_offset},
        else: {:text, sourcepos(subject, startpos, pos - 1), binary_part(input, startpos, pos - startpos)}

    {subject, pos, [token | tokens]}
  end

  ## Smart punctuation

  # A `"` or `'` with `parse: [smart: true]`: a delimiter run of one, which
  # `process_emphasis/1` pairs with another, or text.
  @spec handle_quote(t(), offset(), [token()], quote_byte()) :: step()
  defp handle_quote(subject, startpos, tokens, byte) do
    {subject, pos, can_open, can_close} = scan_delims(subject, startpos, byte)

    token =
      if can_open or can_close,
        do: {:delim, startpos, pos, byte, can_open, can_close, subject.line, subject.column_offset + subject.line_offset},
        else: {:text, sourcepos(subject, startpos, startpos), quote_text(byte, can_close)}

    {subject, pos, [token | tokens]}
  end

  # What comrak's `handle_delim` writes for a quote before it is paired.
  @spec quote_text(quote_byte(), can_close :: boolean()) :: binary()
  defp quote_text(?', _can_close), do: "\u2019"
  defp quote_text(?", true), do: "\u201D"
  defp quote_text(?", false), do: "\u201C"

  @spec left_quote(quote_byte()) :: binary()
  defp left_quote(?'), do: "\u2018"
  defp left_quote(?"), do: "\u201C"

  # Hyphens become em dashes, three hyphens each, and en dashes, two each:
  # all em dashes when the count divides by 3, all en dashes when it is even,
  # and otherwise em dashes followed by one or two en dashes.
  @spec handle_hyphen(t(), offset(), [token()]) :: step()
  defp handle_hyphen(%{input: input} = subject, start, tokens) do
    pos = take_while(input, start, ?-)

    text =
      case pos - start do
        1 -> "-"
        numhyphens when rem(numhyphens, 3) == 0 -> dashes(div(numhyphens, 3), 0)
        numhyphens when rem(numhyphens, 2) == 0 -> dashes(0, div(numhyphens, 2))
        numhyphens when rem(numhyphens, 3) == 2 -> dashes(div(numhyphens - 2, 3), 1)
        numhyphens -> dashes(div(numhyphens - 4, 3), 2)
      end

    {subject, pos, [{:text, sourcepos(subject, start, pos - 1), text} | tokens]}
  end

  @spec dashes(ems :: non_neg_integer(), ens :: non_neg_integer()) :: binary()
  defp dashes(ems, ens), do: :binary.copy("\u2014", ems) <> :binary.copy("\u2013", ens)

  @spec handle_period(t(), offset(), [token()]) :: step()
  defp handle_period(%{input: input} = subject, pos, tokens) do
    case input do
      <<_::binary-size(^pos), "...", _::binary>> -> {subject, pos + 3, [{:text, sourcepos(subject, pos, pos + 2), "\u2026"} | tokens]}
      <<_::binary-size(^pos), "..", _::binary>> -> {subject, pos + 2, [{:text, sourcepos(subject, pos, pos + 1), ".."} | tokens]}
      _ -> {subject, pos + 1, [{:text, sourcepos(subject, pos, pos), "."} | tokens]}
    end
  end

  @spec handle_guillemet_close(t(), offset(), [token()]) :: step()
  defp handle_guillemet_close(%{input: input} = subject, pos, tokens) do
    case input do
      <<_::binary-size(^pos), ">>", _::binary>> -> {subject, pos + 2, [{:text, sourcepos(subject, pos, pos + 1), "\u00BB"} | tokens]}
      _ -> {subject, pos + 1, [{:text, sourcepos(subject, pos, pos), ">"} | tokens]}
    end
  end

  ## Emphasis and bracket processing

  # comrak walks its delimiter list upwards looking for closers and, from each
  # closer, downwards for an opener, moving the nodes in between into a new
  # node. Here the delimiters that can still open are a stack, each with the
  # tokens that follow it, so a closer finds its opener and the content between
  # them in one walk down the stack.
  #
  # A stack entry is `{{byte, position, length, count, start, can_close, line, base}, tokens}`:
  # `position` and `length` are those of comrak's `Delimiter`, which do not
  # change, and `count` is how many delimiters are left, from `start`. `line`
  # and `base` are those of the delimiter token.
  #
  # `openers_bottom` holds, per kind of closer, the position below which no
  # opener for it exists, which is what keeps the walks linear in total.
  #
  # `quotes` is for `parse: [smart: true]`: per kind of quote, the positions of
  # the quotes that can still open, innermost first, and in `:left` the ones
  # that a closing quote was paired with. A quote that can open is a
  # `{:quote, position, sourcepos, byte, can_close}` token until `to_nodes/2`.
  @spec process_emphasis([scanned_token()], post() | nil, task() | nil, t()) :: [parsed()]
  defp process_emphasis(tokens, post, task, %{strikethrough: strikethrough, subscript: subscript, underline: underline}) do
    quotes = %{?" => [], ?' => [], left: %{}, post: post, task: task, strikethrough: strikethrough, subscript: subscript, underline: underline}
    process_emphasis(tokens, [], [], %{}, quotes)
  end

  @spec process_emphasis([scanned_token()], [entry()], bottom :: [resolved_token()], openers_bottom(), quotes()) :: [parsed()]
  defp process_emphasis([{:delim, start, stop, byte, can_open, can_close, line, base} | rest], stack, bottom, openers_bottom, quotes)
       when byte == ?" or byte == ?' do
    sourcepos = %Sourcepos{start: {line, start + 1 + base}, end: {line, stop + base}}

    {token, quotes} =
      case quotes do
        %{^byte => [opener | openers], left: left} when can_close ->
          {{:text, sourcepos, quote_text(byte, true)}, %{quotes | byte => openers, left: Map.put(left, opener, true)}}

        %{^byte => openers} when can_open ->
          {{:quote, stop, sourcepos, byte, can_close}, %{quotes | byte => [stop | openers]}}

        _ ->
          {{:text, sourcepos, quote_text(byte, can_close)}, quotes}
      end

    {stack, bottom} = push_token(stack, bottom, token)
    process_emphasis(rest, stack, bottom, openers_bottom, quotes)
  end

  defp process_emphasis([{:delim, start, stop, byte, can_open, true, line, base} | rest], stack, bottom, openers_bottom, quotes) do
    closer = {byte, stop, stop - start, stop - start, can_open, line, base}
    {stack, bottom, openers_bottom, quotes} = close_delimiter(closer, stack, bottom, openers_bottom, quotes)
    process_emphasis(rest, stack, bottom, openers_bottom, quotes)
  end

  defp process_emphasis([{:delim, start, stop, byte, true, false, line, base} | rest], stack, bottom, openers_bottom, quotes) do
    process_emphasis(rest, [{{byte, stop, stop - start, stop - start, start, false, line, base}, []} | stack], bottom, openers_bottom, quotes)
  end

  defp process_emphasis([token | rest], [{delimiter, tokens} | stack], bottom, openers_bottom, quotes) do
    process_emphasis(rest, [{delimiter, [token | tokens]} | stack], bottom, openers_bottom, quotes)
  end

  defp process_emphasis([token | rest], [], bottom, openers_bottom, quotes),
    do: process_emphasis(rest, [], [token | bottom], openers_bottom, quotes)

  # What is left on the stack is text.
  defp process_emphasis([], stack, bottom, _openers_bottom, quotes) do
    stack
    |> Enum.reverse()
    |> Enum.reduce(bottom, fn {delimiter, tokens}, below -> tokens ++ [delimiter_text(delimiter) | below] end)
    |> top_nodes(quotes)
  end

  # One closer, as `{byte, position, length, count, can_open, line, base}`:
  # `count` of its delimiters are left, and they end at `position`.
  @spec close_delimiter(closer(), [entry()], bottom :: [resolved_token()], openers_bottom(), quotes()) :: emphasis_state()
  defp close_delimiter({byte, position, length, count, can_open, line, base} = closer, stack, bottom, openers_bottom, quotes) do
    ix = {byte, can_open, rem(length, 3)}

    case find_opener(stack, closer, Map.get(openers_bottom, ix, 0), []) do
      nil ->
        openers_bottom = Map.put(openers_bottom, ix, position)

        if can_open do
          {[{{byte, position, length, count, position - count, true, line, base}, []} | stack], bottom, openers_bottom, quotes}
        else
          {stack, bottom} = push_token(stack, bottom, delimiter_text({byte, position, length, count, position - count, true, line, base}))
          {stack, bottom, openers_bottom, quotes}
        end

      {{{^byte, _opener_position, _opener_length, opener_count, _opener_start, _opener_can_close, _opener_line, _opener_base} = opener, tokens},
       between, stack} ->
        # `insert_emph`: the delimiters between the two are text inside the new node.
        tokens = Enum.reduce(between, tokens, fn {delimiter, tokens}, inside -> tokens ++ [delimiter_text(delimiter) | inside] end)
        use_delims = if byte != ?^ and count >= 2 and opener_count >= 2, do: 2, else: 1
        # A quote opened after the opener cannot be closed after the closer.
        opener_position = elem(opener, 1)
        quotes = %{quotes | ?" => drop_after(Map.fetch!(quotes, ?"), opener_position), ?' => drop_after(Map.fetch!(quotes, ?'), opener_position)}
        close_delimiter_with(closer, {opener, tokens}, use_delims, stack, bottom, openers_bottom, quotes)
    end
  end

  # A "~" run closes only a run of its own length. Otherwise both runs and
  # the delimiters between them are text, and none of them opens or closes
  # anything after that.
  @spec close_delimiter_with(closer(), entry(), use_delims :: 1 | 2, [entry()], bottom :: [resolved_token()], openers_bottom(), quotes()) ::
          emphasis_state()
  defp close_delimiter_with({?~, _, _, count, _, _, _} = closer, {opener, tokens}, use_delims, stack, bottom, openers_bottom, quotes)
       when count != use_delims or elem(opener, 3) != use_delims do
    {?~, position, length, count, _can_open, line, base} = closer
    text = delimiter_text({?~, position, length, count, position - count, true, line, base})
    {stack, bottom} = push_tokens(stack, bottom, [text | tokens] ++ [delimiter_text(opener)])
    {stack, bottom, openers_bottom, quotes}
  end

  defp close_delimiter_with(closer, {opener, tokens}, use_delims, stack, bottom, openers_bottom, quotes) do
    {byte, position, length, count, can_open, line, base} = closer
    {^byte, opener_position, opener_length, opener_count, opener_start, opener_can_close, opener_line, opener_base} = opener
    opener_count = opener_count - use_delims
    count = count - use_delims
    nodes = to_nodes(tokens, quotes)

    # From the first delimiter used of the opener to the last one used of the closer.
    sourcepos = %Sourcepos{start: {opener_line, opener_start + opener_count + 1 + opener_base}, end: {line, position - count + base}}

    emph =
      cond do
        byte == ?~ and quotes.subscript and use_delims == 1 -> %Subscript{nodes: nodes, sourcepos: sourcepos}
        byte == ?~ and quotes.strikethrough -> %Strikethrough{nodes: nodes, sourcepos: sourcepos}
        byte == ?~ -> %EscapedTag{literal: :binary.copy("~", use_delims), nodes: nodes, sourcepos: sourcepos}
        byte == ?^ -> %Superscript{nodes: nodes, sourcepos: sourcepos}
        byte == ?= -> %Highlight{nodes: nodes, sourcepos: sourcepos}
        byte == ?+ -> %Insert{nodes: nodes, sourcepos: sourcepos}
        byte == ?| and use_delims == 2 -> %SpoileredText{nodes: nodes, sourcepos: sourcepos}
        byte == ?| -> %EscapedTag{literal: "|", nodes: nodes, sourcepos: sourcepos}
        byte == ?_ and quotes.underline and use_delims == 2 -> %Underline{nodes: nodes, sourcepos: sourcepos}
        use_delims == 1 -> %Emph{nodes: nodes, sourcepos: sourcepos}
        true -> %Strong{nodes: nodes, sourcepos: sourcepos}
      end

    emph = {:node, emph}

    {stack, bottom} =
      if opener_count == 0 do
        push_token(stack, bottom, emph)
      else
        opener = {byte, opener_position, opener_length, opener_count, opener_start, opener_can_close, opener_line, opener_base}
        {[{opener, [emph]} | stack], bottom}
      end

    if count == 0,
      do: {stack, bottom, openers_bottom, quotes},
      else: close_delimiter({byte, position, length, count, can_open, line, base}, stack, bottom, openers_bottom, quotes)
  end

  @spec drop_after([offset()], offset()) :: [offset()]
  defp drop_after([position | positions], opener_position) when position > opener_position, do: drop_after(positions, opener_position)
  defp drop_after(positions, _opener_position), do: positions

  # Walks down the stack to the opener of `closer`. Returns the opener's entry,
  # the entries above it, lowest first, and the stack below it.
  @spec find_opener([entry()], closer(), offset(), [entry()]) :: {entry(), between :: [entry()], below :: [entry()]} | nil
  defp find_opener(
         [{{opener_byte, opener_position, opener_length, _count, _start, opener_can_close, _line, _base}, _tokens} = entry | stack],
         closer,
         openers_bottom,
         between
       )
       when opener_position >= openers_bottom do
    {byte, _position, length, _count, can_open, _line, _base} = closer

    # Every entry can open. When one of the two runs can both open and close,
    # their lengths must not add up to a multiple of 3 unless both are one
    # (rules 9 and 10 of https://spec.commonmark.org/0.31.2/#emphasis-and-strong-emphasis).
    odd_match =
      byte != ?| and (can_open or opener_can_close) and rem(opener_length + length, 3) == 0 and
        not (rem(opener_length, 3) == 0 and rem(length, 3) == 0)

    if opener_byte == byte and not odd_match,
      do: {entry, between, stack},
      else: find_opener(stack, closer, openers_bottom, [entry | between])
  end

  defp find_opener(_stack, _closer, _openers_bottom, _between), do: nil

  @spec push_token([entry()], [resolved_token()], resolved_token()) :: {[entry()], bottom :: [resolved_token()]}
  defp push_token([{delimiter, tokens} | stack], bottom, token), do: {[{delimiter, [token | tokens]} | stack], bottom}
  defp push_token([], bottom, token), do: {[], [token | bottom]}

  # `tokens` are reversed, as the tokens they go on.
  @spec push_tokens([entry()], [resolved_token()], [resolved_token()]) :: {[entry()], bottom :: [resolved_token()]}
  defp push_tokens([{delimiter, existing} | stack], bottom, tokens), do: {[{delimiter, tokens ++ existing} | stack], bottom}
  defp push_tokens([], bottom, tokens), do: {[], tokens ++ bottom}

  @spec delimiter_text(opener()) :: text_token()
  defp delimiter_text({byte, _position, _length, count, start, _can_close, line, base}) do
    {:text, %Sourcepos{start: {line, start + 1 + base}, end: {line, start + count + base}}, :binary.copy(<<byte>>, count)}
  end

  @spec to_nodes([resolved_token()], quotes()) :: [inline()] | [restored()]
  defp to_nodes(tokens, %{post: nil} = quotes), do: to_nodes(tokens, quotes, [], [])

  defp to_nodes(tokens, %{post: {_relaxed, escaped_pipes} = post} = quotes) do
    {texts, nodes} = to_post_nodes(tokens, quotes, [], [])
    restored(post_texts(texts, post, nodes), escaped_pipes)
  end

  @spec to_nodes([resolved_token()], quotes(), [text_part()], [inline()]) :: [inline()]
  defp to_nodes([{kind, sourcepos, literal} | tokens], quotes, texts, nodes) when kind == :text or kind == :escaped,
    do: to_nodes(tokens, quotes, [{sourcepos, literal} | texts], nodes)

  defp to_nodes([{:node, node} | tokens], quotes, texts, nodes), do: to_nodes(tokens, quotes, [], [node | text_node(texts, nodes)])

  defp to_nodes([{:quote, _, _, _, _} = token | tokens], quotes, texts, nodes),
    do: to_nodes([quote_token(token, quotes) | tokens], quotes, texts, nodes)

  defp to_nodes([], _quotes, texts, nodes), do: text_node(texts, nodes)

  @spec quote_token(quote_token(), quotes()) :: text_token()
  defp quote_token({:quote, position, sourcepos, byte, can_close}, %{left: left}),
    do: {:text, sourcepos, if(is_map_key(left, position), do: left_quote(byte), else: quote_text(byte, can_close))}

  @spec text_node([text_part()], [inline()]) :: [inline()]
  defp text_node([], nodes), do: nodes

  defp text_node([{%Sourcepos{start: start}, _literal} | _] = texts, nodes) do
    {%Sourcepos{end: stop}, _literal} = List.last(texts)

    case IO.iodata_to_binary(for {_sourcepos, literal} <- texts, do: literal) do
      <<>> -> nodes
      literal -> [%Text{literal: literal, sourcepos: %Sourcepos{start: start, end: stop}} | nodes]
    end
  end

  @spec top_nodes([resolved_token()], quotes()) :: [parsed()]
  defp top_nodes(tokens, %{task: nil} = quotes), do: to_nodes(tokens, quotes)

  defp top_nodes(tokens, %{post: {_relaxed, escaped_pipes} = post, task: task} = quotes) do
    {texts, nodes} = to_post_nodes(tokens, quotes, [], [])

    case task_texts(texts, post, task, nodes) do
      {nil, nodes} -> restored(nodes, escaped_pipes)
      {marker, nodes} -> [marker | restored(nodes, escaped_pipes)]
    end
  end

  @spec restored([inline()], Table.positions()) :: [inline()] | [restored()]
  defp restored(nodes, {}), do: nodes
  defp restored(nodes, _escaped_pipes), do: for(node <- nodes, do: {:restored, node})

  @spec to_post_nodes([resolved_token()], quotes(), [text_part()], [inline()]) :: {[text_part()], [inline()]}
  defp to_post_nodes([{:text, sourcepos, literal} | tokens], quotes, texts, nodes),
    do: to_post_nodes(tokens, quotes, [{sourcepos, literal} | texts], nodes)

  defp to_post_nodes([{:escaped, %Sourcepos{start: position}, literal} | tokens], %{post: {_relaxed, escaped_pipes}} = quotes, texts, nodes) do
    position = Table.restore_position(escaped_pipes, position)
    escaped = %Text{literal: literal, sourcepos: %Sourcepos{start: position, end: position}}
    to_post_nodes(tokens, quotes, [], join_texts([escaped], post_texts(texts, quotes.post, nodes)))
  end

  defp to_post_nodes([{:node, node} | tokens], %{post: {_relaxed, escaped_pipes}} = quotes, texts, nodes),
    do: to_post_nodes(tokens, quotes, [], [Table.restore_node(node, escaped_pipes) | post_texts(texts, quotes.post, nodes)])

  defp to_post_nodes([{:quote, _, _, _, _} = token | tokens], quotes, texts, nodes),
    do: to_post_nodes([quote_token(token, quotes) | tokens], quotes, texts, nodes)

  defp to_post_nodes([], _quotes, texts, nodes), do: {texts, nodes}

  @spec post_texts([text_part()], post(), [inline()]) :: [inline()]
  defp post_texts([], _post, nodes), do: nodes

  defp post_texts(texts, {relaxed, escaped_pipes}, nodes) do
    {literal, items} = joined(texts, escaped_pipes)
    join_texts(text_or_emails(literal, items, relaxed), nodes)
  end

  @spec joined([text_part()], Table.positions()) :: {literal :: binary(), [Spx.item()]}
  defp joined(texts, escaped_pipes) do
    literal = IO.iodata_to_binary(for {_sourcepos, literal} <- texts, do: literal)
    {literal, Table.restore_items(for({sourcepos, literal} <- texts, do: {sourcepos, byte_size(literal)}), escaped_pipes)}
  end

  @spec text_or_emails(binary(), [Spx.item()], relaxed :: boolean() | nil) :: [Text.t() | Link.t()]
  defp text_or_emails(<<>>, _items, _relaxed), do: []
  defp text_or_emails(literal, items, nil), do: [%Text{literal: literal, sourcepos: joined_sourcepos(items)}]
  defp text_or_emails(literal, items, relaxed), do: Autolink.emails(literal, items, relaxed)

  @spec joined_sourcepos([Spx.item(), ...]) :: Sourcepos.t()
  defp joined_sourcepos([{%Sourcepos{start: start}, _size} | _] = items) do
    {%Sourcepos{end: stop}, _size} = List.last(items)
    %Sourcepos{start: start, end: stop}
  end

  @spec join_texts([Text.t() | Link.t()], [inline()]) :: [inline()]
  defp join_texts([], nodes), do: nodes

  defp join_texts(texts, [%Text{literal: literal, sourcepos: %Sourcepos{end: stop}} | nodes] = following) do
    case List.pop_at(texts, -1) do
      {%Text{literal: last, sourcepos: sourcepos}, texts} -> texts ++ [%Text{literal: last <> literal, sourcepos: %{sourcepos | end: stop}} | nodes]
      _link -> texts ++ following
    end
  end

  defp join_texts(texts, nodes), do: texts ++ nodes

  @spec task_texts([text_part()], post(), task(), [inline()]) :: task_result()
  defp task_texts([], _post, _task, nodes), do: {nil, nodes}

  defp task_texts(texts, {relaxed, escaped_pipes} = post, {kind, relaxed_matching}, nodes) do
    {literal, items} = joined(texts, escaped_pipes)

    with {stop, <<_::utf8>> = symbol} <- Scanners.tasklist(literal),
         true <- relaxed_matching or symbol in [" ", "x", "X"],
         true <- :binary.at(literal, stop - 1) != ?] or match?([], nodes) or match?([%break{} | _] when break in [SoftBreak, LineBreak], nodes),
         true <- Spx.literal?(items, 0, stop) do
      marker = if symbol == " ", do: "", else: symbol
      task_item(kind, marker, literal, items, stop, relaxed, nodes) || {nil, post_texts(texts, post, nodes)}
    else
      _ -> {nil, post_texts(texts, post, nodes)}
    end
  end

  @spec task_item(task_kind(), marker :: binary(), literal :: binary(), [Spx.item()], stop :: pos_integer(), relaxed :: boolean() | nil, [inline()]) ::
          task_result() | nil
  defp task_item(:cell, marker, literal, items, stop, _relaxed, []) when stop == byte_size(literal),
    do: {nil, [%MDExPure.TaskItem{checked: marker != "", marker: marker, sourcepos: joined_sourcepos(items)}]}

  defp task_item(:cell, _marker, _literal, _items, _stop, _relaxed, _nodes), do: nil

  defp task_item(:item, marker, literal, items, stop, relaxed, nodes) do
    %Sourcepos{end: {_line, end_column}} = joined_sourcepos(items)
    {consumed_column, items} = Spx.consume(items, stop)
    adjust = consumed_column + 1

    if end_column < adjust and nodes == [] do
      {{:task, marker, nil}, []}
    else
      rest = binary_part(literal, stop, byte_size(literal) - stop)
      {{:task, marker, adjust}, join_texts(text_or_emails(rest, items, relaxed), nodes)}
    end
  end

  @spec push_bracket(t(), image :: boolean(), text_token(), offset(), [token()]) :: step()
  defp push_bracket(%{brackets: brackets, depth: depth} = subject, image, opener, pos, tokens) do
    brackets =
      case brackets do
        [{last_image, position, _bracket_after, last_opener, outer} | rest] -> [{last_image, position, true, last_opener, outer} | rest]
        [] -> []
      end

    {%{subject | brackets: [{image, pos, false, opener, tokens} | brackets], depth: depth + 1}, pos, []}
  end

  # Drops the innermost bracket, whose opener and tokens become tokens of the scope around it.
  @spec pop_bracket(t(), [token()]) :: {t(), [token(), ...]}
  defp pop_bracket(%{brackets: [{_image, _position, _bracket_after, opener, outer} | brackets], depth: depth} = subject, tokens) do
    {%{subject | brackets: brackets, depth: depth - 1, dead_link_openers: min(subject.dead_link_openers, depth - 1)}, splice(tokens, opener, outer)}
  end

  # Not `tokens ++ [opener | outer]`: a bracket closed n levels deep would be copied n times.
  @spec splice([token()], text_token(), [token()]) :: [token(), ...]
  defp splice([], opener, outer), do: [opener | outer]
  defp splice(tokens, opener, outer), do: [{:splice, tokens}, opener | outer]

  # Reversed tokens, with the spliced ones in place, in source order.
  @spec flatten([token()], [scanned_token()]) :: [scanned_token()]
  defp flatten([{:splice, spliced} | tokens], flat), do: flatten(tokens, flatten(spliced, flat))
  defp flatten([token | tokens], flat), do: flatten(tokens, [token | flat])
  defp flatten([], flat), do: flat

  @spec handle_close_bracket(t(), offset(), [token()]) :: step()
  defp handle_close_bracket(%{brackets: []} = subject, pos, tokens), do: {subject, pos + 1, [{:text, sourcepos(subject, pos, pos), "]"} | tokens]}

  defp handle_close_bracket(%{input: input, len: len, brackets: [{image, position, bracket_after, _opener, _outer} | _]} = subject, pos, tokens) do
    initial_pos = pos + 1

    with true <- image or subject.depth > subject.dead_link_openers,
         true <- image or not subject.ignore_empty_links or Enum.any?(tokens, &non_blank?/1),
         nil <- inline_link(input, len, initial_pos),
         nil <- reference_link(subject, initial_pos, position, bracket_after) do
      footnote_reference(subject, pos, position, bracket_after) || no_match(subject, pos, tokens)
    else
      false -> no_match(subject, pos, tokens)
      {endpos, url, title, refmap} -> close_bracket_match(%{subject | refmap: refmap}, tokens, url, title, initial_pos, endpos)
      {endpos, url, title} -> close_bracket_match(subject, tokens, url, title, initial_pos, endpos)
    end
  end

  # For `render: [ignore_empty_links: true]`: whether a token of a link text is
  # anything but spaces and tabs.
  @spec non_blank?(token()) :: boolean()
  defp non_blank?({:text, _sourcepos, literal}), do: not blank_to_line_end?(literal)
  defp non_blank?(_token), do: true

  @spec blank_to_line_end?(binary()) :: boolean()
  defp blank_to_line_end?(<<byte, rest::binary>>) when byte == ?\s or byte == ?\t, do: blank_to_line_end?(rest)
  defp blank_to_line_end?(<<byte, _::binary>>) when byte == ?\n or byte == ?\r, do: true
  defp blank_to_line_end?(rest), do: rest == <<>>

  @spec footnote_reference(t(), offset(), offset(), bracket_after :: boolean()) :: step() | nil
  defp footnote_reference(%{footnotes: footnotes, input: input} = subject, pos, position, false) when footnotes != nil do
    with <<?^, label::binary>> <- binary_part(input, position, pos - position),
         true <- MapSet.member?(footnotes, Strings.normalize_label(label)) do
      %{brackets: [{_image, _position, _bracket_after, {:text, %Sourcepos{start: start}, _literal}, outer} | brackets], depth: depth} = subject
      %Sourcepos{end: stop} = sourcepos(subject, pos, pos)

      reference = %MDExPure.FootnoteReference{
        name: label,
        texts: [{"^" <> label, byte_size(label) + 1}],
        ref_num: 0,
        ix: 0,
        sourcepos: %Sourcepos{start: start, end: stop}
      }

      subject = %{subject | brackets: brackets, depth: depth - 1, dead_link_openers: min(subject.dead_link_openers, depth - 1)}
      {subject, pos + 1, [{:node, reference} | outer]}
    else
      _ -> nil
    end
  end

  defp footnote_reference(_subject, _pos, _position, _bracket_after), do: nil

  @spec no_match(t(), offset(), [token()]) :: step()
  defp no_match(subject, pos, tokens) do
    {subject, tokens} = pop_bracket(subject, tokens)
    {subject, pos + 1, [{:text, sourcepos(subject, pos, pos), "]"} | tokens]}
  end

  # A link destination and title in parentheses, from the "(" at `pos`.
  @spec inline_link(binary(), non_neg_integer(), pos_integer()) :: {stop :: pos_integer(), url :: binary(), title :: binary()} | nil
  defp inline_link(input, len, pos) when pos < len do
    with ?( <- :binary.at(input, pos),
         starturl = pos + 1 + spacechars(input, len, pos + 1),
         true <- starturl < len,
         {url, size} <- manual_scan_link_url(binary_part(input, starturl, len - starturl)),
         endurl = starturl + size,
         starttitle = endurl + spacechars(input, len, endurl),
         endtitle =
           if(starttitle == endurl, do: starttitle, else: starttitle + (Scanners.link_title(binary_part(input, starttitle, len - starttitle)) || 0)),
         endall = endtitle + spacechars(input, len, endtitle),
         true <- endall < len and :binary.at(input, endall) == ?) do
      {endall + 1, Strings.clean_url(url), Strings.clean_title(binary_part(input, starttitle, endtitle - starttitle))}
    else
      _ -> nil
    end
  end

  defp inline_link(_input, _len, _pos), do: nil

  @spec spacechars(binary(), non_neg_integer(), offset()) :: non_neg_integer()
  defp spacechars(input, len, pos), do: Scanners.spacechars(binary_part(input, pos, len - pos)) || 0

  # A full (`[text][label]`), collapsed (`[text][]`) or shortcut (`[text]`)
  # reference, from after the "]" that closes the text.
  @spec reference_link(t(), offset(), offset(), bracket_after :: boolean()) :: {stop :: offset(), url :: binary(), title :: binary(), refmap()} | nil
  defp reference_link(%{input: input, refmap: refmap}, initial_pos, position, bracket_after) do
    {label, pos} =
      case link_label(input, initial_pos) do
        # The text is the label, unless a bracket was opened inside it.
        {<<>>, pos} when not bracket_after -> {binary_part(input, position, initial_pos - 1 - position), pos}
        {label, pos} -> {label, pos}
        nil when not bracket_after -> {binary_part(input, position, initial_pos - 1 - position), initial_pos}
        nil -> {nil, initial_pos}
      end

    with true <- label != nil,
         {%{url: url, title: title}, refmap} <- lookup(refmap, Strings.normalize_label(label)) do
      {pos, url, title, refmap}
    else
      _ -> nil
    end
  end

  @spec close_bracket_match(t(), [token()], url :: binary(), title :: binary(), offset(), offset()) :: step()
  defp close_bracket_match(
         %{brackets: [{image, _position, _bracket_after, opener, outer} | brackets], depth: depth} = subject,
         tokens,
         url,
         title,
         after_link_text_pos,
         pos
       ) do
    {:text, %{start: start}, _literal} = opener
    nodes = process_emphasis(flatten(tokens, []), nil, nil, subject)
    # From the opening bracket to the last byte of the destination or label.
    sourcepos = %Sourcepos{start: start, end: {subject.line, pos + subject.column_offset + subject.line_offset}}

    node =
      if image,
        do: %Image{nodes: nodes, url: url, title: title, sourcepos: sourcepos},
        else: %Link{nodes: nodes, url: url, title: title, sourcepos: sourcepos}

    {subject, node} = adjust_node_newlines(subject, node, pos, pos - after_link_text_pos, 0)
    {subject, node, pos} = if subject.link_attributes, do: handle_potential_attribute(subject, node, pos), else: {subject, node, pos}
    depth = depth - 1
    # A link cannot hold a link: the brackets still open cannot become one.
    dead_link_openers = if image, do: min(subject.dead_link_openers, depth), else: depth

    {%{subject | brackets: brackets, depth: depth, dead_link_openers: dead_link_openers}, pos, [{:node, node} | outer]}
  end

  ## Source positions

  # comrak's `Subject::make_inline`: the position of the bytes `start..stop`
  # of the input, both included, on the line the parser is on.
  @spec sourcepos(t(), offset(), offset()) :: Sourcepos.t()
  defp sourcepos(%{line: line, column_offset: column_offset, line_offset: line_offset}, start, stop) do
    base = column_offset + line_offset + 1
    %Sourcepos{start: {line, start + base}, end: {line, stop + base}}
  end

  # For a node that can span lines without the parser reading a line ending:
  # a code span, raw HTML, a link destination. `pos` is the offset after the
  # node, and the line endings are counted in the `matchlen` bytes that end
  # `extra` bytes before `pos`.
  @spec adjust_node_newlines(t(), spanning, offset(), non_neg_integer(), non_neg_integer()) :: {t(), spanning} when spanning: spanning_node()
  defp adjust_node_newlines(%{input: input} = subject, node, pos, matchlen, extra) do
    start = pos - matchlen - extra

    case :binary.matches(input, "\n", scope: {start, matchlen}) do
      [] ->
        {subject, node}

      newlines ->
        {last, 1} = List.last(newlines)
        since_newline = pos - extra - last - 1
        line = subject.line + length(newlines)
        %Sourcepos{end: {end_line, _column}} = sourcepos = node.sourcepos
        column = elem(subject.line_offsets, line - subject.block_line) + since_newline + extra
        node = %{node | sourcepos: %{sourcepos | end: {end_line + length(newlines), column}}}
        {%{subject | line: line, column_offset: -pos + since_newline + extra}, node}
    end
  end

  @spec handle_potential_attribute(t(), attributed, offset()) :: {t(), attributed, offset()} when attributed: attributed_node()
  defp handle_potential_attribute(%{input: input} = subject, node, pos) do
    case Attributes.parse_chained(input, pos, subject.rejected_attribute_openers) do
      {nil, rejected} ->
        {%{subject | rejected_attribute_openers: rejected}, node, pos}

      {{attrs, len}, rejected} ->
        subject = %{subject | rejected_attribute_openers: rejected}
        %Sourcepos{end: {end_line, end_column}} = sourcepos = node.sourcepos

        case :binary.matches(input, "\n", scope: {pos, len}) do
          [] ->
            {subject, %{node | attrs: attrs, sourcepos: %{sourcepos | end: {end_line, end_column + len}}}, pos + len}

          newlines ->
            {last, 1} = List.last(newlines)
            since_newline = pos + len - last - 1
            line = subject.line + length(newlines)
            column = elem(subject.line_offsets, line - subject.block_line) + since_newline
            node = %{node | attrs: attrs, sourcepos: %{sourcepos | end: {end_line + length(newlines), column}}}
            {%{subject | line: line, column_offset: -(pos + len) + since_newline}, node, pos + len}
        end
    end
  end

  ## Input scanning

  @spec skip_spaces(binary(), offset()) :: offset()
  defp skip_spaces(input, pos) do
    case input do
      <<_::binary-size(^pos), byte, _::binary>> when byte == ?\s or byte == ?\t -> skip_spaces(input, pos + 1)
      _ -> pos
    end
  end

  # The offset after the run of `byte` that starts at `pos`.
  @spec take_while(binary(), offset(), byte()) :: offset()
  defp take_while(input, pos, byte) do
    <<_::binary-size(^pos), rest::binary>> = input
    take_while_run(rest, pos, byte)
  end

  @spec take_while_run(binary(), offset(), byte()) :: offset()
  defp take_while_run(<<byte, rest::binary>>, pos, byte), do: take_while_run(rest, pos + 1, byte)
  defp take_while_run(_rest, pos, _byte), do: pos

  # The offset after the backtick run that closes a code span opened by
  # `openticklength` backticks. `backticks` remembers where the last run of each
  # length seen starts: once a scan has reached the end of the input, it says
  # without a scan that a run length has no closer left.
  @spec scan_to_closing_backtick(t(), offset(), pos_integer()) :: {offset() | nil, t()}
  defp scan_to_closing_backtick(subject, _pos, openticklength) when openticklength > @maxbackticks, do: {nil, subject}

  defp scan_to_closing_backtick(%{scanned_for_backticks: scanned, backticks: backticks} = subject, pos, openticklength) do
    if scanned and Map.get(backticks, openticklength, 0) <= pos,
      do: {nil, subject},
      else: scan_to_closing_backtick(subject, pos, openticklength, backticks)
  end

  @spec scan_to_closing_backtick(t(), offset(), pos_integer(), backticks()) :: {offset() | nil, t()}
  defp scan_to_closing_backtick(%{input: input, len: len} = subject, pos, openticklength, backticks) do
    case :binary.match(input, "`", scope: {pos, len - pos}) do
      :nomatch ->
        {nil, %{subject | backticks: backticks, scanned_for_backticks: true}}

      {start, 1} ->
        pos = take_while(input, start, ?`)
        numticks = pos - start
        backticks = if numticks <= @maxbackticks, do: Map.put(backticks, numticks, start), else: backticks

        if numticks == openticklength,
          do: {pos, %{subject | backticks: backticks}},
          else: scan_to_closing_backtick(subject, pos, openticklength, backticks)
    end
  end

  @spec get_before_char(binary(), offset(), [skip_byte()], walk()) :: {char(), offset() | nil, walk()}
  defp get_before_char(_input, 0, _skip, walk), do: {?\n, nil, walk}

  defp get_before_char(input, pos, [], walk) do
    case :binary.at(input, pos - 1) do
      byte when byte < 0x80 ->
        {read_char(byte), pos - 1, walk}

      _ ->
        start = char_start(input, pos - 1)
        {char_at(input, start), start, walk}
    end
  end

  defp get_before_char(input, pos, skip, walk) do
    start = skip_back(input, pos - 1, skip, walk)
    if :binary.at(input, start) in skip, do: {?\n, nil, {pos, start}}, else: {char_at(input, start), start, {pos, start}}
  end

  @spec char_start(binary(), offset()) :: offset()
  defp char_start(input, pos) when pos > 0 do
    if :binary.at(input, pos) >>> 6 == 2, do: char_start(input, pos - 1), else: pos
  end

  defp char_start(_input, 0), do: 0

  @spec skip_back(binary(), offset(), [skip_byte()], walk()) :: offset()
  defp skip_back(_input, pos, _skip, {walked_pos, start}) when pos + 1 == walked_pos, do: start
  defp skip_back(_input, 0, _skip, _walk), do: 0

  defp skip_back(input, pos, skip, walk) do
    byte = :binary.at(input, pos)
    if byte >>> 6 == 2 or byte in skip, do: skip_back(input, pos - 1, skip, walk), else: pos
  end

  @spec get_after_char(binary(), non_neg_integer(), offset(), [skip_byte()], walk() | nil) :: {char(), walk() | nil}
  defp get_after_char(_input, len, pos, _skip, walk) when pos >= len, do: {?\n, walk}
  defp get_after_char(input, _len, pos, [], walk), do: {char_at(input, pos), walk}

  defp get_after_char(input, len, pos, skip, walk) do
    {stop, walk} =
      case walk do
        {walked_pos, stop} when pos >= walked_pos and pos <= stop -> {stop, walk}
        _ -> with stop <- skip_forward(input, pos, len - 1, skip), do: {stop, {pos, stop}}
      end

    if :binary.at(input, stop) in skip, do: {?\n, walk}, else: {char_at(input, stop), walk}
  end

  @spec skip_forward(binary(), offset(), last :: offset(), [skip_byte()]) :: offset()
  defp skip_forward(input, pos, last, skip) when pos < last do
    if :binary.at(input, pos) in skip, do: skip_forward(input, pos + 1, last, skip), else: pos
  end

  defp skip_forward(_input, pos, _last, _skip), do: pos

  @spec char_at(binary(), offset()) :: char()
  defp char_at(input, pos) do
    case input do
      <<_::binary-size(^pos), char::utf8, _::binary>> -> read_char(char)
      # Not reached with valid UTF-8, which is all comrak can be given.
      _ -> 0xFFFD
    end
  end

  @spec read_char(char()) :: char()
  defp read_char(0), do: 0xFFFD
  defp read_char(char), do: char

  # The offset after the run of `byte` that starts at `pos`, and whether the run can open and close emphasis.
  @spec scan_delims(t(), offset(), emphasis_byte() | quote_byte()) :: {t(), offset(), can_open :: boolean(), can_close :: boolean()}
  defp scan_delims(%{input: input, len: len, skip: skip} = subject, startpos, byte) do
    {before_char, before_pos, before_char_walk} = get_before_char(input, startpos, skip, subject.before_char_walk)
    pos = if byte == ?" or byte == ?', do: startpos + 1, else: take_while(input, startpos, byte)
    {after_char, after_char_walk} = get_after_char(input, len, pos, skip, subject.after_char_walk)
    subject = if skip == [], do: subject, else: %{subject | before_char_walk: before_char_walk, after_char_walk: after_char_walk}

    before_whitespace = is_whitespace(before_char)
    after_whitespace = is_whitespace(after_char)
    before_punctuation = cmark_punctuation?(before_char)
    after_punctuation = cmark_punctuation?(after_char)
    ignore_punctuation = byte == ?^ or (byte == ?~ and subject.subscript and pos - startpos == 1)

    {subject, left_before, right_before, opens_inside_word} =
      if subject.cjk_friendly_emphasis,
        do: cjk_flanking(subject, before_char, before_pos, before_punctuation, after_char),
        else: {subject, before_punctuation, before_punctuation, before_punctuation}

    left_flanking = not after_whitespace and (ignore_punctuation or not after_punctuation or before_whitespace or left_before)
    right_flanking = not before_whitespace and (ignore_punctuation or not right_before or after_whitespace or after_punctuation)

    cond do
      byte == ?| and pos - startpos >= 2 ->
        {subject, pos, true, true}

      byte == ?_ ->
        {subject, pos, left_flanking and (not right_flanking or opens_inside_word), right_flanking and (not left_flanking or after_punctuation)}

      byte == ?" or byte == ?' ->
        can_open = left_flanking and (not right_flanking or before_char == ?( or before_char == ?[) and before_char != ?] and before_char != ?)
        {subject, pos, can_open, right_flanking}

      true ->
        {subject, pos, left_flanking, right_flanking}
    end
  end

  @spec cjk_flanking(t(), char(), offset() | nil, boolean(), char()) ::
          {t(), left_before :: boolean(), right_before :: boolean(), opens_inside_word :: boolean()}
  defp cjk_flanking(subject, before_char, before_pos, before_punctuation, after_char) do
    after_cjk = Cjk.cjk?(after_char)

    if Cjk.non_emoji_general_purpose_vs?(before_char) do
      {two_before_char, _pos, walk} = get_before_char(subject.input, before_pos, subject.skip, subject.two_before_char_walk)
      subject = if subject.skip == [], do: subject, else: %{subject | two_before_char_walk: walk}
      two_before_cjk = Cjk.cjk?(two_before_char)
      two_before_punctuation = cmark_punctuation?(two_before_char)
      ambiguous = Cjk.ambiguous_punctuation_candidate?(two_before_char) and before_char == 0xFE01

      {subject, after_cjk or two_before_cjk or two_before_punctuation or ambiguous,
       not after_cjk and not two_before_cjk and two_before_punctuation and not ambiguous, two_before_punctuation}
    else
      {subject, after_cjk or Cjk.cjk_or_ideographic_vs?(before_char) or before_punctuation,
       not after_cjk and not Cjk.cjk?(before_char) and before_punctuation, before_punctuation}
    end
  end

  # comrak's `is_cmark_punctuation`: the general categories P and S.
  @spec cmark_punctuation?(char()) :: boolean()
  defp cmark_punctuation?(char) when char < 0x80, do: ispunct(char)
  defp cmark_punctuation?(char), do: Unicode.punctuation?(char)

  ## Links

  # The raw label that starts with the "[" at `startpos`, trimmed, and the offset after its "]".
  @spec link_label(binary(), offset()) :: {label :: binary(), stop :: pos_integer()} | nil
  defp link_label(input, startpos) do
    with <<_::binary-size(^startpos), ?[, rest::binary>> <- input,
         endpos when is_integer(endpos) <- link_label_end(rest, startpos + 1, 0) do
      {Strings.trim_slice(binary_part(input, startpos + 1, endpos - startpos - 1)), endpos + 1}
    else
      _ -> nil
    end
  end

  @spec link_label_end(binary(), pos_integer(), non_neg_integer()) :: pos_integer() | nil
  defp link_label_end(_rest, _pos, length) when length > @max_link_label_length, do: nil
  defp link_label_end(<<?], _::binary>>, pos, _length), do: pos
  defp link_label_end(<<?[, _::binary>>, _pos, _length), do: nil
  defp link_label_end(<<?\\, byte, rest::binary>>, pos, length) when ispunct(byte), do: link_label_end(rest, pos + 2, length + 2)
  defp link_label_end(<<_, rest::binary>>, pos, length), do: link_label_end(rest, pos + 1, length + 1)
  defp link_label_end(<<>>, _pos, _length), do: nil

  # The link destination at the start of `input`, as its text and the bytes it
  # takes, or `nil`. A destination in `<>` is returned without them. As in
  # comrak, one whose ">" is the last byte of the input is not a destination.
  @spec manual_scan_link_url(binary()) :: destination() | nil
  defp manual_scan_link_url(<<?<, rest::binary>> = input), do: pointy_link_url(rest, 1, input)
  defp manual_scan_link_url(input), do: manual_scan_link_url_2(input)

  @spec pointy_link_url(binary(), pos_integer(), binary()) :: destination() | nil
  defp pointy_link_url(<<?>, rest::binary>>, i, input), do: if(rest == <<>>, do: nil, else: {binary_part(input, 1, i - 1), i + 1})
  defp pointy_link_url(<<?\\, _, rest::binary>>, i, input), do: pointy_link_url(rest, i + 2, input)
  defp pointy_link_url(<<byte, _::binary>>, _i, _input) when byte == ?\n or byte == ?<, do: nil
  defp pointy_link_url(<<_, rest::binary>>, i, input), do: pointy_link_url(rest, i + 1, input)
  defp pointy_link_url(<<>>, _i, _input), do: nil

  # Parentheses nest up to 32 deep.
  @spec manual_scan_link_url_2(binary()) :: destination() | nil
  defp manual_scan_link_url_2(input), do: link_url(input, 0, 0, input)

  @spec link_url(binary(), non_neg_integer(), 0..32, binary()) :: destination() | nil
  defp link_url(<<?\\, byte, rest::binary>>, i, nb_p, input) when ispunct(byte), do: link_url(rest, i + 2, nb_p, input)
  defp link_url(<<?(, _::binary>>, _i, 32, _input), do: nil
  defp link_url(<<?(, rest::binary>>, i, nb_p, input), do: link_url(rest, i + 1, nb_p + 1, input)
  defp link_url(<<?), _::binary>>, i, 0, input), do: {binary_part(input, 0, i), i}
  defp link_url(<<?), rest::binary>>, i, nb_p, input), do: link_url(rest, i + 1, nb_p - 1, input)
  defp link_url(<<byte, _::binary>>, 0, _nb_p, _input) when isspace(byte) or byte in 0x01..0x1F or byte == 0x7F, do: nil
  defp link_url(<<byte, _::binary>>, i, 0, input) when isspace(byte) or byte in 0x01..0x1F or byte == 0x7F, do: {binary_part(input, 0, i), i}
  defp link_url(<<byte, _::binary>>, _i, _nb_p, _input) when isspace(byte) or byte in 0x01..0x1F or byte == 0x7F, do: nil
  defp link_url(<<_, rest::binary>>, i, nb_p, input), do: link_url(rest, i + 1, nb_p, input)
  defp link_url(<<>>, i, 0, input) when i > 0, do: {input, i}
  defp link_url(<<>>, _i, _nb_p, _input), do: nil

  @doc """
  Reads a link reference definition from the start of `content`, the content
  of a paragraph that starts with "[".

  Returns `nil` when there is none. Otherwise returns the bytes it takes and
  the definition, with the label as written, or `nil` in place of the
  definition when its label normalizes to nothing.
  """
  @spec parse_reference_inline(binary()) :: {consumed :: pos_integer(), definition() | nil} | nil
  def parse_reference_inline(content) do
    with {label, pos} when label != <<>> <- link_label(content, 0),
         <<_::binary-size(^pos), ?:, _::binary>> <- content,
         pos = spnl(content, pos + 1),
         {url, matchlen} <- manual_scan_link_url(binary_part(content, pos, byte_size(content) - pos)),
         beforetitle = pos + matchlen,
         {title, pos} when is_integer(pos) <- reference_title(content, beforetitle) do
      case Strings.normalize_label(label) do
        <<>> -> {pos, nil}
        _ -> {pos, %{label: label, url: Strings.clean_url(url), title: Strings.clean_title(title)}}
      end
    else
      _ -> nil
    end
  end

  # The title after a destination and the offset after the line it ends. When
  # the title is followed by something else on its line, the definition ends
  # with the destination, if that ends a line.
  @spec reference_title(binary(), offset()) :: {title :: binary(), stop :: offset() | nil}
  defp reference_title(content, beforetitle) do
    pos = spnl(content, beforetitle)
    matchlen = if pos != beforetitle, do: Scanners.link_title(binary_part(content, pos, byte_size(content) - pos))

    with true <- matchlen != nil,
         endpos when endpos != nil <- skip_line_end(content, skip_spaces(content, pos + matchlen)) do
      {binary_part(content, pos, matchlen), endpos}
    else
      _ -> {<<>>, skip_line_end(content, skip_spaces(content, beforetitle))}
    end
  end

  @spec spnl(binary(), offset()) :: offset()
  defp spnl(input, pos) do
    pos = skip_spaces(input, pos)

    case skip_line_end(input, pos) do
      nil -> pos
      pos -> skip_spaces(input, pos)
    end
  end

  # The offset after the line ending at `pos`, the end of the input being one, or `nil`.
  @spec skip_line_end(binary(), offset()) :: offset() | nil
  defp skip_line_end(input, pos) do
    case input do
      <<_::binary-size(^pos), ?\n, _::binary>> -> pos + 1
      <<_::binary-size(^pos)>> -> pos
      _ -> nil
    end
  end
end
