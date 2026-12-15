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

  import MDExPure.Strings, only: [isspace: 1]

  alias MDExPure.Entity
  alias MDExPure.Parser.Attributes
  alias MDExPure.Parser.Callouts
  alias MDExPure.Parser.Comments
  alias MDExPure.Parser.Footnotes
  alias MDExPure.Parser.GridTable.Layout
  alias MDExPure.Parser.Inlines
  alias MDExPure.Parser.Math
  alias MDExPure.Parser.PhoenixHeex
  alias MDExPure.Parser.Table
  alias MDExPure.Scanners
  alias MDExPure.Strings

  @tab_stop 4
  @code_indent 4
  @max_nesting_depth 100
  @max_ref_size_floor 100_000
  # comrak's `table::MAX_AUTOCOMPLETED_CELLS`.
  @max_autocompleted_cells_floor 500_000
  @max_grid_table_depth 5

  @typep line :: binary()
  @typep line_number :: non_neg_integer()
  @typep offset :: non_neg_integer()
  @typep column :: non_neg_integer()
  @typep position :: {line :: line_number(), column :: non_neg_integer()}
  @typep byte_range :: {start :: offset(), stop :: offset()}
  @typep tuple_of(_element) :: tuple()

  @typep alert_type :: :note | :tip | :important | :warning | :caution
  @typep bullet_char :: 0 | ?* | ?+ | ?-
  @typep fence_char :: 0 | ?` | ?~
  @typep crlf_lines :: %{optional(pos_integer()) => true}
  @typep content :: [iodata()]

  @typep marker_run ::
           {start :: offset(), stop :: offset(), blank_after :: boolean(), alert :: {alert_type(), title_start :: offset()} | nil}

  @typep cell_line_span :: {start :: pos_integer(), eol :: pos_integer()}
  @typep cell_line_end :: {line :: pos_integer(), start :: pos_integer(), eol :: pos_integer()}
  @typep cell_lines_by_line :: %{optional(pos_integer()) => {ends :: tuple_of(cell_line_span()), parents :: tuple_of(non_neg_integer() | nil)}}
  @typep moved :: {from :: position(), eol :: pos_integer()}

  @typep char_columns :: {:ascii, size :: non_neg_integer()} | {:starts, tuple_of(non_neg_integer())}
  @typep char_columns_by_line :: %{optional(pos_integer()) => char_columns()}

  @typep enabled :: %{
           phoenix_heex: boolean(),
           spoiler: boolean(),
           greentext: boolean(),
           alerts: boolean(),
           multiline_block_quotes: boolean(),
           description_lists: boolean(),
           math_dollars_block: boolean(),
           grid_table: boolean(),
           ofm_callouts: boolean(),
           ofm_comments: boolean(),
           block_directive: boolean()
         }

  @typep parser :: %{
           stack: [block(), ...],
           unmatched: non_neg_integer(),
           line: line(),
           line_has_tab: boolean(),
           offset: offset(),
           column: column(),
           first_nonspace: offset(),
           first_nonspace_column: column(),
           indent: non_neg_integer(),
           blank: boolean(),
           partially_consumed_tab: boolean(),
           thematic_break_kill_pos: offset(),
           line_number: line_number(),
           curline_len: non_neg_integer(),
           curline_end_col: offset(),
           marker_run: marker_run() | nil,
           close_fence: {first_nonspace :: offset(), matched :: non_neg_integer()} | nil,
           callout_titles: non_neg_integer(),
           enabled: enabled(),
           grid_table_suppressed: boolean(),
           grid_table_depth: non_neg_integer(),
           cell_line_ends: [cell_line_end()],
           heex_block_depth: non_neg_integer(),
           last_line_length: non_neg_integer(),
           last_content_line_end: position(),
           refmap: Inlines.refmap(),
           autocompleted_cells: non_neg_integer(),
           max_autocompleted_cells: pos_integer(),
           table_row: Table.row() | nil,
           crlf_lines: crlf_lines(),
           options: MDExPure.normalized_options()
         }

  @typep matched :: {parser(), all_matched :: boolean()} | {:done, parser()}
  @typep continuation :: {continues :: boolean(), parser()} | {:done, parser()}
  @typep closed :: block() | {:blocks, [block()]} | {:link_ref_defs, link_ref_defs()} | nil

  @typep list_data :: %{
           list_type: :bullet | :ordered,
           marker_offset: non_neg_integer(),
           padding: non_neg_integer(),
           start: non_neg_integer(),
           delimiter: :period | :paren,
           bullet_char: bullet_char(),
           tight: boolean(),
           is_task_list: boolean()
         }

  @typep list_fields :: %{
           list_type: :bullet | :ordered,
           marker_offset: non_neg_integer(),
           padding: non_neg_integer(),
           start: non_neg_integer(),
           delimiter: :period | :paren,
           bullet_char: binary(),
           tight: boolean(),
           is_task_list: boolean(),
           nodes: [block_node()],
           sourcepos: MDExPure.Sourcepos.t()
         }

  @typep fragment :: %{text: binary(), eol: binary(), line: pos_integer(), byte: offset(), column: column()}

  @typep grid_table_line :: %{
           text: binary(),
           eol: binary(),
           line: pos_integer(),
           byte: offset(),
           column: column(),
           table_byte: offset(),
           table_column: column()
         }

  @typep link_ref_defs :: [link_reference_definition_block()]
  @typep container_block ::
           document_block()
           | block_quote_block()
           | multiline_block_quote_block()
           | block_directive_block()
           | alert_block()
           | callout_block()
           | callout_title_block()
           | item_block()
           | footnote_definition_block()
           | description_details_block()
           | grid_table_cell_block()

  @typep root_block :: document_block() | grid_table_cell_block()

  @typep document_block :: %{
           required(:type) => :document,
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep front_matter_block :: %{
           required(:type) => :front_matter,
           required(:literal) => binary(),
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep block_quote_block :: %{
           required(:type) => :block_quote,
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep multiline_block_quote_block :: %{
           required(:type) => :multiline_block_quote,
           required(:fence_length) => pos_integer(),
           required(:fence_offset) => non_neg_integer(),
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep block_directive_block :: %{
           required(:type) => :block_directive,
           required(:fence_length) => pos_integer(),
           required(:fence_offset) => non_neg_integer(),
           required(:info) => binary(),
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep callout_block :: %{
           required(:type) => :callout,
           required(:callout_type) => binary(),
           required(:metadata) => binary() | nil,
           required(:fold) => Callouts.fold(),
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep callout_title_block :: %{
           required(:type) => :callout_title,
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep alert_block :: %{
           required(:type) => :alert,
           required(:alert_type) => alert_type(),
           required(:title) => binary() | nil,
           required(:multiline) => boolean(),
           required(:fence_length) => pos_integer(),
           required(:fence_offset) => non_neg_integer(),
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep footnote_definition_block :: %{
           required(:type) => :footnote_definition,
           required(:name) => binary(),
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep description_list_block :: %{
           required(:type) => :description_list,
           required(:children) => [description_item_block() | link_reference_definition_block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs) => link_ref_defs(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep description_item_block :: %{
           required(:type) => :description_item,
           required(:marker_offset) => non_neg_integer(),
           required(:padding) => pos_integer(),
           required(:tight) => boolean(),
           required(:children) => [description_details_block() | description_term_block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep description_term_block :: %{
           required(:type) => :description_term,
           required(:children) => [paragraph_block() | link_reference_definition_block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean()
         }

  @typep description_details_block :: %{
           required(:type) => :description_details,
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep list_block :: %{
           required(:type) => :list,
           required(:list) => list_data(),
           required(:children) => [item_block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep item_block :: %{
           required(:type) => :item,
           required(:list) => list_data(),
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep paragraph_block :: %{
           required(:type) => :paragraph,
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs) => link_ref_defs(),
           optional(:link_ref_defs_after) => link_ref_defs(),
           optional(:table_visited) => true,
           optional(:heex_unclosed) => boolean(),
           optional(:escaped_pipes) => [position()]
         }

  @typep heading_block :: %{
           required(:type) => :heading,
           required(:level) => 1..6,
           required(:setext) => boolean(),
           required(:closed) => boolean(),
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:attrs) => MDExPure.Attributes.t(),
           optional(:link_ref_defs) => link_ref_defs(),
           optional(:link_ref_defs_after) => link_ref_defs(),
           optional(:table_visited) => true,
           optional(:heex_unclosed) => boolean()
         }

  @typep subtext_block :: %{
           required(:type) => :subtext,
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep code_block :: %{
           required(:type) => :code_block,
           required(:fenced) => boolean(),
           required(:fence_char) => fence_char(),
           required(:fence_length) => non_neg_integer(),
           required(:fence_offset) => non_neg_integer(),
           required(:info) => binary(),
           required(:literal) => binary(),
           required(:closed) => boolean(),
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:attrs) => MDExPure.Attributes.t() | nil,
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep math_block :: %{
           required(:type) => :math_block,
           required(:fence_offset) => non_neg_integer(),
           required(:literal) => binary(),
           required(:closed) => boolean(),
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep heex_block :: %{
           required(:type) => :heex_block,
           required(:node) => binary(),
           required(:literal) => binary(),
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep html_block :: %{
           required(:type) => :html_block,
           required(:block_type) => 1..7,
           required(:literal) => binary(),
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep multiline_comment_block :: %{
           required(:type) => :multiline_comment,
           required(:literal) => binary(),
           required(:closed) => boolean(),
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep thematic_break_block :: %{
           required(:type) => :thematic_break,
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep table_block :: %{
           required(:type) => :table,
           required(:alignments) => [Table.alignment()],
           required(:num_columns) => pos_integer(),
           required(:num_rows) => pos_integer(),
           required(:num_nonempty_cells) => non_neg_integer(),
           required(:children) => [table_row_block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep table_row_block :: %{
           required(:type) => :table_row,
           required(:header) => boolean(),
           required(:children) => [table_cell_block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean()
         }

  @typep table_cell_block :: %{
           required(:type) => :table_cell,
           required(:escaped_pipes) => [position()],
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean()
         }

  @typep open_grid_table_block :: %{
           required(:type) => :grid_table,
           required(:indent) => non_neg_integer(),
           required(:lines) => [grid_table_line()],
           required(:layout) => Layout.t() | nil,
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean()
         }

  @typep grid_table_block :: %{
           required(:type) => :grid_table,
           required(:indent) => non_neg_integer(),
           required(:columns) => [Layout.column()],
           required(:children) => [grid_table_row_block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_after) => link_ref_defs()
         }

  @typep grid_table_row_block :: %{
           required(:type) => :grid_table_row,
           required(:section) => Layout.section(),
           required(:children) => [grid_table_cell_block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean()
         }

  @typep grid_table_cell_block :: %{
           required(:type) => :grid_table_cell,
           required(:column) => non_neg_integer(),
           required(:colspan) => pos_integer(),
           required(:rowspan) => pos_integer(),
           required(:children) => [block()],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean(),
           optional(:link_ref_defs_first) => link_ref_defs()
         }

  @typep link_reference_definition_block :: %{
           required(:type) => :link_reference_definition,
           required(:label) => binary(),
           required(:url) => binary(),
           required(:title) => binary(),
           required(:children) => [],
           required(:content) => content(),
           required(:offsets) => [offset()],
           required(:start) => position(),
           required(:end) => position(),
           required(:last_line_blank) => boolean()
         }

  @typep block ::
           document_block()
           | front_matter_block()
           | block_quote_block()
           | multiline_block_quote_block()
           | block_directive_block()
           | alert_block()
           | callout_block()
           | callout_title_block()
           | footnote_definition_block()
           | description_list_block()
           | description_item_block()
           | description_term_block()
           | description_details_block()
           | list_block()
           | item_block()
           | paragraph_block()
           | heading_block()
           | subtext_block()
           | code_block()
           | math_block()
           | multiline_comment_block()
           | heex_block()
           | html_block()
           | thematic_break_block()
           | table_block()
           | table_row_block()
           | table_cell_block()
           | open_grid_table_block()
           | grid_table_block()
           | grid_table_row_block()
           | grid_table_cell_block()
           | link_reference_definition_block()

  @typep block_type ::
           :document
           | :front_matter
           | :block_quote
           | :multiline_block_quote
           | :block_directive
           | :alert
           | :callout
           | :callout_title
           | :footnote_definition
           | :description_list
           | :description_item
           | :description_term
           | :description_details
           | :list
           | :item
           | :paragraph
           | :heading
           | :subtext
           | :code_block
           | :math_block
           | :multiline_comment
           | :heex_block
           | :html_block
           | :thematic_break
           | :table
           | :table_row
           | :table_cell
           | :grid_table
           | :grid_table_row
           | :grid_table_cell
           | :link_reference_definition

  @typep block_data :: %{
           optional(:children) => [block()],
           optional(:content) => content(),
           optional(:offsets) => [offset()],
           optional(:escaped_pipes) => [position()],
           optional(:literal) => binary(),
           optional(:alert_type) => alert_type(),
           optional(:title) => binary() | nil,
           optional(:callout_type) => binary(),
           optional(:metadata) => binary() | nil,
           optional(:fold) => Callouts.fold(),
           optional(:multiline) => boolean(),
           optional(:fence_length) => non_neg_integer(),
           optional(:fence_offset) => non_neg_integer(),
           optional(:name) => binary(),
           optional(:marker_offset) => non_neg_integer(),
           optional(:padding) => pos_integer(),
           optional(:tight) => boolean(),
           optional(:list) => list_data(),
           optional(:level) => 1..6,
           optional(:setext) => boolean(),
           optional(:closed) => boolean(),
           optional(:fenced) => boolean(),
           optional(:fence_char) => fence_char(),
           optional(:info) => binary(),
           optional(:node) => binary(),
           optional(:block_type) => 1..7,
           optional(:indent) => non_neg_integer(),
           optional(:lines) => [grid_table_line()],
           optional(:layout) => Layout.t() | nil,
           optional(:section) => Layout.section(),
           optional(:column) => non_neg_integer(),
           optional(:colspan) => pos_integer(),
           optional(:rowspan) => pos_integer(),
           optional(:header) => boolean(),
           optional(:alignments) => [Table.alignment()],
           optional(:num_columns) => pos_integer(),
           optional(:num_rows) => pos_integer(),
           optional(:num_nonempty_cells) => non_neg_integer(),
           optional(:label) => binary(),
           optional(:url) => binary()
         }

  @typep found_definition :: {start :: offset(), size :: pos_integer(), Inlines.definition()}
  @typep line_cursor :: {line :: non_neg_integer(), start :: offset()}

  @typep block_node ::
           MDExPure.Document.t()
           | MDExPure.FrontMatter.t()
           | MDExPure.BlockQuote.t()
           | MDExPure.MultilineBlockQuote.t()
           | MDExPure.BlockDirective.t()
           | MDExPure.Alert.t()
           | MDExPure.Callout.t()
           | MDExPure.CalloutTitle.t()
           | MDExPure.FootnoteDefinition.t()
           | MDExPure.DescriptionList.t()
           | MDExPure.DescriptionItem.t()
           | MDExPure.DescriptionTerm.t()
           | MDExPure.DescriptionDetails.t()
           | MDExPure.List.t()
           | MDExPure.ListItem.t()
           | MDExPure.TaskItem.t()
           | MDExPure.Paragraph.t()
           | MDExPure.Heading.t()
           | MDExPure.Subtext.t()
           | MDExPure.CodeBlock.t()
           | MDExPure.MathBlock.t()
           | MDExPure.HeexBlock.t()
           | MDExPure.HtmlBlock.t()
           | MDExPure.ThematicBreak.t()
           | MDExPure.Table.t()
           | MDExPure.TableRow.t()
           | MDExPure.TableCell.t()
           | MDExPure.GridTable.t()
           | MDExPure.GridTableRow.t()
           | MDExPure.GridTableCell.t()
           | MDExPure.LinkReferenceDefinition.t()

  @typep context :: %{
           inline_options: Inlines.options(),
           crlf_lines: crlf_lines(),
           item_task: :item | nil,
           footnotes_leave_items: boolean(),
           cell_task: :cell | nil
         }

  @doc """
  Parses Markdown into an `MDExPure.Document`.
  """
  @spec parse(MDExPure.markdown(), MDExPure.normalized_options()) :: MDExPure.Document.t()
  def parse(md, options) do
    {front_matter, start} = split_off_front_matter(md, options.extension[:front_matter_delimiter]) || {nil, 0}
    size = byte_size(md) - start

    refmap = Inlines.new_refmap(max(size, @max_ref_size_floor))
    parser = new_parser(options, block(:document, {1, 1}, {1, 1}), refmap, max(size, @max_autocompleted_cells_floor))

    parser = if front_matter, do: handle_front_matter(parser, front_matter), else: parser
    document = parser |> feed(md, start, byte_size(md)) |> finalize_document()
    if option(parser, :parse, :sourcepos_chars), do: convert_sourcepos_columns_to_chars(document, md), else: document
  end

  @spec new_parser(MDExPure.normalized_options(), root_block(), Inlines.refmap(), pos_integer()) :: parser()
  defp new_parser(options, root, refmap, max_autocompleted_cells) do
    %{
      stack: [root],
      unmatched: 0,
      line: "",
      # Whether the line has a tab. Without one, every byte is one column.
      line_has_tab: false,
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
      marker_run: nil,
      close_fence: nil,
      callout_titles: 0,
      # One key for every extension: with more than 32 keys this map is a hash
      # map, which made `parse_document` 15% slower on every document.
      enabled: %{
        phoenix_heex: Map.get(options.extension, :phoenix_heex, false),
        spoiler: Map.get(options.extension, :spoiler, false),
        greentext: Map.get(options.extension, :greentext, false),
        alerts: Map.get(options.extension, :alerts, false),
        multiline_block_quotes: Map.get(options.extension, :multiline_block_quotes, false),
        description_lists: Map.get(options.extension, :description_lists, false),
        math_dollars_block: Map.get(options.extension, :math_dollars, false) and Map.get(options.extension, :math_dollars_block, false),
        grid_table: Map.get(options.extension, :grid_table, false),
        ofm_callouts: Map.get(options.extension, :ofm_callouts, false),
        ofm_comments: Map.get(options.extension, :ofm_comments, false),
        block_directive: Map.get(options.extension, :block_directive, false)
      },
      grid_table_suppressed: false,
      grid_table_depth: 0,
      # `{line, start, eol}` for every content line of a grid table cell.
      cell_line_ends: [],
      heex_block_depth: 0,
      last_line_length: 0,
      last_content_line_end: {0, 0},
      refmap: refmap,
      # The cells added to rows that are shorter than their header row.
      autocompleted_cells: 0,
      max_autocompleted_cells: max_autocompleted_cells,
      # The cells of the line, when an open table was asked whether the line continues it.
      table_row: nil,
      # The lines that end in "\r\n", as keys.
      crlf_lines: %{},
      options: options
    }
  end

  @spec block(block_type(), position(), position(), block_data()) :: block()
  defp block(type, start, end_, data \\ %{}) do
    Map.merge(%{type: type, children: [], content: [], offsets: [], start: start, end: end_, last_line_blank: false}, data)
  end

  @spec split_off_front_matter(binary(), term()) :: {front_matter :: binary(), stop :: pos_integer()} | nil
  defp split_off_front_matter(md, delimiter) when is_binary(delimiter) and delimiter != "" do
    start = if match?(<<0xFEFF::utf8, _::binary>>, md), do: 3, else: 0

    with {first_end, newlines} when newlines > 0 <- line_end(md, start),
         true <- front_matter_delimiter_line?(binary_part(md, start, first_end - newlines - start), delimiter),
         closer_end when closer_end != nil <- front_matter_closer_end(md, first_end, delimiter) do
      case line_end(md, closer_end) do
        {blank_end, newlines} when blank_end - closer_end == newlines -> {binary_part(md, start, blank_end - start), blank_end}
        _ -> {binary_part(md, start, closer_end - start), closer_end}
      end
    else
      _ -> nil
    end
  end

  defp split_off_front_matter(_md, _delimiter), do: nil

  @spec front_matter_closer_end(binary(), offset(), binary()) :: pos_integer() | nil
  defp front_matter_closer_end(md, pos, delimiter) do
    case line_end(md, pos) do
      nil ->
        nil

      {stop, newlines} ->
        if front_matter_delimiter_line?(binary_part(md, pos, stop - newlines - pos), delimiter),
          do: stop,
          else: front_matter_closer_end(md, stop, delimiter)
    end
  end

  @spec front_matter_delimiter_line?(line(), binary()) :: boolean()
  defp front_matter_delimiter_line?(line, delimiter) do
    case line do
      <<^delimiter::binary-size(byte_size(^delimiter)), rest::binary>> -> blank_rest?(rest)
      _ -> false
    end
  end

  @spec blank_rest?(binary()) :: boolean()
  defp blank_rest?(<<byte, rest::binary>>) when byte == ?\s or byte == ?\t, do: blank_rest?(rest)
  defp blank_rest?(rest), do: rest == <<>>

  @spec line_end(binary(), offset()) :: {stop :: pos_integer(), newline_size :: 0..2} | nil
  defp line_end(md, pos) when pos >= byte_size(md), do: nil

  defp line_end(md, pos) do
    case :binary.match(md, ["\r\n", "\r", "\n"], scope: {pos, byte_size(md) - pos}) do
      {found, newlines} -> {found + newlines, newlines}
      :nomatch -> {byte_size(md), 0}
    end
  end

  @spec handle_front_matter(parser(), binary()) :: parser()
  defp handle_front_matter(%{stack: [document]} = p, front_matter) do
    lines = lines_with_endings(front_matter)
    lines = if newlines_of(List.last(lines)) == byte_size(List.last(lines)), do: Enum.drop(lines, -1), else: lines
    closer = List.last(lines)
    block = block(:front_matter, {1, 1}, {length(lines), byte_size(closer) - newlines_of(closer)}, %{literal: front_matter})

    counted = lines_with_endings(binary_part(front_matter, 0, byte_size(front_matter) - newlines_of(front_matter)))
    newlines = Enum.count(counted, &(newlines_of(&1) > 0))
    last_line_length = if counted != [] and newlines_of(List.last(counted)) == 0, do: byte_size(List.last(counted)), else: 0

    %{p | stack: [%{document | children: [block]}], line_number: p.line_number + newlines + 1, last_line_length: last_line_length}
  end

  @spec feed(parser(), binary(), offset(), non_neg_integer()) :: parser()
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

  # `column` is the column the line starts at, which is not 0 for a line of a
  # grid table cell.
  @spec process_line(parser(), line(), column()) :: parser()
  defp process_line(p, line, column \\ 0) do
    size = byte_size(line)
    end_col = if size > 0 and :binary.last(line) == ?\n, do: size - 1, else: size
    end_col = if end_col > 0 and :binary.at(line, end_col - 1) == ?\r, do: end_col - 1, else: end_col

    p = start_line(%{p | line: line, line_has_tab: :binary.match(line, "\t") != :nomatch, curline_len: size, curline_end_col: end_col}, column)
    p = if p.line_number == 0 and match?(<<0xEF, 0xBB, 0xBF, _::binary>>, line), do: %{p | offset: 3}, else: p
    p = %{p | line_number: p.line_number + 1}

    p =
      case check_open_blocks_resolving(p, column) do
        {:done, p} ->
          p

        {p, all_matched} ->
          lazy_callout = lazy_callout_candidate?(p)

          p
          |> open_new_blocks(all_matched, hd(p.stack).type == :paragraph or lazy_callout)
          |> add_text_to_container(lazy_callout)
          |> finish_callout_titles()
      end

    p = %{p | last_line_length: p.curline_end_col}
    p = if p.blank, do: p, else: %{p | last_content_line_end: {p.line_number, p.curline_end_col}}
    %{p | curline_len: 0, curline_end_col: 0}
  end

  @spec start_line(parser(), column()) :: parser()
  defp start_line(p, column) do
    %{
      p
      | marker_run: nil,
        close_fence: nil,
        offset: 0,
        column: column,
        first_nonspace: 0,
        first_nonspace_column: 0,
        indent: 0,
        thematic_break_kill_pos: 0,
        blank: false,
        partially_consumed_tab: false,
        table_row: nil,
        unmatched: 0
    }
  end

  ## Check open blocks

  # A grid table that the line does not continue has ended. When its lines draw
  # no grid, they are parsed again as other blocks, and the line is matched
  # against the blocks that leaves open.
  @spec check_open_blocks_resolving(parser(), column()) :: matched()
  defp check_open_blocks_resolving(p, column) do
    case check_open_blocks(p) do
      {%{unmatched: unmatched, stack: [%{type: :grid_table} = table | below]} = p, all_matched} when unmatched > 0 ->
        case grid_table_layout(table) do
          nil -> p |> reject_ended_grid_table() |> start_line(column) |> check_open_blocks()
          layout -> {%{p | stack: [%{table | layout: layout} | below]}, all_matched}
        end

      matched ->
        matched
    end
  end

  @spec check_open_blocks(parser()) :: matched()
  defp check_open_blocks(p) do
    [_document | blocks] = Enum.reverse(p.stack)
    check_open_blocks_inner(p, blocks, length(blocks))
  end

  @spec check_open_blocks_inner(parser(), [block()], non_neg_integer()) :: matched()
  defp check_open_blocks_inner(p, [], _unmatched), do: {%{p | unmatched: 0}, true}

  defp check_open_blocks_inner(p, [block | rest], unmatched) do
    p = find_first_nonspace(p)

    case continues(p, block, rest) do
      {true, p} -> check_open_blocks_inner(p, rest, unmatched - 1)
      {false, p} -> {%{p | unmatched: unmatched}, false}
      {:done, p} -> {:done, p}
    end
  end

  @spec continues(parser(), block(), [block()]) :: continuation()
  defp continues(p, %{type: :multiline_block_quote} = block, rest), do: parse_multiline_block_quote_prefix(p, block, rest)
  defp continues(p, %{type: :alert, multiline: true} = block, rest), do: parse_multiline_block_quote_prefix(p, block, rest)
  defp continues(p, %{type: :block_directive} = block, rest), do: parse_block_directive_prefix(p, block, rest)
  defp continues(p, %{type: type}, _rest) when type in [:block_quote, :alert, :callout], do: parse_block_quote_prefix(p)
  defp continues(%{indent: indent} = p, %{type: :footnote_definition}, _rest) when indent >= 4, do: {true, advance_offset(p, 4, true)}
  defp continues(p, %{type: :footnote_definition}, _rest), do: {p.blank, p}
  defp continues(p, %{type: :item} = item, rest), do: parse_node_item_prefix(p, item, rest)
  defp continues(p, %{type: :description_item} = item, rest), do: parse_description_item_prefix(p, item, rest)
  defp continues(p, %{type: :code_block} = code_block, _rest), do: parse_code_block_prefix(p, code_block)
  defp continues(p, %{type: :math_block} = math_block, _rest), do: parse_math_block_prefix(p, math_block)

  defp continues(p, %{type: :grid_table, indent: indent}, _rest) do
    {not p.blank and p.indent == indent and byte_at(p.line, p.first_nonspace) in [?+, ?|], p}
  end

  defp continues(p, %{type: :html_block, block_type: type}, _rest), do: {type <= 5 or not p.blank, p}
  defp continues(p, %{type: :paragraph}, _rest), do: {not p.blank, p}
  # comrak splits the line into cells here (`table::matches`) and again in
  # `try_opening_row`. Nothing moves the offset in between, so the cells are kept.
  defp continues(p, %{type: :table}, _rest) do
    row = Table.row(rest(p.line, p.first_nonspace), p.enabled.spoiler)
    {row != nil, %{p | table_row: row}}
  end

  defp continues(p, %{type: type}, _rest) when type in [:heading, :subtext, :table_row], do: {false, p}
  defp continues(p, _block, _rest), do: {true, p}

  @spec find_first_nonspace(parser()) :: parser()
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

  @spec skip_spaces(line(), offset(), column(), 1..4) :: {offset(), column()}
  defp skip_spaces(line, pos, column, chars_to_tab) do
    case byte_at(line, pos) do
      ?\s -> skip_spaces(line, pos + 1, column + 1, if(chars_to_tab == 1, do: @tab_stop, else: chars_to_tab - 1))
      ?\t -> skip_spaces(line, pos + 1, column + chars_to_tab, @tab_stop)
      _ -> {pos, column}
    end
  end

  @spec parse_block_quote_prefix(parser()) :: {boolean(), parser()}
  defp parse_block_quote_prefix(p) do
    if p.indent <= 3 and byte_at(p.line, p.first_nonspace) == ?> do
      p = advance_offset(p, p.indent + 1, true)
      {true, if(space_or_tab?(byte_at(p.line, p.offset)), do: advance_offset(p, 1, true), else: p)}
    else
      {false, p}
    end
  end

  @spec parse_multiline_block_quote_prefix(parser(), multiline_block_quote_block() | alert_block(), [block()]) :: {true, parser()} | {:done, parser()}
  defp parse_multiline_block_quote_prefix(p, %{fence_length: fence_length, fence_offset: fence_offset}, deeper) do
    p = marker_run(p)

    matched =
      case p.marker_run do
        {start, stop, true, _alert} when p.indent <= 3 and p.first_nonspace >= start and p.first_nonspace < stop -> stop - p.first_nonspace
        _ -> 0
      end

    if matched >= fence_length do
      {:done, close_fenced_container(p, matched, deeper)}
    else
      {true, skip_fence_offset(p, fence_offset)}
    end
  end

  @spec parse_block_directive_prefix(parser(), block_directive_block(), [block()]) :: {true, parser()} | {:done, parser()}
  defp parse_block_directive_prefix(p, %{fence_length: fence_length, fence_offset: fence_offset}, deeper) do
    {p, matched} = if p.indent <= 3 and byte_at(p.line, p.first_nonspace) == ?:, do: close_fence(p), else: {p, 0}

    if matched >= fence_length do
      {:done, close_fenced_container(p, matched, deeper)}
    else
      {true, skip_fence_offset(p, fence_offset)}
    end
  end

  @spec close_fence(parser()) :: {parser(), non_neg_integer()}
  defp close_fence(%{close_fence: {first_nonspace, matched}, first_nonspace: first_nonspace} = p), do: {p, matched}

  defp close_fence(p) do
    matched = Scanners.close_block_directive_fence(rest(p.line, p.first_nonspace)) || 0
    {%{p | close_fence: {p.first_nonspace, matched}}, matched}
  end

  @spec close_fenced_container(parser(), pos_integer(), [block()]) :: parser()
  defp close_fenced_container(p, matched, deeper) do
    p = advance_offset(p, matched, false)
    p = Enum.reduce(deeper, p, fn _block, p -> close_top(p) end)
    %{stack: [parent | below]} = p = close_top(p)
    parent = update_in(parent.children, fn [block | children] -> [%{block | end: {p.line_number, p.curline_end_col}} | children] end)
    %{p | stack: [parent | below]}
  end

  @spec parse_node_item_prefix(parser(), item_block(), [block()]) :: {boolean(), parser()}
  defp parse_node_item_prefix(p, %{list: list} = item, rest) do
    cond do
      p.indent >= list.marker_offset + list.padding -> {true, advance_offset(p, list.marker_offset + list.padding, true)}
      p.blank and (item.children != [] or rest != []) -> {true, advance_offset(p, p.first_nonspace - p.offset, false)}
      true -> {false, p}
    end
  end

  @spec parse_description_item_prefix(parser(), description_item_block(), [block()]) :: {boolean(), parser()}
  defp parse_description_item_prefix(p, %{marker_offset: marker_offset, padding: padding}, deeper) do
    cond do
      p.indent >= marker_offset + padding -> {true, advance_offset(p, marker_offset + padding, true)}
      p.blank and description_details_has_child?(deeper) -> {true, advance_offset(p, p.first_nonspace - p.offset, false)}
      true -> {false, p}
    end
  end

  @spec description_details_has_child?([block()]) :: boolean()
  defp description_details_has_child?([%{children: [_ | _]} | _]), do: true
  defp description_details_has_child?([_details, _child | _]), do: true
  defp description_details_has_child?(_deeper), do: false

  @spec parse_code_block_prefix(parser(), code_block()) :: continuation()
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

  @spec parse_math_block_prefix(parser(), math_block()) :: {true, parser()} | {:done, parser()}
  defp parse_math_block_prefix(%{stack: [top | below]} = p, %{fence_offset: fence_offset}) do
    if p.indent <= 3 and Math.block_fence?(rest(p.line, p.first_nonspace)) do
      {:done, close_top(%{p | stack: [%{top | closed: true, end: {p.line_number, p.curline_end_col}} | below]})}
    else
      {true, skip_fence_offset(p, fence_offset)}
    end
  end

  @spec skip_fence_offset(parser(), non_neg_integer()) :: parser()
  defp skip_fence_offset(p, 0), do: p

  defp skip_fence_offset(p, i) do
    if space_or_tab?(byte_at(p.line, p.offset)), do: p |> advance_offset(1, true) |> skip_fence_offset(i - 1), else: p
  end

  ## Open new blocks

  @spec lazy_callout_candidate?(parser()) :: boolean()
  defp lazy_callout_candidate?(%{unmatched: unmatched, blank: false, stack: [%{type: :callout, start: {line, _column}} = callout | _]} = p)
       when unmatched > 0 and line == p.line_number - 1,
       do: Enum.all?(callout.children, &(&1.type == :callout_title))

  defp lazy_callout_candidate?(_p), do: false

  @spec open_new_blocks(parser(), boolean(), boolean()) :: parser()
  defp open_new_blocks(p, all_matched, maybe_lazy) do
    container = container(p)

    if container.type in [:code_block, :html_block, :heex_block, :math_block, :multiline_comment, :grid_table] do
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
  @spec open_new_block(parser(), block(), boolean(), boolean(), boolean()) :: {boolean(), parser()}
  defp open_new_block(p, container, indented, all_matched, maybe_lazy) do
    opened =
      if indented do
        nil
      else
        p = marker_run(p)

        handle_block_directive(p) || handle_callout(p) || handle_alert(p) || handle_multiline_blockquote(p) || handle_blockquote(p) ||
          handle_atx_heading(p) ||
          handle_atx_subtext(p) ||
          handle_ofm_comment(p) ||
          handle_code_fence(p) || handle_math_block(p) || handle_heex(p, container) ||
          handle_html_block(p, container) ||
          handle_setext_heading(p, container)
      end

    if opened do
      {true, opened}
    else
      # A failed thematic break scan still records where it stopped.
      {found, p} = if indented, do: {false, p}, else: handle_thematic_break(p, container, all_matched)

      cond do
        found ->
          {true, p}

        opened =
            (not indented && (handle_footnote(p) || handle_description_list(p))) || handle_list(p, container, indented) ||
              handle_code_block(p, indented, maybe_lazy) ||
              handle_grid_table(p, container, indented, maybe_lazy) ||
              handle_table(p, container, indented) ->
          {true, opened}

        true ->
          {false, p}
      end
    end
  end

  @spec marker_run(parser()) :: parser()
  defp marker_run(%{marker_run: {start, stop, _blank_after, _alert}, first_nonspace: pos} = p) when pos >= start and pos < stop, do: p

  defp marker_run(%{line: line, first_nonspace: start} = p) do
    if (p.enabled.alerts or p.enabled.multiline_block_quotes) and byte_at(line, start) == ?> do
      stop = start + count_byte(line, start, ?>, 0)
      content_column = p.first_nonspace_column + stop - start
      {pos, column} = skip_spaces(line, stop, content_column, @tab_stop - rem(content_column, @tab_stop))

      alert =
        with true <- p.enabled.alerts and column - content_column <= @code_indent,
             {alert_type, matched} <- Scanners.alert_type(rest(line, pos)) do
          {alert_type, pos + matched}
        else
          _ -> nil
        end

      %{p | marker_run: {start, stop, line_end?(byte_at(line, pos)), alert}}
    else
      p
    end
  end

  @spec handle_block_directive(parser()) :: parser() | nil
  defp handle_block_directive(%{enabled: %{block_directive: true}, line: line, first_nonspace: first_nonspace, offset: offset} = p) do
    with matched when matched != nil <- Scanners.open_block_directive_fence(rest(line, first_nonspace)),
         true <- nesting_fits?(p) do
      info_start = first_nonspace + matched

      info =
        line
        |> binary_part(info_start, p.curline_end_col - info_start)
        |> Entity.unescape_html()
        |> Strings.trim_slice()
        |> Strings.unescape()

      p
      |> add_child(:block_directive, first_nonspace + 1, %{fence_length: matched, fence_offset: p.indent, info: info})
      |> advance_offset(p.curline_len - offset, false)
    else
      _ -> nil
    end
  end

  defp handle_block_directive(_p), do: nil

  @spec handle_callout(parser()) :: parser() | nil
  defp handle_callout(%{enabled: %{ofm_callouts: true}, line: line, first_nonspace: quote_start, curline_end_col: line_end} = p) do
    content_start = if byte_at(line, quote_start + 1) == ?\s, do: quote_start + 2, else: quote_start + 1

    with ?> <- byte_at(line, quote_start),
         %{} = header <- Callouts.header(binary_part(line, content_start, line_end - content_start)) do
      title_start = content_start + header.title_start
      data = %{callout_type: Callouts.normalize_type(header.raw_type), metadata: header.metadata, fold: header.fold}
      p = p |> advance_offset(title_start - p.offset, false) |> add_child(:callout, quote_start + 1, data)

      if title_start < line_end do
        p = add_child(p, :callout_title, title_start + 1)
        %{p | callout_titles: p.callout_titles + 1}
      else
        p
      end
    else
      _ -> nil
    end
  end

  defp handle_callout(_p), do: nil

  @spec finish_callout_titles(parser()) :: parser()
  defp finish_callout_titles(%{callout_titles: 0} = p), do: p
  defp finish_callout_titles(p), do: p |> close_top() |> finish_callout_titles()

  @spec handle_alert(parser()) :: parser() | nil
  defp handle_alert(%{marker_run: {start, stop, _blank_after, {alert_type, title_start}}, first_nonspace: first_nonspace} = p)
       when first_nonspace >= start and first_nonspace < stop do
    fence_length = stop - first_nonspace

    if fence_length == 1 or (fence_length >= 3 and p.enabled.multiline_block_quotes and nesting_fits?(p)) do
      title = p.line |> rest(title_start) |> Entity.unescape_html() |> Strings.trim_slice() |> Strings.unescape()

      data = %{
        alert_type: alert_type,
        title: if(title != "", do: title),
        multiline: fence_length >= 3,
        fence_length: fence_length,
        fence_offset: p.indent
      }

      p
      |> advance_offset(p.curline_end_col - p.offset, false)
      |> add_child(:alert, first_nonspace + 1, data)
    end
  end

  defp handle_alert(_p), do: nil

  @spec handle_multiline_blockquote(parser()) :: parser() | nil
  defp handle_multiline_blockquote(
         %{marker_run: {start, stop, true, _alert}, first_nonspace: first_nonspace, enabled: %{multiline_block_quotes: true}} = p
       )
       when first_nonspace >= start and stop - first_nonspace >= 3 do
    if nesting_fits?(p) do
      offset = p.offset

      p
      |> add_child(:multiline_block_quote, first_nonspace + 1, %{fence_length: stop - first_nonspace, fence_offset: p.indent})
      |> advance_offset(stop - offset, false)
    end
  end

  defp handle_multiline_blockquote(_p), do: nil

  @spec nesting_fits?(parser()) :: boolean()
  defp nesting_fits?(p), do: length(p.stack) - p.unmatched <= @max_nesting_depth

  @spec handle_blockquote(parser()) :: parser() | nil
  defp handle_blockquote(p) do
    if byte_at(p.line, p.first_nonspace) == ?> and not (p.enabled.greentext and not space_or_tab?(byte_at(p.line, p.first_nonspace + 1))) do
      startpos = p.first_nonspace
      p = advance_offset(p, p.first_nonspace + 1 - p.offset, false)
      p = if space_or_tab?(byte_at(p.line, p.offset)), do: advance_offset(p, 1, true), else: p
      add_child(p, :block_quote, startpos + 1)
    end
  end

  @spec handle_footnote(parser()) :: parser() | nil
  defp handle_footnote(%{line: line, first_nonspace: first_nonspace} = p) do
    with ?[ <- byte_at(line, first_nonspace),
         true <- option(p, :extension, :footnotes),
         matched when matched != nil <- Scanners.footnote_definition(rest(line, first_nonspace)),
         true <- nesting_fits?(p) do
      [name | _] = :binary.split(binary_part(line, first_nonspace + 2, matched - 2), "]")

      p
      |> advance_offset(first_nonspace + matched - p.offset, false)
      |> add_child(:footnote_definition, first_nonspace + 1, %{name: name})
    else
      _ -> nil
    end
  end

  @spec handle_description_list(parser()) :: parser() | nil
  defp handle_description_list(%{enabled: %{description_lists: true}, line: line, first_nonspace: first_nonspace} = p) do
    next = byte_at(line, first_nonspace + 1)

    if byte_at(line, first_nonspace) in [?:, ?~] and (space_or_tab?(next) or line_end?(next)) and nesting_fits?(p) do
      {padding, advanced} = p |> advance_offset(first_nonspace + 1 - p.offset, false) |> marker_padding(1)
      parse_desc_list_details(advanced, padding)
    end
  end

  defp handle_description_list(_p), do: nil

  # comrak never finalizes a paragraph that the next line turns into a term, so
  # the link reference definitions it starts with stay in it.
  @spec parse_desc_list_details(parser(), pos_integer()) :: parser() | nil
  defp parse_desc_list_details(%{unmatched: 0, stack: [%{type: :paragraph} = paragraph | below]} = p, padding) do
    open_description_term(%{p | stack: below}, %{paragraph | end: {p.line_number - 1, p.last_line_length}}, padding, true)
  end

  defp parse_desc_list_details(%{unmatched: 0, stack: [%{children: [%{type: :paragraph} = paragraph | children]} = container | below]} = p, padding) do
    open_description_term(%{p | stack: [%{container | children: children} | below]}, paragraph, padding, false)
  end

  defp parse_desc_list_details(p, padding) do
    case last_child(p) do
      %{type: :description_item, tight: tight} ->
        column = p.first_nonspace + 1

        p
        |> add_child(:description_item, column, %{marker_offset: p.indent, padding: padding, tight: tight})
        |> add_child(:description_details, column)

      _ ->
        nil
    end
  end

  @spec last_child(parser()) :: block() | nil
  defp last_child(%{unmatched: 0, stack: [%{children: children} | _]}), do: List.first(children)
  defp last_child(p), do: Enum.at(p.stack, p.unmatched - 1)

  @spec open_description_term(parser(), paragraph_block(), pos_integer(), boolean()) :: parser()
  defp open_description_term(p, paragraph, padding, tight) do
    column = p.first_nonspace + 1
    {paragraph, p} = open_description_list(p, paragraph, column)
    %{stack: [item | below]} = p = add_child(p, :description_item, column, %{marker_offset: p.indent, padding: padding, tight: tight})
    term = block(:description_term, paragraph.start, paragraph.end, %{children: [paragraph]})
    add_child(%{p | stack: [%{item | start: paragraph.start, children: [term]} | below]}, :description_details, column)
  end

  # comrak's `reanchor_link_ref_defs` stops at the newest group of definitions
  # that does not move, and the group after the paragraph is newer than every
  # group that would.
  @spec open_description_list(parser(), paragraph_block(), pos_integer()) :: {paragraph_block(), parser()}
  defp open_description_list(p, %{link_ref_defs_after: _} = paragraph, column) do
    case p.stack do
      [%{children: [%{type: :description_list} = list | children]} = container | below] ->
        {paragraph, %{p | stack: [list, %{container | children: children} | below]}}

      _ ->
        %{stack: [list | below]} = p = add_child(p, :description_list, column)
        {paragraph, %{p | stack: [%{list | start: paragraph.start} | below]}}
    end
  end

  defp open_description_list(p, paragraph, column) do
    {defs, paragraph} = Map.pop(paragraph, :link_ref_defs, [])

    case p.stack do
      [%{children: [%{type: :description_list} = list | children]} = container | below] ->
        {following, %{children: [last_item | items]} = list} = Map.pop(list, :link_ref_defs_after, [])
        list = %{list | children: [put_link_ref_defs(last_item, :link_ref_defs_after, defs ++ following) | items]}
        {paragraph, %{p | stack: [list, %{container | children: children} | below]}}

      _ ->
        %{stack: [list | below]} = p = add_child(p, :description_list, column)
        {paragraph, %{p | stack: [put_link_ref_defs(%{list | start: paragraph.start}, :link_ref_defs, defs) | below]}}
    end
  end

  @spec put_link_ref_defs(block, :link_ref_defs | :link_ref_defs_after, link_ref_defs()) :: block
        when block: description_list_block() | description_item_block()
  defp put_link_ref_defs(block, _key, []), do: block
  defp put_link_ref_defs(block, key, defs), do: Map.update(block, key, defs, &(defs ++ &1))

  @spec handle_atx_heading(parser()) :: parser() | nil
  defp handle_atx_heading(p) do
    if matched = Scanners.atx_heading_start(rest(p.line, p.first_nonspace)) do
      startpos = p.first_nonspace
      level = count_byte(p.line, startpos, ?#, 0)

      p
      |> advance_offset(startpos + matched - p.offset, false)
      |> add_child(:heading, startpos + 1, %{level: level, setext: false, closed: false})
    end
  end

  @spec handle_atx_subtext(parser()) :: parser() | nil
  defp handle_atx_subtext(p) do
    if matched = option(p, :extension, :subtext) && Scanners.atx_subtext_start(rest(p.line, p.first_nonspace)) do
      startpos = p.first_nonspace
      p |> advance_offset(startpos + matched - p.offset, false) |> add_child(:subtext, startpos + 1)
    end
  end

  @spec handle_ofm_comment(parser()) :: parser() | nil
  defp handle_ofm_comment(%{enabled: %{ofm_comments: true}, first_nonspace: first_nonspace, offset: offset} = p) do
    if Comments.block_start?(rest(p.line, first_nonspace)) do
      p
      |> add_child(:multiline_comment, first_nonspace + 1, %{literal: "", closed: false})
      |> advance_offset(first_nonspace + 2 - offset, false)
    end
  end

  defp handle_ofm_comment(_p), do: nil

  @spec handle_code_fence(parser()) :: parser() | nil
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

  @spec handle_math_block(parser()) :: parser() | nil
  defp handle_math_block(%{enabled: %{math_dollars_block: true}, first_nonspace: first_nonspace, offset: offset} = p) do
    if Math.block_fence?(rest(p.line, first_nonspace)) do
      p
      |> add_child(:math_block, first_nonspace + 1, %{fence_offset: p.indent, literal: "", closed: false})
      |> advance_offset(first_nonspace + 2 - offset, false)
    end
  end

  defp handle_math_block(_p), do: nil

  @spec handle_heex(parser(), block()) :: parser() | nil
  defp handle_heex(%{enabled: %{phoenix_heex: false}}, _container), do: nil

  defp handle_heex(%{line: line, first_nonspace: first_nonspace} = p, container) do
    rest = rest(line, first_nonspace)
    after_blank = blank_until?(line, 0, first_nonspace)

    in_paragraph = container.type == :paragraph

    node =
      cond do
        after_blank and match?("<%" <> _, rest) and not (in_paragraph and PhoenixHeex.directive_end?(rest)) ->
          case rest do
            "<%!-" <> _ -> "multiline_comment"
            "<%#" <> _ -> "comment"
            _ -> "directive"
          end

        after_blank and match?("{" <> _, rest) and not (in_paragraph and PhoenixHeex.expression_end?(rest)) ->
          "expression"

        name_len = PhoenixHeex.opens_tag_block(rest) ->
          binary_part(rest, 1, name_len)

        true ->
          nil
      end

    if node, do: add_child(%{p | heex_block_depth: 0}, :heex_block, first_nonspace + 1, %{node: node, literal: ""})
  end

  @spec blank_until?(line(), offset(), offset()) :: boolean()
  defp blank_until?(_line, pos, stop) when pos >= stop, do: true
  defp blank_until?(line, pos, stop), do: :binary.at(line, pos) in [?\s, ?\t, ?\r, ?\n] and blank_until?(line, pos + 1, stop)

  @spec handle_html_block(parser(), block()) :: parser() | nil
  defp handle_html_block(p, container) do
    line = rest(p.line, p.first_nonspace)

    if matched = Scanners.html_block_start(line) || (container.type != :paragraph && Scanners.html_block_start_7(line)) do
      add_child(p, :html_block, p.first_nonspace + 1, %{block_type: matched, literal: ""})
    end
  end

  @spec handle_setext_heading(parser(), block()) :: parser() | nil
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
        {defs, paragraph} = Map.pop(paragraph, :link_ref_defs, [])
        [parent | ancestors] = below
        parent = if defs == [], do: parent, else: anchor_link_ref_defs(parent, defs)
        %{p | stack: [paragraph, parent | ancestors]}
      end
    end
  end

  defp handle_setext_heading(_p, _container), do: nil

  @spec setext_level(:equals | :hyphen) :: 1 | 2
  defp setext_level(:equals), do: 1
  defp setext_level(:hyphen), do: 2

  @spec handle_thematic_break(parser(), block(), boolean()) :: {boolean(), parser()}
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

  @spec scan_thematic_break_inner(parser()) :: {matched :: pos_integer(), true} | {kill_pos :: offset(), false}
  defp scan_thematic_break_inner(%{line: line, first_nonspace: first_nonspace}) do
    case byte_at(line, first_nonspace) do
      byte when byte in [?*, ?_, ?-] -> scan_thematic_break_inner(line, first_nonspace, first_nonspace + 1, byte, 1)
      _ -> {first_nonspace, false}
    end
  end

  @spec scan_thematic_break_inner(line(), offset(), offset(), ?* | ?_ | ?-, pos_integer()) ::
          {matched :: pos_integer(), true} | {kill_pos :: pos_integer(), false}
  defp scan_thematic_break_inner(line, first_nonspace, i, byte, count) do
    case byte_at(line, i) do
      ^byte -> scan_thematic_break_inner(line, first_nonspace, i + 1, byte, count + 1)
      next when next in [?\s, ?\t] -> scan_thematic_break_inner(line, first_nonspace, i + 1, byte, count)
      next when count >= 3 and next in [nil, ?\r, ?\n] -> {i - first_nonspace + 1, true}
      _ -> {i, false}
    end
  end

  @spec handle_list(parser(), block(), boolean()) :: parser() | nil
  defp handle_list(p, container, indented) do
    with true <- (not indented or container.type == :list) and p.indent < 4,
         {matched, list} <- parse_list_marker(p.line, p.first_nonspace, container.type == :paragraph),
         true <- nesting_fits?(p) do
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

  @spec marker_padding(parser(), pos_integer()) :: {padding :: pos_integer(), parser()}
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

  @spec skip_marker_spaces(parser(), column()) :: parser()
  defp skip_marker_spaces(p, start_column) do
    if p.column - start_column <= 5 and space_or_tab?(byte_at(p.line, p.offset)),
      do: p |> advance_offset(1, true) |> skip_marker_spaces(start_column),
      else: p
  end

  @spec parse_list_marker(line(), offset(), boolean()) :: {matched :: pos_integer(), list_data()} | nil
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

  @spec list(:bullet | :ordered, non_neg_integer(), :period | :paren, bullet_char()) :: list_data()
  defp list(type, start, delimiter, bullet_char) do
    %{list_type: type, marker_offset: 0, padding: 0, start: start, delimiter: delimiter, bullet_char: bullet_char, tight: false, is_task_list: false}
  end

  # At most nine digits, as in comrak.
  @spec list_start(line(), offset(), non_neg_integer(), 0..9) :: {start :: non_neg_integer(), after_digits :: offset()}
  defp list_start(line, pos, start, digits) do
    case byte_at(line, pos) do
      byte when byte in ?0..?9 and digits < 9 -> list_start(line, pos + 1, 10 * start + byte - ?0, digits + 1)
      _ -> {start, pos}
    end
  end

  # A marker ends at a space, a tab or the end of the line (comrak's `isspace`,
  # which has no vertical tab and no form feed). An empty item cannot interrupt
  # a paragraph.
  @spec marker_end?(line(), offset(), boolean()) :: boolean()
  defp marker_end?(line, pos, interrupts_paragraph) do
    case byte_at(line, pos) do
      nil -> not interrupts_paragraph
      byte when isspace(byte) -> not interrupts_paragraph or not blank_from?(line, pos)
      _ -> false
    end
  end

  @spec blank_from?(binary(), offset()) :: boolean()
  defp blank_from?(line, pos) do
    case byte_at(line, pos) do
      byte when byte in [?\s, ?\t] -> blank_from?(line, pos + 1)
      byte -> line_end?(byte)
    end
  end

  @spec lists_match?(list_data(), list_data()) :: boolean()
  defp lists_match?(list, item), do: list.list_type == item.list_type and list.delimiter == item.delimiter and list.bullet_char == item.bullet_char

  @spec handle_code_block(parser(), boolean(), boolean()) :: parser() | nil
  defp handle_code_block(p, indented, maybe_lazy) do
    if indented and not maybe_lazy and not p.blank do
      p = advance_offset(p, @code_indent, true)
      data = %{fenced: false, fence_char: 0, fence_length: 0, fence_offset: 0, info: "", literal: "", closed: true}
      add_child(p, :code_block, p.offset + 1, data)
    end
  end

  ## Grid tables (comrak's src/parser/grid_table/mod.rs and src/parser/fragments.rs)

  # A `+---+` line opens a grid table, which keeps every line it is given until
  # it ends. Only then is it known whether the lines draw a grid: when they do,
  # the lines of each cell are parsed as a document of their own, and when they
  # do not, the lines are parsed again as if grid tables were off.
  @spec handle_grid_table(parser(), block(), boolean(), boolean()) :: parser() | nil
  defp handle_grid_table(%{enabled: %{grid_table: true}, grid_table_suppressed: false} = p, container, false, false) do
    if p.grid_table_depth < @max_grid_table_depth and not p.blank and container.type != :table and
         Layout.rule?(Layout.trim_end(binary_part(p.line, p.first_nonspace, p.curline_end_col - p.first_nonspace)), ?-) do
      add_child(p, :grid_table, p.first_nonspace + 1, %{indent: p.indent, lines: [], layout: nil})
    end
  end

  defp handle_grid_table(_p, _container, _indented, _maybe_lazy), do: nil

  # `text` is the line after the markers of the containers, which starts at
  # byte `byte` and column `column`. The table starts at `table_byte`.
  @spec add_grid_table_line(parser()) :: parser()
  defp add_grid_table_line(%{stack: [table | below]} = p) do
    line = %{
      text: binary_part(p.line, p.offset, p.curline_end_col - p.offset),
      eol: rest(p.line, p.curline_end_col),
      line: p.line_number,
      byte: p.offset,
      column: p.column,
      table_byte: p.first_nonspace,
      table_column: p.first_nonspace_column
    }

    %{p | stack: [%{table | lines: [line | table.lines]} | below]}
  end

  @spec grid_table_layout(open_grid_table_block()) :: Layout.t() | nil
  defp grid_table_layout(%{layout: nil, lines: lines}) do
    Layout.layout(for line <- Enum.reverse(lines), do: {table_text(line), line.table_column})
  end

  defp grid_table_layout(%{layout: layout}), do: layout

  @spec table_text(grid_table_line()) :: binary()
  defp table_text(line), do: rest(line.text, line.table_byte - line.byte)

  @spec table_end(grid_table_line()) :: offset()
  defp table_end(line), do: line.table_byte + byte_size(Layout.trim_end(table_text(line)))

  @spec replay_fragments(open_grid_table_block()) :: [fragment()]
  defp replay_fragments(table), do: for(line <- Enum.reverse(table.lines), do: Map.take(line, [:text, :eol, :line, :byte, :column]))

  @spec replay_holder() :: document_block()
  defp replay_holder, do: block(:document, {1, 1}, {1, 1})

  # The blocks the lines open stay open, as the blocks the next line is matched against.
  @spec reject_ended_grid_table(parser()) :: parser()
  defp reject_ended_grid_table(%{stack: [table, parent | below]} = p) do
    fragments = replay_fragments(table)
    child = fragment_parser(%{p | stack: [parent | below]}, replay_holder(), fragments, true)
    p = reclaim(%{p | heex_block_depth: child.heex_block_depth}, child, fragments)
    {open, [holder]} = Enum.split(child.stack, -1)
    fragments = List.to_tuple(fragments)
    children = Enum.map(holder.children, &remap(&1, fragments))
    %{p | stack: Enum.map(open, &remap(&1, fragments)) ++ [%{parent | children: children ++ parent.children} | below]}
  end

  @spec finalize_grid_table(parser(), open_grid_table_block()) :: {grid_table_block() | {:blocks, [block()]}, parser()}
  defp finalize_grid_table(p, table) do
    case grid_table_layout(table) do
      nil ->
        {holder, p} = parse_fragments(p, replay_holder(), replay_fragments(table), true)
        {{:blocks, holder.children}, p}

      layout ->
        lines = table.lines |> Enum.reverse() |> List.to_tuple()
        last = elem(lines, tuple_size(lines) - 1)
        {rows, p} = Enum.map_reduce(layout.rows, p, &grid_table_row(&2, &1, lines))

        table = Map.drop(table, [:lines, :layout])
        {Map.merge(table, %{end: {last.line, table_end(last)}, columns: layout.columns, children: Enum.reverse(rows)}), p}
    end
  end

  @spec grid_table_row(parser(), Layout.row(), tuple_of(grid_table_line())) :: {grid_table_row_block(), parser()}
  defp grid_table_row(p, %{top: top, bottom: bottom} = row, lines) do
    {start, stop} = if bottom > top + 1, do: {elem(lines, top + 1), elem(lines, bottom - 1)}, else: {nil, nil}
    {cells, p} = Enum.map_reduce(row.cells, p, &grid_table_cell(&2, &1, top, lines))
    data = %{section: row.section, children: Enum.reverse(cells)}

    if start do
      {block(:grid_table_row, {start.line, start.table_byte + 1}, {stop.line, table_end(stop)}, data), p}
    else
      {block(:grid_table_row, empty_start(elem(lines, top)), empty_end(elem(lines, top)), data), p}
    end
  end

  @spec grid_table_cell(parser(), Layout.cell(), non_neg_integer(), tuple_of(grid_table_line())) :: {grid_table_cell_block(), parser()}
  defp grid_table_cell(p, cell, top, lines) do
    content = for {range, i} <- Enum.with_index(cell.content, top + 1), do: {range, elem(lines, i)}
    fragments = for {range, line} <- content, do: cell_fragment(line, range, cell.left)
    data = Map.take(cell, [:column, :colspan, :rowspan])

    container =
      case content do
        [] ->
          block(:grid_table_cell, empty_start(elem(lines, top)), empty_end(elem(lines, top)), data)

        [{{first_start, _stop}, first} | _] ->
          {{_start, last_stop}, last} = List.last(content)
          block(:grid_table_cell, {first.line, first.table_byte + first_start + 1}, {last.line, last.table_byte + last_stop}, data)
      end

    {cell, p} = parse_fragments(p, container, fragments, false)
    ends = for {{start, stop}, line} <- content, do: {line.line, line.table_byte + start + 1, line.table_byte + stop + 1}
    {cell, %{p | cell_line_ends: ends ++ p.cell_line_ends}}
  end

  # A row or a cell without a content line is at the border above it, with an end before its start.
  @spec empty_start(grid_table_line()) :: position()
  defp empty_start(line), do: {line.line, line.table_byte + 1}
  @spec empty_end(grid_table_line()) :: position()
  defp empty_end(line), do: {line.line, line.table_byte}

  # The text of a cell on one line, without the space or the last column of a
  # tab after the border.
  @spec cell_fragment(grid_table_line(), byte_range(), non_neg_integer()) :: fragment()
  defp cell_fragment(line, {start, stop}, left) do
    text = Layout.trim_end(binary_part(table_text(line), start, stop - start))
    byte = line.table_byte + start
    column = line.table_column + left + 1

    {text, byte, column} =
      case text do
        <<?\s, text::binary>> -> {text, byte + 1, column + 1}
        <<?\t, text::binary>> when @tab_stop - rem(column, @tab_stop) == 1 -> {text, byte + 1, column + 1}
        <<?\t, _::binary>> -> {text, byte, column + 1}
        _ -> {text, byte, column}
      end

    %{text: text, eol: "\n", line: line.line, byte: byte, column: column}
  end

  # comrak's `parse_fragments`: the blocks of `fragments`, each `text`, `eol`
  # and where the text starts in the document (`line`, `byte`, `column`), as
  # the children of `container`.
  @spec parse_fragments(parser(), root_block(), [fragment()], boolean()) :: {root_block(), parser()}
  defp parse_fragments(p, container, fragments, suppress_grid_tables) do
    child = p |> fragment_parser(container, fragments, suppress_grid_tables) |> finalize_blocks()
    [root] = child.stack
    {root, child} = finalize(child, root)
    fragments_by_line = List.to_tuple(fragments)
    root = %{remap_link_ref_defs(root, fragments_by_line) | children: Enum.map(root.children, &remap(&1, fragments_by_line))}
    {%{root | start: container.start, end: container.end}, reclaim(p, child, fragments)}
  end

  @spec fragment_parser(parser(), root_block(), [fragment()], boolean()) :: parser()
  defp fragment_parser(p, container, fragments, suppress_grid_tables) do
    child = %{
      new_parser(p.options, container, p.refmap, p.max_autocompleted_cells)
      | autocompleted_cells: p.autocompleted_cells,
        grid_table_suppressed: suppress_grid_tables,
        grid_table_depth: p.grid_table_depth + 1
    }

    Enum.reduce(fragments, child, &process_line(&2, &1.text <> &1.eol, &1.column))
  end

  @spec reclaim(parser(), parser(), [fragment()]) :: parser()
  defp reclaim(p, child, fragments) do
    fragments = List.to_tuple(fragments)

    ends =
      for {line, start, eol} <- child.cell_line_ends do
        fragment = elem(fragments, line - 1)
        {fragment.line, fragment.byte + start, fragment.byte + eol}
      end

    %{p | refmap: child.refmap, autocompleted_cells: child.autocompleted_cells, cell_line_ends: ends ++ p.cell_line_ends}
  end

  # The child parser counts lines from 1 and columns from the start of each
  # fragment. This moves a block and what it holds to the lines and bytes of
  # the document.
  @spec remap(block, tuple_of(fragment())) :: block when block: block()
  defp remap(%{start: {line, _column} = start, end: stop} = block, fragments) do
    {offsets, _line} =
      block.offsets
      |> Enum.reverse()
      |> Enum.map_reduce(line - 1, fn offset, index ->
        {if(index < tuple_size(fragments), do: offset + elem(fragments, index).byte, else: offset), index + 1}
      end)

    block = %{
      block
      | start: remap_position(start, fragments),
        end: remap_position(stop, fragments),
        offsets: Enum.reverse(offsets),
        children: Enum.map(block.children, &remap(&1, fragments))
    }

    block =
      case block do
        %{escaped_pipes: escaped_pipes} -> %{block | escaped_pipes: Enum.map(escaped_pipes, &remap_position(&1, fragments))}
        _ -> block
      end

    remap_link_ref_defs(block, fragments)
  end

  @spec remap_link_ref_defs(block, tuple_of(fragment())) :: block when block: block()
  defp remap_link_ref_defs(block, fragments) do
    Enum.reduce([:link_ref_defs, :link_ref_defs_after, :link_ref_defs_first], block, fn key, block ->
      case block do
        %{^key => defs} -> Map.put(block, key, Enum.map(defs, &remap(&1, fragments)))
        _ -> block
      end
    end)
  end

  @spec remap_position(position(), tuple_of(fragment())) :: position()
  defp remap_position({line, column}, fragments) when line >= 1 and line <= tuple_size(fragments) do
    fragment = elem(fragments, line - 1)
    {fragment.line, fragment.byte + column}
  end

  # comrak's `place_cell_line_ends`: a line break at the end of a line of a
  # grid table cell is at the border that ends the cell on that line, where
  # the line of the cell ends, and not at the line ending of the document.
  @spec place_cell_line_ends(MDExPure.Document.t(), [cell_line_end()]) :: MDExPure.Document.t()
  defp place_cell_line_ends(document, []), do: document

  defp place_cell_line_ends(document, cell_line_ends) do
    by_line =
      cell_line_ends
      |> Enum.group_by(&elem(&1, 0), fn {_line, start, eol} -> {start, eol} end)
      |> Map.new(fn {line, ends} ->
        ends = Enum.sort(ends)
        {line, {List.to_tuple(ends), ends |> enclosing_cell_lines(0, [], []) |> List.to_tuple()}}
      end)

    {document, _moved} = place_cell_line_end(document, by_line)
    document
  end

  # For every `{start, eol}`, the index of the nearest one before it that ends
  # at or after its start, which is the cell line it is nested in.
  @spec enclosing_cell_lines([cell_line_span()], non_neg_integer(), [{index :: non_neg_integer(), cell_line_span()}], [non_neg_integer() | nil]) :: [
          non_neg_integer() | nil
        ]
  defp enclosing_cell_lines([], _index, _open, parents), do: Enum.reverse(parents)

  defp enclosing_cell_lines([{start, _eol} = line_end | ends], index, open, parents) do
    open = Enum.drop_while(open, fn {_index, {_start, eol}} -> eol < start end)

    parent =
      case open do
        [{parent, _line_end} | _] -> parent
        [] -> nil
      end

    enclosing_cell_lines(ends, index + 1, [{index, line_end} | open], [parent | parents])
  end

  # Returns the node and, when it is a soft break that moved, where it was and
  # the column it moved to: a node that starts with it starts there too.
  @spec place_cell_line_end(node, cell_lines_by_line()) :: {node, moved() | nil} when node: MDExPure.ast_node()
  defp place_cell_line_end(%module{sourcepos: %{start: {line, column} = start} = sourcepos} = node, by_line)
       when module in [MDExPure.SoftBreak, MDExPure.LineBreak] do
    with %{^line => {ends, parents}} <- by_line,
         eol when eol != nil <- cell_line_eol(ends, parents, last_start_at_or_before(ends, column, 0, tuple_size(ends)) - 1, column) do
      if module == MDExPure.SoftBreak,
        do: {%{node | sourcepos: %{sourcepos | start: {line, eol}, end: {line, eol - 1}}}, {start, eol}},
        else: {%{node | sourcepos: %{sourcepos | end: {line, eol - 1}}}, nil}
    else
      _ -> {node, nil}
    end
  end

  defp place_cell_line_end(%{nodes: [first | rest]} = node, by_line) do
    {first, moved} = place_cell_line_end(first, by_line)
    node = %{node | nodes: [first | Enum.map(rest, &(&1 |> place_cell_line_end(by_line) |> elem(0)))]}

    case {moved, node} do
      {{{line, _column} = start, eol}, %{sourcepos: %{start: start} = sourcepos}} -> {%{node | sourcepos: %{sourcepos | start: {line, eol}}}, moved}
      _ -> {node, nil}
    end
  end

  defp place_cell_line_end(node, _by_line), do: {node, nil}

  # The number of cell lines that start at or before `column`.
  @spec last_start_at_or_before(tuple_of(cell_line_span()), pos_integer(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp last_start_at_or_before(_ends, _column, low, high) when low >= high, do: low

  defp last_start_at_or_before(ends, column, low, high) do
    middle = div(low + high, 2)

    if elem(elem(ends, middle), 0) <= column,
      do: last_start_at_or_before(ends, column, middle + 1, high),
      else: last_start_at_or_before(ends, column, low, middle)
  end

  @spec cell_line_eol(tuple_of(cell_line_span()), tuple_of(non_neg_integer() | nil), integer() | nil, pos_integer()) :: pos_integer() | nil
  defp cell_line_eol(_ends, _parents, index, _column) when index == nil or index < 0, do: nil

  defp cell_line_eol(ends, parents, index, column) do
    case elem(ends, index) do
      {_start, eol} when eol < column -> cell_line_eol(ends, parents, elem(parents, index), column)
      {_start, eol} -> eol
    end
  end

  ## Tables (comrak's src/parser/table.rs)

  # A paragraph becomes a table when a delimiter row follows a header row, and
  # a table gets a row from each line that splits into cells. Both are tried
  # last, so a line that starts another block ends the table.
  @spec handle_table(parser(), block(), boolean()) :: parser() | nil
  defp handle_table(p, container, indented) do
    if not indented and option(p, :extension, :table) do
      case container.type do
        :paragraph -> try_opening_header(p)
        :table -> try_opening_row(p, container)
        _ -> nil
      end
    end
  end

  # The paragraph was continued by this line, so it is the deepest open block.
  # Its last line is the header row. The lines before it stay a paragraph.
  @spec try_opening_header(parser()) :: parser() | nil
  defp try_opening_header(%{stack: [paragraph, parent | below]} = p) do
    line = rest(p.line, p.first_nonspace)

    if not Map.get(paragraph, :table_visited, false) and Scanners.table_start(line) do
      content = content(paragraph)

      with %{cells: delimiter_cells} <- Table.row(line, p.enabled.spoiler),
           %{cells: header_cells} = header_row when length(header_cells) == length(delimiter_cells) <- Table.row(content, p.enabled.spoiler) do
        {parent, paragraph} =
          if header_row.paragraph_offset > 0,
            do: try_inserting_table_header_paragraph(parent, paragraph, content, header_row),
            else: {parent, paragraph}

        {start_line, start_column} = start = paragraph.start
        row_start = header_row.row_start

        cells =
          Enum.reduce(header_cells, [], fn cell, cells ->
            cell_start = {start_line, start_column + cell.start_offset - row_start}
            cell_end = {start_line, start_column + cell.end_offset - row_start}
            offset = start_column + cell.start_offset - 1 + cell.internal_offset - row_start
            [table_cell(cell, cell_start, cell_end, offset) | cells]
          end)

        header_end = {start_line, start_column + byte_size(content) - newlines_of(content) - 1 - row_start}
        header = block(:table_row, start, header_end, %{header: true, children: cells})
        p = advance_offset(p, p.curline_end_col - p.offset, false)

        table =
          block(:table, start, {p.line_number, p.curline_end_col}, %{
            alignments: Enum.map(delimiter_cells, &Table.alignment/1),
            num_columns: length(header_cells),
            num_rows: 1,
            num_nonempty_cells: length(header_cells),
            children: [header]
          })

        %{p | stack: [table, parent | below]}
      else
        # The paragraph is not tried again: comrak's `table_visited`.
        _no_table -> %{p | stack: [Map.put(paragraph, :table_visited, true), parent | below]}
      end
    end
  end

  # comrak inserts the lines before the header row as a paragraph that is never
  # finalized: link reference definitions in it stay text. The backslash of
  # every `\|` in it is removed, as in a cell.
  @spec try_inserting_table_header_paragraph(parent, paragraph_block(), binary(), Table.row()) :: {parent, paragraph_block()}
        when parent: container_block()
  defp try_inserting_table_header_paragraph(parent, paragraph, content, %{paragraph_offset: paragraph_offset, row_start: row_start}) do
    if can_contain?(parent.type, :paragraph) do
      preface = binary_part(content, 0, paragraph_offset)
      {paragraph_content, escaped_pipes} = Table.unescape_pipes(preface)
      {newlines, _since_newline} = Table.count_newlines(paragraph_content)
      paragraph_content = Strings.trim_slice(paragraph_content)

      {start_line, _start_column} = paragraph.start
      {offsets, [row_offset | _]} = paragraph.offsets |> Enum.reverse() |> Enum.split(newlines)
      {_newlines, last_line_length} = preface |> binary_part(0, paragraph_offset - newlines_of(preface)) |> Table.count_newlines()

      inserted =
        block(:paragraph, paragraph.start, {start_line + newlines - 1, (List.last(offsets) || 0) + last_line_length}, %{
          content: [paragraph_content],
          offsets: Enum.reverse(offsets),
          escaped_pipes: Table.escaped_pipe_positions(paragraph_content, escaped_pipes, start_line, List.to_tuple(offsets))
        })

      paragraph = %{paragraph | start: {start_line + newlines, row_offset + 1 + row_start - paragraph_offset}}
      {%{parent | children: [inserted | parent.children]}, paragraph}
    else
      {parent, paragraph}
    end
  end

  @spec try_opening_row(parser(), table_block()) :: parser() | nil
  defp try_opening_row(p, table) do
    # The table is the container, so `continues/3` split this line into `table_row`.
    this_row = if p.blank or p.autocompleted_cells > p.max_autocompleted_cells, do: nil, else: p.table_row

    if this_row do
      line = p.line_number
      start_column = p.first_nonspace + 1
      columns = length(table.alignments)

      {cells, parsed_cells, last_column} =
        this_row.cells
        |> Enum.take(columns)
        |> Enum.reduce({[], 0, start_column}, fn cell, {cells, parsed_cells, _last_column} ->
          end_column = start_column + cell.end_offset
          offset = start_column + cell.start_offset - 1 + cell.internal_offset
          {[table_cell(cell, {line, start_column + cell.start_offset}, {line, end_column}, offset) | cells], parsed_cells + 1, end_column}
        end)

      # A row that is shorter than the header row gets empty cells.
      autocompleted = List.duplicate(block(:table_cell, {line, last_column + 1}, {line, last_column}, %{escaped_pipes: []}), columns - parsed_cells)

      p = add_child(p, :table_row, start_column, %{header: false, children: autocompleted ++ cells})
      p = advance_offset(%{p | autocompleted_cells: p.autocompleted_cells + columns - parsed_cells}, p.curline_end_col - p.offset, false)

      # comrak's `adjust_table_counters`.
      [row, table | below] = p.stack

      table = %{
        table
        | num_rows: table.num_rows + 1,
          num_nonempty_cells: table.num_nonempty_cells + parsed_cells,
          end: {p.line_number, p.curline_end_col}
      }

      %{p | stack: [row, table | below]}
    end
  end

  @spec table_cell(Table.cell(), position(), position(), offset()) :: table_cell_block()
  defp table_cell(cell, start, stop, offset) do
    {line, _column} = start

    block(:table_cell, start, stop, %{
      content: [cell.content],
      offsets: [offset],
      escaped_pipes: Table.escaped_pipe_positions(cell.content, cell.escaped_pipes, line, {offset})
    })
  end

  @spec newlines_of(binary()) :: 0..2
  defp newlines_of(binary) do
    size = byte_size(binary)

    cond do
      size >= 2 and binary_part(binary, size - 2, 2) == "\r\n" -> 2
      size >= 1 and :binary.last(binary) in [?\r, ?\n] -> 1
      true -> 0
    end
  end

  @spec advance_offset(parser(), integer(), boolean()) :: parser()
  defp advance_offset(p, count, _columns) when count <= 0, do: p

  defp advance_offset(%{line_has_tab: false} = p, count, _columns) do
    case min(count, byte_size(p.line) - p.offset) do
      bytes when bytes > 0 -> %{p | partially_consumed_tab: false, offset: p.offset + bytes, column: p.column + bytes}
      _none -> p
    end
  end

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
  @spec add_child(parser(), block_type(), pos_integer(), block_data()) :: parser()
  defp add_child(p, type, start_column, data \\ %{}) do
    p = p |> close_unmatched_blocks() |> make_room(type)
    %{p | stack: [block(type, {p.line_number, start_column}, {p.line_number, p.curline_end_col}, data) | p.stack]}
  end

  @spec make_room(parser(), block_type()) :: parser()
  defp make_room(p, type) do
    if can_contain?(hd(p.stack).type, type), do: p, else: p |> close_top() |> make_room(type)
  end

  @spec can_contain?(block_type(), block_type()) :: boolean()
  defp can_contain?(parent, child)
       when parent in [
              :document,
              :block_quote,
              :multiline_block_quote,
              :block_directive,
              :alert,
              :callout,
              :callout_title,
              :item,
              :footnote_definition
            ] or
              parent in [:description_details, :grid_table_cell],
       do: child != :item

  defp can_contain?(:list, child), do: child == :item
  defp can_contain?(:description_list, child), do: child == :description_item
  defp can_contain?(:description_item, child), do: child == :description_details
  defp can_contain?(:table, child), do: child == :table_row
  defp can_contain?(_parent, _child), do: false

  @spec accepts_lines?(block_type()) :: boolean()
  defp accepts_lines?(type), do: type in [:paragraph, :heading, :subtext, :code_block, :heex_block, :math_block, :multiline_comment]

  @spec close_unmatched_blocks(parser()) :: parser()
  defp close_unmatched_blocks(%{unmatched: 0} = p), do: p
  defp close_unmatched_blocks(p), do: p |> close_top() |> close_unmatched_blocks()

  @spec close_top(parser()) :: parser()
  defp close_top(%{stack: [block, parent | below]} = p) do
    {block, p} = finalize(p, block)

    parent =
      case block do
        nil -> parent
        {:link_ref_defs, defs} -> anchor_link_ref_defs(parent, defs)
        {:blocks, blocks} -> %{parent | children: blocks ++ parent.children}
        %{type: :description_item, tight: true} = item -> %{parent | children: loosen_description_item(item, parent.children)}
        block -> %{parent | children: [block | parent.children]}
      end

    %{p | stack: [parent | below], unmatched: max(p.unmatched - 1, 0)}
  end

  # With `parse: [leave_link_reference_definitions: true]`, the definitions
  # taken off a paragraph that has nothing else go where it was. comrak inserts
  # definitions once every block is closed (`insert_link_ref_defs`), so that no
  # rule that looks at the children of a block sees them. Until then they wait
  # on the block they go after (`LinkRefDefAnchor::After`) or, without one, on
  # the block they are the first children of (`FirstIn`), the last one first.
  # The definitions of a paragraph that is kept wait on it, in `:link_ref_defs` (`Before`).
  @spec anchor_link_ref_defs(parent, link_ref_defs()) :: parent when parent: container_block()
  defp anchor_link_ref_defs(%{children: [previous | children]} = parent, defs) do
    %{parent | children: [Map.update(previous, :link_ref_defs_after, defs, &(defs ++ &1)) | children]}
  end

  defp anchor_link_ref_defs(%{children: []} = parent, defs), do: Map.update(parent, :link_ref_defs_first, defs, &(defs ++ &1))

  @spec container(parser()) :: block()
  defp container(p), do: Enum.at(p.stack, p.unmatched)

  ## Add text to container

  @spec add_text_to_container(parser(), boolean()) :: parser()
  defp add_text_to_container(p, lazy_callout) do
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

    comment_blank =
      container.type == :multiline_comment and elem(container.start, 0) != p.line_number and (p.blank or container.last_line_blank)

    last_line_blank =
      comment_blank or
        (p.blank and
           case container.type do
             type when type in [:block_quote, :multiline_block_quote, :alert, :callout, :callout_title] -> false
             type when type in [:heading, :subtext, :thematic_break, :math_block, :multiline_comment] -> false
             :code_block -> not container.fenced
             :item -> container.children != [] or unmatched != [] or elem(container.start, 0) != p.line_number
             _ -> true
           end)

    container = %{container | last_line_blank: last_line_blank}
    ancestors = Enum.map(ancestors, &%{&1 | last_line_blank: false})
    p = %{p | stack: unmatched ++ [container | ancestors]}

    lazy = p.unmatched > 0 and not p.blank and not p.enabled.greentext

    cond do
      lazy and hd(p.stack).type == :paragraph ->
        p |> advance_offset(p.first_nonspace - p.offset, false) |> add_line(p.line)

      lazy and lazy_callout and hd(p.stack).type == :callout ->
        p = advance_offset(p, p.first_nonspace - p.offset, false)
        paragraph = block(:paragraph, {p.line_number, p.first_nonspace + 1}, {p.line_number, p.curline_end_col})
        add_line(%{p | stack: [paragraph | p.stack]}, p.line)

      true ->
        p |> close_unmatched_blocks() |> add_text()
    end
  end

  @spec add_text(parser()) :: parser()
  defp add_text(%{stack: [%{type: type} | _]} = p) when type in [:code_block, :math_block], do: add_line(p, p.line)
  defp add_text(%{stack: [%{type: :grid_table} | _]} = p), do: add_grid_table_line(p)

  defp add_text(%{stack: [%{type: :multiline_comment} | _]} = p) do
    case Comments.block_end(p.line, p.offset) do
      nil ->
        add_line(p, p.line)

      end_offset ->
        p = add_line(p, binary_part(p.line, 0, end_offset))
        %{stack: [comment | below]} = p = advance_offset(p, end_offset + 2 - p.offset, false)
        p = %{p | stack: [%{comment | closed: true, end: {p.line_number, p.offset}} | below]} |> close_top() |> find_first_nonspace()

        if p.blank, do: p, else: p |> open_new_blocks(true, false) |> add_text_to_container(false)
    end
  end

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

  defp add_text(%{stack: [%{type: :heex_block, node: node} | _]} = p) do
    {ends?, depth} = PhoenixHeex.ends_block(node, rest(p.line, p.first_nonspace), p.heex_block_depth)
    p = add_line(%{p | heex_block_depth: depth}, p.line)
    if ends?, do: close_top(p), else: p
  end

  defp add_text(%{blank: true} = p), do: p

  defp add_text(%{stack: [%{type: :heading, setext: false} = heading | below]} = p) do
    {line, closed} = chop_trailing_hashes(p.line)
    p = %{p | stack: [%{heading | closed: closed} | below]}

    # `###     ###` chops to `###`, which is shorter than first_nonspace: no text to add.
    if p.first_nonspace <= byte_size(line), do: p |> advance_offset(p.first_nonspace - p.offset, false) |> add_line(line), else: p
  end

  defp add_text(%{stack: [%{type: :paragraph, heex_unclosed: true} | _]} = p) do
    p = if p.partially_consumed_tab, do: advance_offset(p, 1, false), else: p
    add_line(p, p.line)
  end

  defp add_text(%{stack: [%{type: type} | _]} = p) when type in [:paragraph, :heading, :subtext] do
    p |> advance_offset(p.first_nonspace - p.offset, false) |> add_line(p.line)
  end

  defp add_text(p) do
    p |> add_child(:paragraph, p.first_nonspace + 1) |> advance_offset(p.first_nonspace - p.offset, false) |> add_line(p.line)
  end

  @spec add_line(parser(), line()) :: parser()
  defp add_line(%{stack: [block | below]} = p, line) do
    # Keep the end column of the line as written, before a tab is expanded.
    block =
      if not p.blank and block.type in [:code_block, :html_block, :heex_block, :math_block, :multiline_comment],
        do: %{block | end: {p.line_number, p.curline_end_col}},
        else: block

    block =
      if p.enabled.phoenix_heex and block.type == :paragraph,
        do: Map.put(block, :heex_unclosed, heex_unclosed?(block, rest(line, p.offset))),
        else: block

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

  @spec heex_unclosed?(paragraph_block(), binary()) :: boolean()
  defp heex_unclosed?(paragraph, added) do
    case :binary.matches(added, "<%") do
      [] ->
        Map.get(paragraph, :heex_unclosed, false) and :binary.match(added, "%>") == :nomatch

      opens ->
        {open, 2} = List.last(opens)
        :binary.match(added, "%>", scope: {open + 2, byte_size(added) - open - 2}) == :nomatch
    end
  end

  @spec line_text(binary()) :: iodata()
  defp line_text(text) do
    size = byte_size(text)

    cond do
      size >= 2 and binary_part(text, size - 2, 2) == "\r\n" -> [binary_part(text, 0, size - 2), "\n"]
      size >= 1 and :binary.last(text) == ?\r -> [binary_part(text, 0, size - 1), "\n"]
      true -> text
    end
  end

  @spec chop_trailing_hashes(line()) :: {line(), closed :: boolean()}
  defp chop_trailing_hashes(line) do
    line = Strings.rtrim_slice(line)
    without_hashes = String.trim_trailing(line, "#")

    if without_hashes != line and space_or_tab?(last_byte(without_hashes)),
      do: {Strings.rtrim_slice(without_hashes), true},
      else: {line, false}
  end

  ## Finalize

  @spec finalize_document(parser()) :: MDExPure.Document.t()
  defp finalize_document(p) do
    p = finalize_blocks(p)
    [document] = p.stack
    {document, p} = finalize(p, document)

    document =
      if option(p, :parse, :leave_link_reference_definitions),
        do: document |> insert_link_ref_defs() |> elem(0),
        else: document

    tasklist = option(p, :extension, :tasklist)
    footnotes = if option(p, :extension, :footnotes), do: Footnotes.labels(document.children)

    context = %{
      inline_options: Map.put(Inlines.options(p.options), :footnotes, footnotes),
      crlf_lines: p.crlf_lines,
      item_task: if(tasklist, do: :item),
      footnotes_leave_items: footnotes != nil and not option(p, :parse, :leave_footnote_definitions),
      cell_task: if(tasklist and option(p, :parse, :tasklist_in_table), do: :cell)
    }

    {node, refmap} = to_node(document, p.refmap, context)

    node =
      if footnotes,
        do: Footnotes.process(%{node | nodes: node.nodes ++ Enum.reverse(refmap.footnote_defs)}, option(p, :parse, :leave_footnote_definitions)),
        else: node

    place_cell_line_ends(node, p.cell_line_ends)
  end

  # With `parse: [sourcepos_chars: true]`, the columns of every `sourcepos`
  # count characters and not bytes. `columns` keeps, per line that has a node,
  # what its byte columns convert to.
  @spec convert_sourcepos_columns_to_chars(MDExPure.Document.t(), binary()) :: MDExPure.Document.t()
  defp convert_sourcepos_columns_to_chars(document, md) do
    {document, _columns} = convert_sourcepos(document, md |> lines_with_endings() |> List.to_tuple(), %{})
    document
  end

  @spec convert_sourcepos(node, tuple_of(line()), char_columns_by_line()) :: {node, char_columns_by_line()} when node: MDExPure.ast_node()
  defp convert_sourcepos(%{sourcepos: %{start: start, end: stop} = sourcepos} = node, lines, columns) do
    {start, columns} = convert_line_column(start, lines, columns)
    {stop, columns} = convert_line_column(stop, lines, columns)
    node = %{node | sourcepos: %{sourcepos | start: start, end: stop}}

    case node do
      %{nodes: nodes} ->
        {nodes, columns} = Enum.map_reduce(nodes, columns, &convert_sourcepos(&1, lines, &2))
        {%{node | nodes: nodes}, columns}

      _ ->
        {node, columns}
    end
  end

  @spec convert_line_column(position(), tuple_of(line()), char_columns_by_line()) :: {position(), char_columns_by_line()}
  defp convert_line_column({line, column}, lines, columns) when column == 0 or line < 1 or line > tuple_size(lines),
    do: {{line, column}, columns}

  defp convert_line_column({line, column}, lines, columns) do
    {char_columns, columns} =
      case columns do
        %{^line => char_columns} ->
          {char_columns, columns}

        _ ->
          char_columns = char_columns(elem(lines, line - 1))
          {char_columns, Map.put(columns, line, char_columns)}
      end

    {{line, char_col(char_columns, column)}, columns}
  end

  # comrak's `CharColumns`: for a line that is not ASCII, how many characters
  # start in its first n bytes, for every n up to its size.
  @spec char_columns(line()) :: char_columns()
  defp char_columns(line) do
    if ascii?(line) do
      {:ascii, byte_size(line)}
    else
      {starts, count} =
        Enum.map_reduce(:binary.bin_to_list(line), 0, fn byte, count -> {count, count + if(Bitwise.band(byte, 0xC0) == 0x80, do: 0, else: 1)} end)

      {:starts, List.to_tuple(starts ++ [count])}
    end
  end

  @spec ascii?(binary()) :: boolean()
  defp ascii?(<<byte, rest::binary>>) when byte < 0x80, do: ascii?(rest)
  defp ascii?(rest), do: rest == <<>>

  # A column after the end of the line is the one after its last character.
  @spec char_col(char_columns(), pos_integer()) :: non_neg_integer()
  defp char_col({:ascii, size}, byte_col), do: min(byte_col, size + 1)
  defp char_col({:starts, starts}, byte_col) when byte_col < tuple_size(starts), do: elem(starts, byte_col)
  defp char_col({:starts, starts}, _byte_col), do: elem(starts, tuple_size(starts) - 1) + 1

  # The lines of the document, each with its line ending.
  @spec lines_with_endings(binary()) :: [line()]
  defp lines_with_endings(md) do
    {lines, start} =
      Enum.reduce(:binary.matches(md, ["\r\n", "\r", "\n"]), {[], 0}, fn {pos, size}, {lines, start} ->
        {[binary_part(md, start, pos + size - start) | lines], pos + size}
      end)

    Enum.reverse(if start < byte_size(md), do: [rest(md, start) | lines], else: lines)
  end

  @spec finalize_blocks(parser()) :: parser()
  defp finalize_blocks(%{stack: [_document]} = p), do: p
  defp finalize_blocks(p), do: p |> close_top() |> finalize_blocks()

  # Returns the closed block. For a paragraph that held nothing but link
  # reference definitions, returns `{:link_ref_defs, definitions}` when they
  # are kept and `nil` otherwise.
  @spec finalize(parser(), block()) :: {closed(), parser()}
  defp finalize(p, block) do
    last_content_end = block.end

    block_end =
      cond do
        # These set their end themselves.
        block.type in [:thematic_break, :table, :table_row, :multiline_comment] ->
          block.end

        block.type in [
          :list,
          :item,
          :footnote_definition,
          :multiline_block_quote,
          :block_directive,
          :description_list,
          :description_item,
          :description_details
        ] or
            (block.type == :alert and block.multiline) ->
          case block.children do
            [last_child | _] -> last_child.end
            [] -> max(last_content_end, p.last_content_line_end)
          end

        p.curline_len == 0 ->
          {p.line_number, p.last_line_length}

        block.type == :document or (block.type == :code_block and block.fenced and block.closed) or
          (block.type == :math_block and block.closed) or
            (p.callout_titles > 0 and elem(block.start, 0) == p.line_number) ->
          {p.line_number, p.curline_end_col}

        true ->
          {p.line_number - 1, p.last_line_length}
      end

    finalize(p, %{block | end: block_end}, last_content_end)
  end

  @spec finalize(parser(), block(), position()) :: {closed(), parser()}
  defp finalize(p, %{type: :paragraph} = paragraph, _last_content_end) do
    case resolve_reference_link_definitions(p, paragraph) do
      {true, paragraph, p} -> {paragraph, p}
      {false, %{link_ref_defs: defs}, p} -> {{:link_ref_defs, defs}, p}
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

      {attrs, raw_info} = (option(p, :extension, :fenced_code_attributes) && Attributes.parse_off(raw_info)) || {nil, raw_info}
      info = raw_info |> Entity.unescape_html() |> Strings.trim_slice() |> Strings.unescape()
      info = if info == "", do: default_info(p), else: info
      literal = if literal != "" and :binary.last(literal) != ?\n, do: literal <> "\n", else: literal
      {Map.merge(code_block, %{info: info, literal: literal, attrs: attrs}), p}
    else
      {%{code_block | literal: remove_trailing_blank_lines(content) <> "\n"}, p}
    end
  end

  # The first line of the content is what follows the opening `$$`.
  defp finalize(p, %{type: :math_block} = math_block, last_content_end) do
    literal =
      case :binary.split(content(math_block), "\n") do
        [_fence_line, literal] -> literal
        [_fence_line] -> ""
      end

    {%{math_block | literal: literal, end: if(math_block.closed, do: math_block.end, else: last_content_end)}, p}
  end

  defp finalize(p, %{type: :grid_table} = table, _last_content_end), do: finalize_grid_table(p, table)
  defp finalize(p, %{type: :multiline_comment} = comment, _last_content_end), do: {%{comment | literal: content(comment)}, p}

  defp finalize(p, %{type: :callout_title} = title, _last_content_end) do
    {if(title.children != [], do: title), %{p | callout_titles: p.callout_titles - 1}}
  end

  defp finalize(p, %{type: :heading} = heading, _last_content_end) do
    case option(p, :extension, :header_attributes) && Attributes.parse_off(content(heading)) do
      {attrs, content} -> {Map.merge(heading, %{content: [content], attrs: attrs}), p}
      _ -> {heading, p}
    end
  end

  defp finalize(p, %{type: type} = block, last_content_end) when type in [:html_block, :heex_block] do
    {%{block | end: last_content_end, literal: content(block)}, p}
  end

  defp finalize(p, %{type: :list} = list, _last_content_end) do
    {%{list | list: %{list.list | tight: determine_list_tight(list)}}, p}
  end

  defp finalize(p, block, _last_content_end), do: {block, p}

  # comrak's `Parse::default_info`: `parse: [default_info_string: _]`, trimmed.
  @spec default_info(parser()) :: binary()
  defp default_info(p) do
    case option(p, :parse, :default_info_string) do
      info when is_binary(info) -> Strings.trim_slice(info)
      _ -> ""
    end
  end

  @spec content(block()) :: binary()
  defp content(block), do: block.content |> Enum.reverse() |> IO.iodata_to_binary()

  # Takes the link reference definitions off the start of a paragraph and
  # returns whether anything is left. With
  # `parse: [leave_link_reference_definitions: true]` the definitions are added
  # to `:link_ref_defs` of the paragraph, the last one first.
  @spec resolve_reference_link_definitions(parser(), paragraph_block()) :: {has_content :: boolean(), paragraph_block(), parser()}
  defp resolve_reference_link_definitions(p, paragraph) do
    content = content(paragraph)
    {pos, indent, refmap, found} = parse_references(content, 0, 0, p.refmap, [])

    if pos == 0 do
      {not blank_to_line_end?(content), %{paragraph | content: [content]}, p}
    else
      {start_line, _column} = paragraph.start
      offsets = Enum.reverse(paragraph.offsets)

      defs =
        if option(p, :parse, :leave_link_reference_definitions),
          do: link_ref_defs(Enum.reverse(found), content, List.to_tuple(offsets), start_line),
          else: []

      consumed_lines = length(:binary.matches(binary_part(content, 0, pos), "\n"))
      content = rest(content, pos)
      offsets = Enum.drop(offsets, consumed_lines)

      {column, offsets} =
        case offsets do
          [first | others] -> {first + indent, [first + indent | others]}
          [] -> {p.first_nonspace, []}
        end

      paragraph = %{paragraph | content: [content], offsets: Enum.reverse(offsets), start: {start_line + consumed_lines, column + 1}}
      paragraph = if defs == [], do: paragraph, else: Map.update(paragraph, :link_ref_defs, defs, &(defs ++ &1))
      {not blank_to_line_end?(content), paragraph, %{p | refmap: refmap}}
    end
  end

  # `found` holds `{offset, size, definition}` for every definition that was added to the reference map, the last one first.
  @spec parse_references(binary(), offset(), non_neg_integer(), Inlines.refmap(), [found_definition()]) ::
          {offset(), indent :: non_neg_integer(), Inlines.refmap(), [found_definition()]}
  defp parse_references(content, pos, indent, refmap, found) do
    with true <- byte_at(content, pos) == ?[,
         {consumed, definition} <- Inlines.parse_reference_inline(rest(content, pos)) do
      {refmap, found} =
        if definition do
          refmap = Inlines.refmap_insert(refmap, Strings.normalize_label(definition.label), definition.url, definition.title)
          {refmap, [{pos, consumed, definition} | found]}
        else
          {refmap, found}
        end

      pos = pos + consumed
      indent = count_spaces(content, pos, 0)
      parse_references(content, pos + indent, indent, refmap, found)
    else
      _ -> {pos, indent, refmap, found}
    end
  end

  # The definitions as blocks, the last one first. A definition is at its
  # bytes in the document, without the line ending after it.
  @spec link_ref_defs([found_definition()], binary(), tuple_of(offset()), pos_integer()) :: link_ref_defs()
  defp link_ref_defs(found, content, offsets, start_line) do
    {defs, _cursor} =
      Enum.reduce(found, {[], {0, 0}}, fn {pos, size, definition}, {defs, cursor} ->
        last = pos + size - if(:binary.at(content, pos + size - 1) == ?\n, do: 1, else: 0) - 1
        {start, cursor} = seek(cursor, content, offsets, start_line, pos)
        {stop, cursor} = seek(cursor, content, offsets, start_line, last)
        label = Strings.normalize_label(definition.label, :preserve)
        {[block(:link_reference_definition, start, stop, %{label: label, url: definition.url, title: definition.title}) | defs], cursor}
      end)

    defs
  end

  # comrak's `LineCursor::seek`: the line and column of the byte at `ix` of the
  # content of a paragraph. The cursor is the line of the paragraph it is on
  # and the offset that line starts at, and it only moves forward.
  @spec seek(line_cursor(), binary(), tuple_of(offset()), pos_integer(), offset()) :: {position(), line_cursor()}
  defp seek({line, start}, content, offsets, start_line, ix) do
    case :binary.match(content, "\n", scope: {start, ix - start}) do
      {newline, 1} -> seek({line + 1, newline + 1}, content, offsets, start_line, ix)
      :nomatch -> {{start_line + line, elem(offsets, line) + ix - start + 1}, {line, start}}
    end
  end

  # comrak's `insert_link_ref_defs`: puts the definitions among the children
  # of their parents, and moves the end of the parent and of the blocks around
  # it to the end of the last definition, up to the first block that ends later.
  #
  # Returns the block and the end that the block around it has to reach, or `nil`.
  @spec insert_link_ref_defs(block) :: {block, position() | nil} when block: block()
  defp insert_link_ref_defs(block) do
    {first, block} = Map.pop(block, :link_ref_defs_first, [])

    {children, stop} =
      block.children
      |> Enum.reverse()
      |> Enum.reduce({first, last_end(first)}, fn child, {children, stop} ->
        {child, child_stop} = insert_link_ref_defs(child)
        {before, child} = Map.pop(child, :link_ref_defs, [])
        {following, child} = Map.pop(child, :link_ref_defs_after, [])
        # `nil` sorts before every position.
        {following ++ [child | before ++ children], Enum.max([stop, child_stop, last_end(before), last_end(following)])}
      end)

    block = %{block | children: children}
    if stop != nil and block.end < stop, do: {%{block | end: stop}, stop}, else: {block, nil}
  end

  @spec last_end(link_ref_defs()) :: position() | nil
  defp last_end([last | _]), do: last.end
  defp last_end([]), do: nil

  @spec determine_list_tight(list_block()) :: boolean()
  defp determine_list_tight(list) do
    {_has_next, tight} =
      Enum.reduce(list.children, {false, true}, fn item, {has_next, tight} ->
        {true, tight and not (item.last_line_blank and has_next) and not loosening_child?(item.children, has_next)}
      end)

    tight
  end

  # Children are held last first, so only the head has no next sibling.
  @spec loosening_child?([block()], boolean()) :: boolean()
  defp loosening_child?(children, item_has_next) do
    {_has_next, loosens} =
      Enum.reduce(children, {false, false}, fn child, {has_next, loosens} ->
        {true, loosens or ((item_has_next or has_next) and ends_with_blank_line?(child))}
      end)

    loosens
  end

  @spec ends_with_blank_line?(block()) :: boolean()
  defp ends_with_blank_line?(%{last_line_blank: true}), do: true

  defp ends_with_blank_line?(%{type: type, children: [last_child | _]})
       when type in [:list, :item, :description_list, :description_item, :description_details],
       do: ends_with_blank_line?(last_child)

  defp ends_with_blank_line?(_block), do: false

  # Returns the items of the description list with the tight `item` added, the
  # last one first. An item with a term starts a group. A blank line between
  # two blocks of the details makes the item loose, and with it the items
  # before it in its group.
  @spec loosen_description_item(description_item_block(), [description_item_block()]) :: [description_item_block(), ...]
  defp loosen_description_item(%{children: [details | term]} = item, previous) do
    gap = match?([_last | _], details.children) and Enum.any?(tl(details.children), &ends_with_blank_line?/1)

    cond do
      gap -> [%{item | tight: false} | loosen_description_group(term, previous)]
      term == [] and match?([%{tight: false} | _], previous) -> [%{item | tight: false} | previous]
      true -> [item | previous]
    end
  end

  @spec loosen_description_group([description_term_block()], [description_item_block()]) :: [description_item_block()]
  defp loosen_description_group([], [%{tight: true, children: [_details | term]} = previous | earlier]) do
    [%{previous | tight: false} | loosen_description_group(term, earlier)]
  end

  defp loosen_description_group(_term, previous), do: previous

  ## Nodes

  # Inlines are parsed here, after every link reference definition is known,
  # in document order, as comrak's process_inlines does.
  @spec to_node(block(), Inlines.refmap(), context()) :: {block_node(), Inlines.refmap()}
  defp to_node(%{type: :document} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.Document{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :block_quote} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.BlockQuote{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :multiline_block_quote} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)

    node = %MDExPure.MultilineBlockQuote{
      nodes: nodes,
      fence_length: block.fence_length,
      fence_offset: block.fence_offset,
      sourcepos: sourcepos(block)
    }

    {node, refmap}
  end

  defp to_node(%{type: :block_directive} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)

    node = %MDExPure.BlockDirective{
      nodes: nodes,
      info: block.info,
      fence_length: block.fence_length,
      fence_offset: block.fence_offset,
      sourcepos: sourcepos(block)
    }

    {node, refmap}
  end

  defp to_node(%{type: :alert} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)

    node = %MDExPure.Alert{
      nodes: nodes,
      alert_type: block.alert_type,
      title: block.title,
      multiline: block.multiline,
      fence_length: block.fence_length,
      fence_offset: block.fence_offset,
      sourcepos: sourcepos(block)
    }

    {node, refmap}
  end

  defp to_node(%{type: :callout} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)

    node = %MDExPure.Callout{
      nodes: nodes,
      callout_type: block.callout_type,
      metadata: block.metadata,
      fold: block.fold,
      sourcepos: sourcepos(block)
    }

    {node, refmap}
  end

  defp to_node(%{type: :callout_title} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.CalloutTitle{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :footnote_definition} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.FootnoteDefinition{nodes: nodes, name: block.name, total_references: 0, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :description_list} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.DescriptionList{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :description_item} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)

    node = %MDExPure.DescriptionItem{
      nodes: nodes,
      marker_offset: block.marker_offset,
      padding: block.padding,
      tight: block.tight,
      sourcepos: sourcepos(block)
    }

    {node, refmap}
  end

  defp to_node(%{type: :description_term} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.DescriptionTerm{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :description_details} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.DescriptionDetails{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :list} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    list = %{block.list | is_task_list: Enum.any?(nodes, &is_struct(&1, MDExPure.TaskItem))}
    {struct!(MDExPure.List, list_fields(list, nodes, block)), refmap}
  end

  # comrak looks for the task marker once the footnote definitions have left
  # the item, so the paragraph after them is its first child.
  defp to_node(%{type: :item} = block, refmap, %{item_task: :item} = context) do
    {footnotes, children} =
      block.children |> Enum.reverse() |> Enum.split_while(&(context.footnotes_leave_items and &1.type == :footnote_definition))

    {footnotes, refmap} = Enum.map_reduce(footnotes, refmap, &to_node(&1, &2, context))

    with [%{type: :paragraph} = paragraph | children] <- children,
         {[{:task, marker, adjust} | inlines], refmap} <- parse_inlines(paragraph, refmap, context, :item) do
      {nodes, refmap} = Enum.map_reduce(children, refmap, &to_node(&1, &2, context))
      {line, _column} = paragraph.start
      paragraph = %MDExPure.Paragraph{nodes: restore(inlines, paragraph), sourcepos: %MDExPure.Sourcepos{start: {line, adjust}, end: paragraph.end}}
      nodes = if adjust, do: [paragraph | nodes], else: nodes
      {%MDExPure.TaskItem{nodes: footnotes ++ nodes, checked: marker != "", marker: marker, sourcepos: sourcepos(block)}, refmap}
    else
      [] ->
        {struct!(MDExPure.ListItem, list_fields(block.list, footnotes, block)), refmap}

      [_block | _] = children ->
        {nodes, refmap} = Enum.map_reduce(children, refmap, &to_node(&1, &2, context))
        {struct!(MDExPure.ListItem, list_fields(block.list, footnotes ++ nodes, block)), refmap}

      {inlines, refmap} ->
        [paragraph | children] = children
        {nodes, refmap} = Enum.map_reduce(children, refmap, &to_node(&1, &2, context))
        paragraph = %MDExPure.Paragraph{nodes: restore(inlines, paragraph), sourcepos: sourcepos(paragraph)}
        {struct!(MDExPure.ListItem, list_fields(block.list, footnotes ++ [paragraph | nodes], block)), refmap}
    end
  end

  defp to_node(%{type: :item} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {struct!(MDExPure.ListItem, list_fields(block.list, nodes, block)), refmap}
  end

  defp to_node(%{type: :paragraph} = block, refmap, context) do
    {nodes, refmap} = parse_inlines(block, refmap, context, nil)
    {%MDExPure.Paragraph{nodes: restore(nodes, block), sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :table} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)

    node = %MDExPure.Table{
      nodes: nodes,
      alignments: block.alignments,
      num_columns: block.num_columns,
      num_rows: block.num_rows,
      num_nonempty_cells: block.num_nonempty_cells,
      sourcepos: sourcepos(block)
    }

    {node, refmap}
  end

  defp to_node(%{type: :table_row} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.TableRow{nodes: nodes, header: block.header, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :table_cell} = block, refmap, context) do
    {nodes, refmap} = parse_inlines(block, refmap, context, context.cell_task)
    {%MDExPure.TableCell{nodes: restore(nodes, block), sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :heading} = block, refmap, context) do
    {nodes, refmap} = parse_inlines(block, refmap, context, nil)
    node = %MDExPure.Heading{nodes: nodes, level: block.level, setext: block.setext, closed: block.closed, sourcepos: sourcepos(block)}
    {%{node | attrs: Map.get(block, :attrs)}, refmap}
  end

  defp to_node(%{type: :subtext} = block, refmap, context) do
    {nodes, refmap} = parse_inlines(block, refmap, context, nil)
    {%MDExPure.Subtext{nodes: nodes, sourcepos: sourcepos(block)}, refmap}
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
      attrs: Map.get(block, :attrs),
      sourcepos: sourcepos(block)
    }

    {node, refmap}
  end

  defp to_node(%{type: :front_matter} = block, refmap, _context) do
    {%MDExPure.FrontMatter{literal: block.literal, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :heex_block} = block, refmap, _context) do
    {%MDExPure.HeexBlock{node: block.node, literal: block.literal, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :html_block} = block, refmap, _context) do
    {%MDExPure.HtmlBlock{block_type: block.block_type, literal: block.literal, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :link_reference_definition} = block, refmap, _context) do
    {%MDExPure.LinkReferenceDefinition{label: block.label, url: block.url, title: block.title, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :math_block} = block, refmap, _context) do
    {%MDExPure.MathBlock{fence_offset: block.fence_offset, literal: block.literal, closed: block.closed, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :multiline_comment} = block, refmap, _context) do
    {%MDExPure.MultilineComment{literal: block.literal, closed: block.closed, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :grid_table} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    columns = for column <- block.columns, do: struct!(MDExPure.GridTableColumn, column)
    {%MDExPure.GridTable{nodes: nodes, columns: columns, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :grid_table_row} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.GridTableRow{nodes: nodes, section: block.section, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :grid_table_cell} = block, refmap, context) do
    {nodes, refmap} = to_nodes(block.children, refmap, context)
    {%MDExPure.GridTableCell{nodes: nodes, column: block.column, colspan: block.colspan, rowspan: block.rowspan, sourcepos: sourcepos(block)}, refmap}
  end

  defp to_node(%{type: :thematic_break} = block, refmap, _context) do
    {%MDExPure.ThematicBreak{sourcepos: sourcepos(block)}, refmap}
  end

  @spec to_nodes([block()], Inlines.refmap(), context()) :: {[block_node()], Inlines.refmap()}
  defp to_nodes(children, refmap, context) do
    children |> Enum.reverse() |> Enum.map_reduce(refmap, &to_node(&1, &2, context))
  end

  @spec parse_inlines(
          paragraph_block() | heading_block() | subtext_block() | table_cell_block(),
          Inlines.refmap(),
          context(),
          Inlines.task_kind() | nil
        ) ::
          {[Inlines.task_marker() | Inlines.inline() | Inlines.restored()], Inlines.refmap()}
  defp parse_inlines(%{start: {line, _column}, offsets: offsets} = block, refmap, context, task) do
    position = %{
      line: line,
      offsets: offsets |> Enum.reverse() |> List.to_tuple(),
      crlf_lines: context.crlf_lines,
      escaped_pipes: Map.get(block, :escaped_pipes, []),
      task: task
    }

    Inlines.parse_inlines(content(block), refmap, position, context.inline_options)
  end

  @spec restore([Inlines.inline() | Inlines.restored()], paragraph_block() | table_cell_block()) :: [Inlines.inline()]
  defp restore(nodes, block), do: Table.restore(nodes, Map.get(block, :escaped_pipes, []))

  @spec list_fields(list_data(), [block_node()], list_block() | item_block()) :: list_fields()
  defp list_fields(list, nodes, block) do
    bullet_char = if list.bullet_char == 0, do: "", else: <<list.bullet_char>>
    list |> Map.merge(%{nodes: nodes, bullet_char: bullet_char, sourcepos: sourcepos(block)})
  end

  @spec sourcepos(block()) :: MDExPure.Sourcepos.t()
  defp sourcepos(block), do: %MDExPure.Sourcepos{start: block.start, end: block.end}

  ## Bytes

  @spec option(parser(), :extension | :parse | :render, atom()) :: term()
  defp option(p, group, key), do: p.options |> Map.fetch!(group) |> Map.get(key, false)

  @spec byte_at(binary(), offset()) :: byte() | nil
  defp byte_at(binary, pos) when pos < byte_size(binary), do: :binary.at(binary, pos)
  defp byte_at(_binary, _pos), do: nil

  @spec last_byte(binary()) :: byte() | nil
  defp last_byte(""), do: nil
  defp last_byte(binary), do: :binary.last(binary)

  @spec rest(binary(), offset()) :: binary()
  defp rest(binary, pos) when pos >= byte_size(binary), do: ""
  defp rest(binary, pos), do: binary_part(binary, pos, byte_size(binary) - pos)

  @spec line_end?(byte() | nil) :: boolean()
  defp line_end?(byte), do: byte in [nil, ?\n, ?\r]
  @spec space_or_tab?(byte() | nil) :: boolean()
  defp space_or_tab?(byte), do: byte in [?\s, ?\t]

  @spec count_byte(binary(), offset(), byte(), non_neg_integer()) :: non_neg_integer()
  defp count_byte(binary, pos, byte, count) do
    if byte_at(binary, pos) == byte, do: count_byte(binary, pos + 1, byte, count + 1), else: count
  end

  @spec count_spaces(binary(), offset(), non_neg_integer()) :: non_neg_integer()
  defp count_spaces(binary, pos, count) do
    if space_or_tab?(byte_at(binary, pos)), do: count_spaces(binary, pos + 1, count + 1), else: count
  end

  @spec blank_to_line_end?(binary()) :: boolean()
  defp blank_to_line_end?(content), do: blank_from?(content, 0)

  @spec remove_trailing_blank_lines(binary()) :: binary()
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

  @spec last_nonblank(binary(), non_neg_integer()) :: non_neg_integer()
  defp last_nonblank(_content, 0), do: 0

  defp last_nonblank(content, pos) do
    if :binary.at(content, pos - 1) in [?\s, ?\t, ?\n, ?\r], do: last_nonblank(content, pos - 1), else: pos
  end
end
