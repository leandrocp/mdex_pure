defmodule MDExPure.CommonMark.Tree do
  @moduledoc false

  @escaped_tags ["|", "~", "~~", "==", "++"]

  @blocks [
    MDExPure.Document,
    MDExPure.FrontMatter,
    MDExPure.BlockQuote,
    MDExPure.FootnoteDefinition,
    MDExPure.List,
    MDExPure.DescriptionList,
    MDExPure.DescriptionItem,
    MDExPure.DescriptionTerm,
    MDExPure.DescriptionDetails,
    MDExPure.ListItem,
    MDExPure.CodeBlock,
    MDExPure.HtmlBlock,
    MDExPure.MathBlock,
    MDExPure.Paragraph,
    MDExPure.Heading,
    MDExPure.ThematicBreak,
    MDExPure.LinkReferenceDefinition,
    MDExPure.Table,
    MDExPure.TableRow,
    MDExPure.TableCell,
    MDExPure.TaskItem,
    MDExPure.MultilineBlockQuote,
    MDExPure.MultilineComment,
    MDExPure.Alert,
    MDExPure.Callout,
    MDExPure.CalloutTitle,
    MDExPure.Subtext,
    MDExPure.BlockDirective,
    MDExPure.GridTable,
    MDExPure.GridTableRow,
    MDExPure.GridTableCell,
    MDExPure.HeexBlock
  ]

  @typedoc "A node of the tree, by its position in document order, the root being 0."
  @type id :: non_neg_integer()

  @typedoc """
  A document indexed by node: the node of every id with its children left out
  of reach, its parent, its children, its position among its siblings, and the
  last id among its descendants, so the descendants of a node are the ids from
  it to that one.
  """
  @type t :: %{
          values: tuple(),
          parents: tuple(),
          children: tuple(),
          positions: tuple(),
          lasts: tuple()
        }

  @spec new(MDExPure.ast_node()) :: t()
  def new(root) do
    {count, entries} = index(root, nil, 0, 0, [])
    entries = Map.new(entries)
    table = fn field -> 0..(count - 1)//1 |> Enum.map(&elem(Map.fetch!(entries, &1), field)) |> List.to_tuple() end
    %{values: table.(0), parents: table.(1), children: table.(2), positions: table.(3), lasts: table.(4)}
  end

  @spec index(MDExPure.ast_node(), id() | nil, non_neg_integer(), id(), [{id(), tuple()}]) :: {id(), [{id(), tuple()}]}
  defp index(node, parent, position, id, entries) do
    {next, ids, entries} =
      node
      |> Map.get(:nodes, [])
      |> Enum.with_index()
      |> Enum.reduce({id + 1, [], entries}, fn {child, child_position}, {next, ids, entries} ->
        {after_child, entries} = index(child, id, child_position, next, entries)
        {after_child, [next | ids], entries}
      end)

    entry = {normalize(node), parent, ids |> Enum.reverse() |> List.to_tuple(), position, next - 1}
    {next, [{id, entry} | entries]}
  end

  @spec normalize(MDExPure.ast_node()) :: MDExPure.ast_node()
  defp normalize(%MDExPure.EscapedTag{literal: literal}) when literal not in @escaped_tags, do: %MDExPure.Text{literal: literal}

  defp normalize(%MDExPure.LinkReferenceDefinition{label: label} = node),
    do: %{node | label: MDExPure.Strings.normalize_label(label, :preserve)}

  defp normalize(%MDExPure.HtmlBlock{block_type: type} = node) when type > 255, do: normalize(%{node | block_type: Bitwise.band(type, 255)})
  defp normalize(%MDExPure.Link{title: nil} = node), do: normalize(%{node | title: ""})
  defp normalize(%MDExPure.Image{title: nil} = node), do: normalize(%{node | title: ""})

  defp normalize(%{attrs: %MDExPure.Attributes{pairs: pairs} = attrs} = node),
    do: Map.put(%{node | attrs: %{attrs | pairs: Enum.filter(pairs, fn {key, _value} -> attribute_name?(key) end)}}, :nodes, [])

  defp normalize(%{nodes: _} = node), do: %{node | nodes: []}
  defp normalize(node), do: node

  @spec attribute_name?(binary()) :: boolean()
  defp attribute_name?(<<first, rest::binary>>) when first in ?a..?z or first in ?A..?Z or first in [?_, ?:], do: attribute_rest?(rest)
  defp attribute_name?(_name), do: false

  @spec attribute_rest?(binary()) :: boolean()
  defp attribute_rest?(<<byte, rest::binary>>) when byte in ?a..?z or byte in ?A..?Z or byte in ?0..?9 or byte in [?-, ?_, ?:, ?.],
    do: attribute_rest?(rest)

  defp attribute_rest?(rest), do: rest == <<>>

  @spec value(t(), id()) :: MDExPure.ast_node()
  def value(tree, id), do: elem(tree.values, id)

  @spec kind(t(), id()) :: module()
  def kind(tree, id), do: elem(tree.values, id).__struct__

  @spec is?(t(), id() | nil, module() | [module()]) :: boolean()
  def is?(_tree, nil, _kinds), do: false
  def is?(tree, id, kinds) when is_list(kinds), do: kind(tree, id) in kinds
  def is?(tree, id, kind), do: kind(tree, id) == kind

  @spec block?(t(), id()) :: boolean()
  def block?(tree, id), do: kind(tree, id) in @blocks

  @spec parent(t(), id()) :: id() | nil
  def parent(tree, id), do: elem(tree.parents, id)

  @spec children(t(), id()) :: [id()]
  def children(tree, id), do: Tuple.to_list(elem(tree.children, id))

  @spec reverse_children(t(), id()) :: [id()]
  def reverse_children(tree, id), do: tree |> children(id) |> :lists.reverse()

  @spec first_child(t(), id()) :: id() | nil
  def first_child(tree, id) do
    case elem(tree.children, id) do
      {} -> nil
      kids -> elem(kids, 0)
    end
  end

  @spec last_child(t(), id()) :: id() | nil
  def last_child(tree, id) do
    case elem(tree.children, id) do
      {} -> nil
      kids -> elem(kids, tuple_size(kids) - 1)
    end
  end

  @spec next_sibling(t(), id()) :: id() | nil
  def next_sibling(tree, id) do
    case parent(tree, id) do
      nil ->
        nil

      parent ->
        kids = elem(tree.children, parent)
        position = elem(tree.positions, id) + 1
        if position < tuple_size(kids), do: elem(kids, position)
    end
  end

  @spec previous_sibling(t(), id()) :: id() | nil
  def previous_sibling(tree, id) do
    case parent(tree, id) do
      nil ->
        nil

      parent ->
        position = elem(tree.positions, id)
        if position > 0, do: elem(elem(tree.children, parent), position - 1)
    end
  end

  @doc """
  The nearest sibling of `id` in `direction` for which `fun` is true, walking
  one sibling at a time, as comrak's lazy `following_siblings().skip(1)` and
  `preceding_siblings().skip(1)` do.
  """
  @spec find_sibling(t(), id(), :next | :previous, (id() -> boolean())) :: id() | nil
  def find_sibling(tree, id, direction, fun) do
    case parent(tree, id) do
      nil ->
        nil

      parent ->
        position = elem(tree.positions, id)
        find_at(elem(tree.children, parent), if(direction == :next, do: position + 1, else: position - 1), step(direction), fun)
    end
  end

  @doc """
  The first child of `id` for which `fun` is true, from the first child with
  `:next` and from the last with `:previous`.
  """
  @spec find_child(t(), id(), :next | :previous, (id() -> boolean())) :: id() | nil
  def find_child(tree, id, direction, fun) do
    kids = elem(tree.children, id)
    find_at(kids, if(direction == :next, do: 0, else: tuple_size(kids) - 1), step(direction), fun)
  end

  @spec step(:next | :previous) :: 1 | -1
  defp step(:next), do: 1
  defp step(:previous), do: -1

  @spec find_at(tuple(), integer(), 1 | -1, (id() -> boolean())) :: id() | nil
  defp find_at(kids, position, _step, _fun) when position < 0 or position >= tuple_size(kids), do: nil

  defp find_at(kids, position, step, fun) do
    id = elem(kids, position)
    if fun.(id), do: id, else: find_at(kids, position + step, step, fun)
  end

  @spec last_descendant(t(), id()) :: id()
  def last_descendant(tree, id), do: elem(tree.lasts, id)

  @spec descendants(t(), id()) :: Range.t()
  def descendants(tree, id), do: id..elem(tree.lasts, id)//1

  @spec ancestors(t(), id()) :: [id()]
  def ancestors(_tree, nil), do: []
  def ancestors(tree, id), do: [id | ancestors(tree, parent(tree, id))]

  @spec collect_text(t(), id()) :: binary()
  def collect_text(tree, id), do: tree |> collect(id, []) |> :lists.reverse() |> IO.iodata_to_binary()

  @spec collect(t(), id(), iodata()) :: iodata()
  defp collect(tree, id, acc) do
    case value(tree, id) do
      %MDExPure.Text{literal: literal} ->
        [literal | acc]

      %MDExPure.Code{literal: literal} ->
        [literal | acc]

      %{__struct__: kind} when kind in [MDExPure.LineBreak, MDExPure.SoftBreak] ->
        [" " | acc]

      %MDExPure.Math{literal: literal} ->
        [literal | acc]

      %MDExPure.MathBlock{literal: literal} ->
        [literal | acc]

      %MDExPure.EscapedTag{literal: literal} ->
        acc = Enum.reduce(children(tree, id), [literal | acc], &collect(tree, &1, &2))
        [literal | acc]

      _node ->
        Enum.reduce(children(tree, id), acc, &collect(tree, &1, &2))
    end
  end
end
