defmodule MDExPure.DocumentCheck do
  @moduledoc """
  Whether mdex_native can read a document: a port of the decoders Rustler derives for the structs of
  mdex_native's `types/document.rs`, which `document_term_to_comrak_ast` runs before it renders and which
  make it return `InvalidInputError` with `reason: :invalid_document` when any of them fails.

  Each node is a struct of one of the 58 node modules, with every field of that module present. A string is
  a binary that is valid UTF-8, an `usize` an integer from 0 to 2⁶⁴ − 1, an `u32` and an `u8` an integer from 0
  to 2³² − 1 (Rustler's `u8` decoder reads an `u32` and keeps its low byte), a heading level an integer from 1
  to 6, a boolean `true` or `false`, an enumeration one of its atoms, an option also `nil`, a pair a tuple of
  two, and a list a proper list. Extra keys are read past, and the children of a node are the proper list under
  its `:nodes` key, also when its struct has no such field, which is how `decode_document_node` finds them.
  Which node may hold which is not checked, as in mdex_native. One case differs on purpose: an improper list
  under `:nodes` makes mdex_native's Rustler `ListIterator` panic, and here it is a document that is not valid.
  """

  @typedoc "A value as a hand-built document may hold it, of any shape."
  @type value :: atom() | number() | bitstring() | list() | tuple() | map() | pid() | port() | reference() | fun()

  @typedoc "What a field holds, by the Rust type it decodes to."
  @type kind ::
          :nodes
          | :sourcepos
          | :attributes
          | :grid_table_column
          | :string
          | :usize
          | :u32
          | :u8
          | :heading_level
          | :bool
          | {:option, kind()}
          | {:list, kind()}
          | {:pair, kind(), kind()}
          | {:enum, [atom()]}

  @parts [
    {MDExPure.Sourcepos, [start: {:pair, :usize, :usize}, end: {:pair, :usize, :usize}]},
    {MDExPure.Attributes, [id: {:option, :string}, classes: {:list, :string}, pairs: {:list, {:pair, :string, :string}}]},
    {MDExPure.GridTableColumn, [alignment: {:enum, [:none, :left, :center, :right]}, width: :usize]}
  ]

  @nodes [
    {MDExPure.Document, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.FrontMatter, [literal: :string, sourcepos: :sourcepos]},
    {MDExPure.BlockQuote, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.List,
     [
       nodes: :nodes,
       list_type: {:enum, [:bullet, :ordered]},
       marker_offset: :usize,
       padding: :usize,
       start: :usize,
       delimiter: {:enum, [:period, :paren]},
       bullet_char: :string,
       tight: :bool,
       is_task_list: :bool,
       sourcepos: :sourcepos
     ]},
    {MDExPure.ListItem,
     [
       nodes: :nodes,
       list_type: {:enum, [:bullet, :ordered]},
       marker_offset: :usize,
       padding: :usize,
       start: :usize,
       delimiter: {:enum, [:period, :paren]},
       bullet_char: :string,
       tight: :bool,
       is_task_list: :bool,
       sourcepos: :sourcepos
     ]},
    {MDExPure.DescriptionList, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.DescriptionItem, [nodes: :nodes, marker_offset: :usize, padding: :usize, tight: :bool, sourcepos: :sourcepos]},
    {MDExPure.DescriptionTerm, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.DescriptionDetails, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.CodeBlock,
     [
       nodes: :nodes,
       fenced: :bool,
       fence_char: :string,
       fence_length: :usize,
       fence_offset: :usize,
       info: :string,
       literal: :string,
       closed: :bool,
       attrs: {:option, :attributes},
       sourcepos: :sourcepos
     ]},
    {MDExPure.HtmlBlock, [nodes: :nodes, block_type: :u8, literal: :string, sourcepos: :sourcepos]},
    {MDExPure.Paragraph, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.Heading, [nodes: :nodes, level: :heading_level, setext: :bool, closed: :bool, attrs: {:option, :attributes}, sourcepos: :sourcepos]},
    {MDExPure.ThematicBreak, [sourcepos: :sourcepos]},
    {MDExPure.FootnoteDefinition, [nodes: :nodes, name: :string, total_references: :u32, sourcepos: :sourcepos]},
    {MDExPure.FootnoteReference, [name: :string, ref_num: :u32, ix: :u32, texts: {:list, {:pair, :string, :usize}}, sourcepos: :sourcepos]},
    {MDExPure.Table,
     [
       nodes: :nodes,
       alignments: {:list, {:enum, [:none, :left, :center, :right]}},
       num_columns: :usize,
       num_rows: :usize,
       num_nonempty_cells: :usize,
       sourcepos: :sourcepos
     ]},
    {MDExPure.TableRow, [nodes: :nodes, header: :bool, sourcepos: :sourcepos]},
    {MDExPure.TableCell, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.GridTable, [nodes: :nodes, columns: {:list, :grid_table_column}, sourcepos: :sourcepos]},
    {MDExPure.GridTableRow, [nodes: :nodes, section: {:enum, [:head, :body, :foot]}, sourcepos: :sourcepos]},
    {MDExPure.GridTableCell, [nodes: :nodes, column: :usize, colspan: :usize, rowspan: :usize, sourcepos: :sourcepos]},
    {MDExPure.Text, [literal: :string, sourcepos: :sourcepos]},
    {MDExPure.TaskItem, [nodes: :nodes, checked: :bool, marker: :string, sourcepos: :sourcepos]},
    {MDExPure.SoftBreak, [sourcepos: :sourcepos]},
    {MDExPure.LineBreak, [sourcepos: :sourcepos]},
    {MDExPure.Code, [num_backticks: :usize, literal: :string, attrs: {:option, :attributes}, sourcepos: :sourcepos]},
    {MDExPure.HtmlInline, [literal: :string, sourcepos: :sourcepos]},
    {MDExPure.HeexBlock, [nodes: :nodes, literal: :string, node: :string, sourcepos: :sourcepos]},
    {MDExPure.HeexInline, [literal: :string, sourcepos: :sourcepos]},
    {MDExPure.Raw, [literal: :string, sourcepos: :sourcepos]},
    {MDExPure.Emph, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.Strong, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.Strikethrough, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.Highlight, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.Insert, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.Superscript, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.Link, [nodes: :nodes, url: :string, title: :string, attrs: {:option, :attributes}, sourcepos: :sourcepos]},
    {MDExPure.Image, [nodes: :nodes, url: :string, title: :string, attrs: {:option, :attributes}, sourcepos: :sourcepos]},
    {MDExPure.ShortCode, [code: :string, emoji: :string, sourcepos: :sourcepos]},
    {MDExPure.Math, [dollar_math: :bool, display_math: :bool, literal: :string, sourcepos: :sourcepos]},
    {MDExPure.MathBlock, [fence_offset: :usize, literal: :string, closed: :bool, sourcepos: :sourcepos]},
    {MDExPure.MultilineBlockQuote, [nodes: :nodes, fence_length: :usize, fence_offset: :usize, sourcepos: :sourcepos]},
    {MDExPure.Escaped, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.WikiLink, [nodes: :nodes, url: :string, embed: :bool, sourcepos: :sourcepos]},
    {MDExPure.Underline, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.Subscript, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.SpoileredText, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.Subtext, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.EscapedTag, [nodes: :nodes, literal: :string, sourcepos: :sourcepos]},
    {MDExPure.Alert,
     [
       nodes: :nodes,
       alert_type: {:enum, [:note, :tip, :important, :warning, :caution]},
       title: {:option, :string},
       multiline: :bool,
       fence_length: :usize,
       fence_offset: :usize,
       sourcepos: :sourcepos
     ]},
    {MDExPure.CommentInline, [literal: :string, sourcepos: :sourcepos]},
    {MDExPure.MultilineComment, [literal: :string, closed: :bool, sourcepos: :sourcepos]},
    {MDExPure.Callout,
     [nodes: :nodes, callout_type: :string, metadata: {:option, :string}, fold: {:enum, [:none, :expanded, :collapsed]}, sourcepos: :sourcepos]},
    {MDExPure.CalloutTitle, [nodes: :nodes, sourcepos: :sourcepos]},
    {MDExPure.BlockId, [name: :string, sourcepos: :sourcepos]},
    {MDExPure.LinkReferenceDefinition, [label: :string, url: :string, title: :string, sourcepos: :sourcepos]},
    {MDExPure.BlockDirective, [nodes: :nodes, info: :string, fence_length: :usize, fence_offset: :usize, sourcepos: :sourcepos]}
  ]

  @max_usize 18_446_744_073_709_551_615
  @max_u32 4_294_967_295

  @doc """
  `:ok` when mdex_native reads `document`, and `{:error, %MDExPure.InvalidInputError{reason: :invalid_document}}`
  when it does not.
  """
  @spec check(MDExPure.Document.t()) :: :ok | {:error, MDExPure.InvalidInputError.t()}
  def check(document) do
    if valid?([document]), do: :ok, else: {:error, %MDExPure.InvalidInputError{reason: :invalid_document}}
  end

  @spec valid?([value()]) :: boolean()
  defp valid?([]), do: true

  defp valid?([node | rest]) do
    case children(node) do
      {:ok, children} -> node?(node) and valid?(prepend(children, rest))
      :error -> false
    end
  end

  @spec children(value()) :: {:ok, [value()]} | :error
  defp children(%{nodes: nodes}), do: if(proper_list?(nodes), do: {:ok, nodes}, else: :error)
  defp children(_node), do: {:ok, []}

  @spec prepend([value()], [value()]) :: [value()]
  defp prepend([], rest), do: rest
  defp prepend(children, rest), do: children ++ rest

  @spec proper_list?(value()) :: boolean()
  defp proper_list?([_head | tail]), do: proper_list?(tail)
  defp proper_list?(tail), do: tail == []

  @spec node?(value()) :: boolean()
  for {module, fields} <- @nodes do
    defp node?(%{__struct__: unquote(module)} = node), do: fields?(node, unquote(Macro.escape(fields)))
  end

  defp node?(_node), do: false

  @spec part?(value(), module()) :: boolean()
  for {module, fields} <- @parts do
    defp part?(%{__struct__: unquote(module)} = part, unquote(module)), do: fields?(part, unquote(Macro.escape(fields)))
  end

  defp part?(_part, _module), do: false

  @spec fields?(map(), [{atom(), kind()}]) :: boolean()
  defp fields?(_map, []), do: true

  defp fields?(map, [{field, kind} | rest]) do
    case map do
      %{^field => value} -> kind?(value, kind) and fields?(map, rest)
      _missing -> false
    end
  end

  @spec kind?(value(), kind()) :: boolean()
  defp kind?(_children, :nodes), do: true
  defp kind?(value, :sourcepos), do: part?(value, MDExPure.Sourcepos)
  defp kind?(value, :attributes), do: part?(value, MDExPure.Attributes)
  defp kind?(value, :grid_table_column), do: part?(value, MDExPure.GridTableColumn)
  defp kind?(value, :string), do: is_binary(value) and String.valid?(value)
  defp kind?(value, :usize), do: is_integer(value) and value >= 0 and value <= @max_usize
  defp kind?(value, :u32), do: is_integer(value) and value >= 0 and value <= @max_u32
  defp kind?(value, :u8), do: is_integer(value) and value >= 0 and value <= @max_u32
  defp kind?(value, :heading_level), do: is_integer(value) and value >= 1 and value <= 6
  defp kind?(value, :bool), do: is_boolean(value)
  defp kind?(nil, {:option, _kind}), do: true
  defp kind?(value, {:option, kind}), do: kind?(value, kind)
  defp kind?(value, {:list, kind}), do: items?(value, kind)
  defp kind?({first, second}, {:pair, first_kind, second_kind}), do: kind?(first, first_kind) and kind?(second, second_kind)
  defp kind?(_value, {:pair, _first_kind, _second_kind}), do: false
  defp kind?(value, {:enum, atoms}), do: is_atom(value) and value in atoms

  @spec items?(value(), kind()) :: boolean()
  defp items?([], _kind), do: true
  defp items?([item | rest], kind), do: kind?(item, kind) and items?(rest, kind)
  defp items?(_tail, _kind), do: false
end
