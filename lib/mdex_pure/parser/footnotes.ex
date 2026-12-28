defmodule MDExPure.Parser.Footnotes do
  @moduledoc false

  alias MDEx.{FootnoteDefinition, FootnoteReference}
  alias MDExPure.Strings

  @typedoc "The normalized names of the footnote definitions of a document."
  @type labels :: MapSet.t(label())

  @typedoc "The name of a footnote as `MDExPure.Strings.normalize_label/1` returns it."
  @type label :: binary()

  @typep block :: %{required(:type) => atom(), required(:children) => [block()], optional(atom()) => term()}

  @typep definitions :: %{
           optional(label()) => %{node: FootnoteDefinition.t(), ix: pos_integer() | nil, total_references: non_neg_integer(), name: binary()}
         }

  @typep numbered :: MDExPure.ast_node() | {:definition, label()} | {:duplicate, FootnoteDefinition.t()}

  @typep state :: %{
           definitions: definitions(),
           order: [label()],
           count: non_neg_integer(),
           pending: :queue.queue(label()),
           walked: %{optional(label()) => [numbered()]}
         }

  @doc """
  comrak's `define_footnote_labels`: the normalized name of every footnote definition under `blocks`.
  """
  @spec labels([block()]) :: labels()
  def labels(blocks), do: labels(blocks, MapSet.new())

  @spec labels([block()], labels()) :: labels()
  defp labels(blocks, labels) do
    Enum.reduce(blocks, labels, fn
      %{type: :footnote_definition, name: name, children: children}, labels -> labels(children, MapSet.put(labels, Strings.normalize_label(name)))
      %{children: children}, labels -> labels(children, labels)
    end)
  end

  @doc """
  The name an inline footnote has until `append_inline/3` names it. No label has a `]`.
  """
  @spec inline_name(pos_integer()) :: binary()
  def inline_name(order), do: "]" <> Integer.to_string(order)

  @doc """
  comrak's `FootnoteDefs::take`: appends the definitions of the inline
  footnotes and names them in the order they were opened, skipping `labels`.
  """
  @spec append_inline(MDExPure.Document.t(), [{order :: pos_integer(), FootnoteDefinition.t()}], labels()) :: MDExPure.Document.t()
  def append_inline(document, [], _labels), do: document

  def append_inline(%MDExPure.Document{nodes: nodes} = document, definitions, labels) do
    {orders, definitions} = definitions |> List.keysort(0) |> Enum.unzip()
    names = Stream.iterate(1, &(&1 + 1)) |> Stream.map(&"__inline_#{&1}") |> Stream.reject(&MapSet.member?(labels, Strings.normalize_label(&1)))
    %{document | nodes: rename(nodes ++ definitions, orders |> Enum.map(&inline_name/1) |> Enum.zip(names) |> Map.new())}
  end

  @spec rename([MDExPure.ast_node()], %{binary() => binary()}) :: [MDExPure.ast_node()]
  defp rename(nodes, names) do
    Enum.map(nodes, fn node ->
      node =
        case node do
          %kind{name: name} when kind in [FootnoteReference, FootnoteDefinition] -> %{node | name: Map.get(names, name, name)}
          _ -> node
        end

      case node do
        %{nodes: nodes} -> %{node | nodes: rename(nodes, names)}
        _ -> node
      end
    end)
  end

  @doc """
  comrak's `process_footnotes`: numbers the references in the order their
  definitions are first referenced and, unless `leave` is set, moves the
  referenced definitions to the end of the document in that order and drops
  the other ones.
  """
  @spec process(MDExPure.Document.t(), boolean()) :: MDExPure.Document.t()
  def process(%MDExPure.Document{nodes: nodes} = document, leave) do
    {definitions, in_document_order} = collect(nodes, {%{}, []})
    state = %{definitions: definitions, order: [], count: 0, pending: :queue.new(), walked: %{}}
    {nodes, state} = number(nodes, state)
    state = walk_definitions(state, Enum.reverse(in_document_order), leave)

    if leave do
      %{document | nodes: resolve(nodes, state, true)}
    else
      moved = for label <- Enum.reverse(state.order), do: definition(label, state, false)
      %{document | nodes: resolve(nodes, state, false) ++ moved}
    end
  end

  @spec collect([MDExPure.ast_node()], {definitions(), [label()]}) :: {definitions(), in_reverse_document_order :: [label()]}
  defp collect(nodes, acc) do
    Enum.reduce(nodes, acc, fn
      %FootnoteDefinition{name: name, nodes: nodes} = node, {definitions, order} ->
        label = Strings.normalize_label(name)

        acc =
          if is_map_key(definitions, label),
            do: {definitions, order},
            else:
              {Map.put(definitions, label, %{node: node, ix: nil, total_references: 0, name: Strings.normalize_label(name, :preserve)}),
               [label | order]}

        collect(nodes, acc)

      %{nodes: nodes}, acc ->
        collect(nodes, acc)

      _leaf, acc ->
        acc
    end)
  end

  @spec walk_definitions(state(), [label()], boolean()) :: state()
  defp walk_definitions(state, in_document_order, leave) do
    case :queue.out(state.pending) do
      {{:value, label}, pending} ->
        walk_definitions(walk_definition(%{state | pending: pending}, label), in_document_order, leave)

      {:empty, _pending} ->
        case leave && Enum.drop_while(in_document_order, &is_map_key(state.walked, &1)) do
          [label | in_document_order] -> walk_definitions(walk_definition(state, label), in_document_order, leave)
          _ -> state
        end
    end
  end

  @spec walk_definition(state(), label()) :: state()
  defp walk_definition(state, label) do
    state = put_in(state.walked[label], [])
    {nodes, state} = number(state.definitions[label].node.nodes, state)
    put_in(state.walked[label], nodes)
  end

  @spec number([MDExPure.ast_node()], state()) :: {[numbered()], state()}
  defp number(nodes, state), do: Enum.map_reduce(nodes, state, &number_node/2)

  @spec number_node(MDExPure.ast_node(), state()) :: {numbered(), state()}
  defp number_node(%FootnoteDefinition{name: name, sourcepos: sourcepos} = node, state) do
    label = Strings.normalize_label(name)

    case state.definitions do
      %{^label => %{node: %{sourcepos: ^sourcepos}}} -> {{:definition, label}, state}
      _ -> {{:duplicate, node}, state}
    end
  end

  defp number_node(%FootnoteReference{name: name} = node, state) do
    label = Strings.normalize_label(name)
    definition = Map.fetch!(state.definitions, label)

    {ix, state} =
      case definition.ix do
        nil -> {state.count + 1, %{state | order: [label | state.order], count: state.count + 1, pending: :queue.in(label, state.pending)}}
        ix -> {ix, state}
      end

    total_references = definition.total_references + 1
    state = put_in(state.definitions[label], %{definition | ix: ix, total_references: total_references})
    {%{node | ix: ix, ref_num: total_references, name: definition.name}, state}
  end

  defp number_node(%{nodes: nodes} = node, state) do
    {nodes, state} = number(nodes, state)
    {%{node | nodes: nodes}, state}
  end

  defp number_node(node, state), do: {node, state}

  @spec resolve([numbered()], state(), boolean()) :: [MDExPure.ast_node()]
  defp resolve(nodes, state, leave) do
    Enum.flat_map(nodes, fn
      {:definition, label} ->
        if leave, do: [definition(label, state, true)], else: []

      {:duplicate, node} ->
        if leave, do: [%{node | nodes: resolve_unwalked(node.nodes, state)}], else: []

      %MDEx.CalloutTitle{nodes: nodes} = title ->
        case resolve(nodes, state, leave) do
          [] -> []
          nodes -> [%{title | nodes: nodes}]
        end

      %{nodes: nodes} = node ->
        [%{node | nodes: resolve(nodes, state, leave)}]

      node ->
        [node]
    end)
  end

  @spec resolve_unwalked([MDExPure.ast_node()], state()) :: [MDExPure.ast_node()]
  defp resolve_unwalked(nodes, state) do
    Enum.map(nodes, fn
      %FootnoteDefinition{} = node ->
        case number_node(node, state) do
          {{:definition, label}, _state} -> definition(label, state, true)
          {{:duplicate, node}, _state} -> %{node | nodes: resolve_unwalked(node.nodes, state)}
        end

      %{nodes: nodes} = node ->
        %{node | nodes: resolve_unwalked(nodes, state)}

      node ->
        node
    end)
  end

  @spec definition(label(), state(), boolean()) :: FootnoteDefinition.t()
  defp definition(label, state, leave) do
    %{node: node, ix: ix, name: name, total_references: total_references} = Map.fetch!(state.definitions, label)
    nodes = resolve(Map.get(state.walked, label, node.nodes), state, leave)

    if ix,
      do: %{node | nodes: nodes, name: name, total_references: total_references},
      else: %{node | nodes: nodes}
  end
end
