defmodule MDExPure.ShapeCheck do
  @moduledoc """
  Whether comrak's formatter for one format can render a document whose nodes mdex_native reads: a port of
  mdex_native's `shape.rs`, which makes the render return `MDEx.DecodeError` where the formatter would stop on
  a node it finds outside the parent it needs.

  HTML needs a `MDEx.TableCell` in a `MDEx.TableRow` of a `MDEx.Table`, and a `MDEx.GridTableCell` in a
  `MDEx.GridTableRow` of a `MDEx.GridTable`. It does not look inside a `MDEx.Image`,
  `MDEx.LinkReferenceDefinition`, `MDEx.CommentInline`, `MDEx.MultilineComment` or `MDEx.BlockId`, whose
  children the formatter does not render. XML needs a grandparent for every `MDEx.TableCell`. CommonMark needs a
  `MDEx.ListItem` in a `MDEx.List`, a `MDEx.DescriptionDetails`, and a `MDEx.DescriptionItem` that holds a
  `MDEx.DescriptionTerm`, in a `MDEx.DescriptionList`, the table nodes in their table when the `:table` or
  `:grid_table` extension is on, and it does not look inside a `MDEx.Escaped`, or a `MDEx.WikiLink` when a
  wikilinks extension is on.
  """

  @typedoc "The format a document renders to."
  @type format :: :html | :xml | :commonmark

  @typedoc "A node with its ancestors, nearest first, and whether a sibling follows it."
  @type entry :: {MDEx.Parser.md_node() | MDExPure.Document.t(), [MDEx.Parser.md_node() | MDExPure.Document.t()], boolean()}

  @html_opaque [MDEx.Image, MDEx.LinkReferenceDefinition, MDEx.CommentInline, MDEx.MultilineComment, MDEx.BlockId]

  @doc "Returns `:ok` when the formatter for `format` renders `document`, else `:invalid`."
  @spec check(MDExPure.Document.t(), format(), MDExPure.Options.t()) :: :ok | :invalid
  def check(document, format, options) do
    if walk([{document, [], false}], format, options.extension), do: :ok, else: :invalid
  end

  @spec walk([entry()], format(), MDExPure.Options.extension()) :: boolean()
  defp walk([], _format, _extension), do: true

  defp walk([{node, ancestors, next?} | rest], format, extension) do
    if renderable?(format, node, ancestors, next?, extension) do
      walk(children(format, node, ancestors, extension) ++ rest, format, extension)
    else
      false
    end
  end

  @spec children(
          format(),
          MDEx.Parser.md_node() | MDExPure.Document.t(),
          [MDEx.Parser.md_node() | MDExPure.Document.t()],
          MDExPure.Options.extension()
        ) ::
          [entry()]
  defp children(format, node, ancestors, extension) do
    if opaque?(format, node, extension) do
      []
    else
      nodes = Map.get(node, :nodes, [])
      count = length(nodes)
      nodes |> Enum.with_index(1) |> Enum.map(fn {child, index} -> {child, [node | ancestors], index < count} end)
    end
  end

  @spec opaque?(format(), MDEx.Parser.md_node() | MDExPure.Document.t(), MDExPure.Options.extension()) :: boolean()
  defp opaque?(:html, %{__struct__: module}, _extension), do: module in @html_opaque
  defp opaque?(:commonmark, %MDEx.Escaped{}, _extension), do: true
  defp opaque?(:commonmark, %MDEx.WikiLink{}, extension), do: extension.wikilinks_title_before_pipe or extension.wikilinks_title_after_pipe
  defp opaque?(_format, _node, _extension), do: false

  @spec renderable?(
          format(),
          MDEx.Parser.md_node() | MDExPure.Document.t(),
          [MDEx.Parser.md_node() | MDExPure.Document.t()],
          boolean(),
          MDExPure.Options.extension()
        ) :: boolean()
  defp renderable?(:html, %MDEx.TableCell{}, ancestors, _next?, _extension), do: match?([%MDEx.TableRow{}, %MDEx.Table{} | _], ancestors)
  defp renderable?(:html, %MDEx.GridTableCell{}, ancestors, _next?, _extension), do: match?([%MDEx.GridTableRow{}, %MDEx.GridTable{} | _], ancestors)
  defp renderable?(:xml, %MDEx.TableCell{}, ancestors, _next?, _extension), do: match?([_, _ | _], ancestors)
  defp renderable?(:commonmark, %MDEx.ListItem{}, ancestors, _next?, _extension), do: match?([%MDEx.List{} | _], ancestors)

  defp renderable?(:commonmark, %MDEx.DescriptionDetails{}, ancestors, _next?, extension),
    do: in_description_list?(ancestors, extension.grid_table)

  defp renderable?(:commonmark, %MDEx.DescriptionItem{nodes: nodes}, ancestors, _next?, extension),
    do: not Enum.any?(nodes, &match?(%MDEx.DescriptionTerm{}, &1)) or in_description_list?(ancestors, extension.grid_table)

  defp renderable?(:commonmark, %MDEx.TableCell{}, ancestors, next?, %{table: true}) do
    case ancestors do
      [%MDEx.TableRow{header: true}, %MDEx.Table{} | _] -> true
      [%MDEx.TableRow{header: true} | _] -> next?
      [%MDEx.TableRow{} | _] -> true
      _ancestors -> false
    end
  end

  defp renderable?(:commonmark, %MDEx.GridTable{nodes: rows, columns: columns}, _ancestors, _next?, %{grid_table: true}) do
    Enum.all?(rows, &match?(%MDEx.GridTableRow{}, &1)) and Enum.all?(rows, fn row -> Enum.all?(row.nodes, &match?(%MDEx.GridTableCell{}, &1)) end) and
      grid_fits?(rows, columns)
  end

  defp renderable?(:commonmark, %MDEx.GridTableRow{}, ancestors, _next?, %{grid_table: true}), do: match?([%MDEx.GridTable{} | _], ancestors)
  defp renderable?(_format, _node, _ancestors, _next?, _extension), do: true

  @spec grid_fits?([MDEx.GridTableRow.t()], [MDEx.GridTableColumn.t()]) :: boolean()
  defp grid_fits?(rows, columns) do
    width = length(columns)
    height = length(rows)
    edges = for {row, top} <- Enum.with_index(rows), cell <- row.nodes, do: {top, top + cell.rowspan, cell.column + cell.colspan, cell}
    line = rows |> alignment_rows() |> Enum.min(fn -> 0 end)

    Enum.all?(edges, fn {_top, bottom, right, cell} -> cell.colspan >= 1 and cell.rowspan >= 1 and right <= width and bottom <= height end) and
      case for {top, bottom, right, _cell} <- edges, top == line or bottom == line, do: right do
        [] -> true
        rights -> Enum.max(rights) >= width or Enum.at(columns, Enum.max(rights)).alignment == :none
      end
  end

  @spec alignment_rows([MDEx.GridTableRow.t()]) :: [non_neg_integer()]
  defp alignment_rows(rows) do
    sections = Enum.map(rows, & &1.section)
    last_head = sections |> Enum.reverse() |> Enum.find_index(&(&1 == :head))
    first_foot = Enum.find_index(sections, &(&1 == :foot))
    Enum.reject([last_head && length(sections) - last_head, first_foot], &is_nil/1)
  end

  @spec in_description_list?([MDEx.Parser.md_node() | MDExPure.Document.t()], boolean()) :: boolean()
  defp in_description_list?([%MDEx.DescriptionList{} | _], _grid_table), do: true
  defp in_description_list?([%MDEx.GridTableCell{}, %MDEx.GridTableRow{}, %MDEx.GridTable{} | _], true), do: false
  defp in_description_list?([_node | rest], grid_table), do: in_description_list?(rest, grid_table)
  defp in_description_list?([], _grid_table), do: false
end
