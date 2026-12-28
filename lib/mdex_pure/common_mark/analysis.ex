defmodule MDExPure.CommonMark.Analysis do
  @moduledoc false

  import MDExPure.Strings, only: [ispunct: 1]

  alias MDExPure.CommonMark.Tree
  alias MDExPure.Strings

  @span_openers ["<", "`", "$", "%"]
  @span_closers [">", "`", "$", "%"]
  @thematic_break_length 3

  @emphasis [
    MDEx.Emph,
    MDEx.Strong,
    MDEx.Strikethrough,
    MDEx.Highlight,
    MDEx.Insert,
    MDEx.Superscript,
    MDEx.Subscript,
    MDEx.SpoileredText,
    MDEx.Underline
  ]

  @typedoc "The comrak options."
  @type options :: MDEx.Options.t()

  @typedoc "For each of `<`, `` ` ``, `$` and `%`, the folded names of the footnote references a later inline may close a span of that kind over."
  @type spans :: {MapSet.t(binary()), MapSet.t(binary()), MapSet.t(binary()), MapSet.t(binary())}

  @typedoc """
  What comrak's `Blanks` knows of a document: which inline containers write
  nothing (`false`) or only line breaks (`true`), the line breaks that lead or
  trail their block, and the footnote definitions and block directives of
  which only the children are written.
  """
  @type blanks :: %{
          comments: boolean(),
          empty_links: boolean(),
          unwrapped: MapSet.t(Tree.id()),
          containers: %{optional(Tree.id()) => boolean()},
          leading: MapSet.t(Tree.id()),
          trailing: MapSet.t(Tree.id())
        }

  @typedoc "comrak's `Analysis` of a document, made once before it is written."
  @type t :: %{
          footnote_labels: MapSet.t(binary()),
          footnote_references: MapSet.t(binary()),
          footnote_spans: spans(),
          directive_fences: %{optional(Tree.id()) => pos_integer()},
          blanks: blanks(),
          links_holding_links: MapSet.t(Tree.id()),
          rebulleted_lists: MapSet.t(Tree.id()),
          encoded_autolinks: %{optional(Tree.id()) => binary()}
        }

  @spec new(Tree.t(), options()) :: t()
  def new(tree, options) do
    extension = options.extension
    {links_holding_links, encoded_autolinks} = links_holding_links(tree, extension)
    footnote_spans = if extension.footnotes, do: spanned_footnote_names(tree), else: empty_spans()
    footnote_references = if options.parse.leave_footnote_definitions, do: referenced_footnote_names(tree), else: MapSet.new()
    unlabelled = unlabelled_footnote_definitions(tree, options, footnote_spans, footnote_references)
    unwrapped = MapSet.union(unlabelled, unwritten_block_directives(tree, options))
    blanks = blanks(tree, extension.ofm_comments, ignores_empty_links?(options), unwrapped)

    %{
      footnote_labels: if(extension.footnotes, do: written_footnote_labels(tree, options, footnote_spans, footnote_references), else: MapSet.new()),
      footnote_references: footnote_references,
      footnote_spans: footnote_spans,
      directive_fences: if(extension.block_directive, do: directive_fences(tree, unwrapped), else: %{}),
      blanks: blanks,
      links_holding_links: links_holding_links,
      rebulleted_lists: rebulleted_lists(tree, options, blanks),
      encoded_autolinks: encoded_autolinks
    }
  end

  @spec ignores_empty_links?(options()) :: boolean()
  def ignores_empty_links?(options), do: options.parse.ignore_empty_links or options.render.ignore_empty_links

  @spec bullet(:dash | :plus | :star) :: ?- | ?+ | ?*
  def bullet(:dash), do: ?-
  def bullet(:plus), do: ?+
  def bullet(:star), do: ?*

  @spec emphasis?(module()) :: boolean()
  def emphasis?(kind), do: kind in @emphasis

  @spec empty_spans() :: spans()
  defp empty_spans, do: {MapSet.new(), MapSet.new(), MapSet.new(), MapSet.new()}

  @spec fold(binary()) :: binary()
  def fold(name), do: Strings.normalize_label(name, :fold)

  @spec unwritten_block_directives(Tree.t(), options()) :: MapSet.t(Tree.id())
  defp unwritten_block_directives(tree, options) do
    for id <- Tree.descendants(tree, 0),
        %MDEx.BlockDirective{info: info} <- [Tree.value(tree, id)],
        not options.extension.block_directive or Strings.blank?(info),
        into: MapSet.new(),
        do: id
  end

  @spec directive_fences(Tree.t(), MapSet.t(Tree.id())) :: %{optional(Tree.id()) => pos_integer()}
  defp directive_fences(tree, unwrapped), do: tree |> fence_run(0, unwrapped, %{}) |> elem(1)

  @spec fence_run(Tree.t(), Tree.id(), MapSet.t(Tree.id()), %{optional(Tree.id()) => pos_integer()}) ::
          {non_neg_integer(), %{optional(Tree.id()) => pos_integer()}}
  defp fence_run(tree, id, unwrapped, fences) do
    {inner, fences} =
      tree
      |> Tree.children(id)
      |> Enum.reduce({0, fences}, fn child, {inner, fences} ->
        {run, fences} = fence_run(tree, child, unwrapped, fences)
        {max(inner, run), fences}
      end)

    case Tree.value(tree, id) do
      %MDEx.BlockDirective{fence_length: fence_length} ->
        if MapSet.member?(unwrapped, id) do
          {inner, fences}
        else
          fence = max(3, fence_length) |> max(inner + 1)
          {fence, Map.put(fences, id, fence)}
        end

      node ->
        {max(inner, literal_colon_run(node)), fences}
    end
  end

  @spec literal_colon_run(MDExPure.ast_node()) :: non_neg_integer()
  defp literal_colon_run(%kind{literal: literal})
       when kind in [
              MDEx.CodeBlock,
              MDEx.HtmlBlock,
              MDEx.MathBlock,
              MDEx.MultilineComment,
              MDEx.HtmlInline,
              MDEx.Raw,
              MDEx.HeexBlock,
              MDEx.HeexInline
            ],
       do: longest_byte_sequence(literal, ?:)

  defp literal_colon_run(_node), do: 0

  @spec longest_byte_sequence(binary(), byte()) :: non_neg_integer()
  def longest_byte_sequence(buffer, byte), do: longest_byte_sequence(buffer, byte, 0, 0)

  @spec longest_byte_sequence(binary(), byte(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp longest_byte_sequence(<<byte, rest::binary>>, byte, longest, current), do: longest_byte_sequence(rest, byte, longest, current + 1)
  defp longest_byte_sequence(<<_other, rest::binary>>, byte, longest, current), do: longest_byte_sequence(rest, byte, max(longest, current), 0)
  defp longest_byte_sequence(<<>>, _byte, longest, current), do: max(longest, current)

  @spec spanned_footnote_names(Tree.t()) :: spans()
  defp spanned_footnote_names(tree) do
    {spanned, _pending} =
      Enum.reduce(Tree.descendants(tree, 0), {empty_spans(), {[], [], [], []}}, fn id, {spanned, pending} ->
        spanned_step(tree, id, spanned, pending)
      end)

    spanned
  end

  @spec spanned_step(Tree.t(), Tree.id(), spans(), {[binary()], [binary()], [binary()], [binary()]}) ::
          {spans(), {[binary()], [binary()], [binary()], [binary()]}}
  defp spanned_step(tree, id, spanned, pending) do
    node = Tree.value(tree, id)

    closers =
      cond do
        Tree.block?(tree, id) -> :block
        match?(%MDEx.Text{}, node) -> Enum.map(@span_closers, &String.contains?(node.literal, &1))
        match?(%MDEx.FootnoteReference{}, node) -> Enum.map(@span_closers, &String.contains?(node.name, &1))
        node.__struct__ in [MDEx.SoftBreak, MDEx.LineBreak, MDEx.Emph, MDEx.Strong, MDEx.Strikethrough] -> :skip
        true -> [true, true, true, true]
      end

    case closers do
      :block ->
        {spanned, {[], [], [], []}}

      :skip ->
        {spanned, pending}

      closers ->
        {spanned, pending} =
          closers
          |> Enum.with_index()
          |> Enum.reduce({spanned, pending}, fn
            {true, i}, {spanned, pending} ->
              {put_elem(spanned, i, MapSet.union(elem(spanned, i), MapSet.new(elem(pending, i)))), put_elem(pending, i, [])}

            {false, _i}, acc ->
              acc
          end)

        with %MDEx.FootnoteReference{name: name} <- node,
             true <- String.contains?(name, @span_openers) do
          folded = fold(name)

          closers
          |> Enum.with_index()
          |> Enum.reduce({spanned, pending}, fn {closes, i}, {spanned, pending} ->
            if closes and i != 1,
              do: {put_elem(spanned, i, MapSet.put(elem(spanned, i), folded)), pending},
              else: {spanned, put_elem(pending, i, [folded | elem(pending, i)])}
          end)
        else
          _ -> {spanned, pending}
        end
    end
  end

  @spec referenced_footnote_names(Tree.t()) :: MapSet.t(binary())
  defp referenced_footnote_names(tree) do
    for id <- Tree.descendants(tree, 0), %MDEx.FootnoteReference{name: name} <- [Tree.value(tree, id)], into: MapSet.new(), do: fold(name)
  end

  @spec unlabelled_footnote_definitions(Tree.t(), options(), spans(), MapSet.t(binary())) :: MapSet.t(Tree.id())
  defp unlabelled_footnote_definitions(tree, options, spanned, referenced) do
    for id <- Tree.descendants(tree, 0),
        %MDEx.FootnoteDefinition{name: name} <- [Tree.value(tree, id)],
        written_footnote_definition_label(tree, id, name, options, spanned, referenced) == nil,
        into: MapSet.new(),
        do: id
  end

  @spec written_footnote_labels(Tree.t(), options(), spans(), MapSet.t(binary())) :: MapSet.t(binary())
  defp written_footnote_labels(tree, options, spanned, referenced) do
    for id <- Tree.descendants(tree, 0),
        %MDEx.FootnoteDefinition{name: name} <- [Tree.value(tree, id)],
        label = written_footnote_definition_label(tree, id, name, options, spanned, referenced),
        label != nil,
        into: MapSet.new(),
        do: fold(label)
  end

  @spec written_footnote_definition_label(Tree.t(), Tree.id(), binary(), options(), spans(), MapSet.t(binary())) :: binary() | nil
  def written_footnote_definition_label(tree, id, name, options, spanned, referenced) do
    extension = options.extension

    cond do
      not extension.footnotes or in_callout_title?(tree, id, extension) ->
        nil

      options.parse.leave_footnote_definitions and name != "" and not String.contains?(name, ["]", " ", "\t", "\r", "\n"]) and
          not MapSet.member?(referenced, fold(name)) ->
        name

      true ->
        spanned_footnote_label(name, extension, spanned)
    end
  end

  @spec spanned_footnote_label(binary(), map(), spans()) :: binary() | nil
  def spanned_footnote_label(name, extension, spanned) do
    if String.contains?(name, @span_openers) do
      folded = fold(name)
      spans = for i <- 0..3, do: MapSet.member?(elem(spanned, i), folded)
      footnote_label(name, extension, List.to_tuple(spans))
    else
      footnote_label(name, extension, {false, false, false, false})
    end
  end

  @spec footnote_label(binary(), map(), {boolean(), boolean(), boolean(), boolean()}) :: binary() | nil
  defp footnote_label(name, extension, spans) do
    if name == "" or String.contains?(name, "]") or (extension.math_latex and String.contains?(name, "[")) do
      nil
    else
      escape_backticks = elem(spans, 1) and not backtick_runs_pair?(name)
      name |> label_chars(name, extension, spans, escape_backticks, []) |> :lists.reverse() |> IO.iodata_to_binary()
    end
  end

  @spec label_chars(binary(), binary(), map(), tuple(), boolean(), iodata()) :: iodata()
  defp label_chars(<<?\\, next, rest::binary>>, name, extension, spans, backticks, acc) when ispunct(next),
    do: label_chars(rest, name, extension, spans, backticks, [<<?\\, next>> | acc])

  defp label_chars(<<char::utf8, rest::binary>>, name, extension, spans, backticks, acc) do
    {angle_spans, _backtick_spans, dollar_spans, percent_spans} = spans

    escape =
      case char do
        ?[ -> true
        ?\\ -> rest == <<>>
        ?< -> angle_spans and (extension.phoenix_heex or angle_may_span?(rest))
        ?` -> backticks
        ?$ -> dollar_spans and (extension.math_dollars or extension.math_code)
        ?% -> percent_spans and extension.ofm_comments
        brace when brace in [?{, ?}] -> extension.phoenix_heex
        _ -> false
      end

    written = if char in [?\s, ?\t, ?\r, ?\n], do: "\u00A0", else: <<char::utf8>>
    acc = if escape, do: [written, "\\" | acc], else: [written | acc]
    label_chars(rest, name, extension, spans, backticks, acc)
  end

  defp label_chars(<<byte, rest::binary>>, name, extension, spans, backticks, acc),
    do: label_chars(rest, name, extension, spans, backticks, [<<byte>> | acc])

  defp label_chars(<<>>, _name, _extension, _spans, _backticks, acc), do: acc

  @spec angle_may_span?(binary()) :: boolean()
  def angle_may_span?(<<first, _rest::binary>>) when first in [?!, ??], do: true
  def angle_may_span?(after_angle), do: MDExPure.Scanners.scheme(after_angle) != nil and MDExPure.Scanners.autolink_uri(after_angle) == nil

  @spec backtick_runs_pair?(binary()) :: boolean()
  defp backtick_runs_pair?(s), do: s |> backtick_runs(nil, 0, []) |> :lists.reverse() |> runs_pair?()

  @spec backtick_runs(binary(), byte() | nil, non_neg_integer(), [pos_integer()]) :: [pos_integer()]
  defp backtick_runs(<<?`, rest::binary>>, ?`, count, runs), do: backtick_runs(rest, ?`, count + 1, runs)
  defp backtick_runs(<<?`, rest::binary>>, _last, _count, runs), do: backtick_runs(rest, ?`, 1, runs)
  defp backtick_runs(<<byte, rest::binary>>, ?`, count, runs), do: backtick_runs(rest, byte, 0, [count | runs])
  defp backtick_runs(<<byte, rest::binary>>, _last, _count, runs), do: backtick_runs(rest, byte, 0, runs)
  defp backtick_runs(<<>>, ?`, count, runs), do: [count | runs]
  defp backtick_runs(<<>>, _last, _count, runs), do: runs

  @spec runs_pair?([pos_integer()]) :: boolean()
  defp runs_pair?([]), do: true

  defp runs_pair?([open | runs]) do
    case Enum.drop_while(runs, &(&1 != open)) do
      [] -> false
      [_close | rest] -> runs_pair?(rest)
    end
  end

  @spec callout_header_holds?(MDEx.Callout.t(), map()) :: boolean()
  def callout_header_holds?(%MDEx.Callout{callout_type: type, metadata: metadata}, extension) do
    safe = fn s -> not String.contains?(s, ["]", "\r", "\n"]) end
    extension.ofm_callouts and safe.(type) and (metadata == nil or safe.(metadata))
  end

  @spec in_callout_title?(Tree.t(), Tree.id(), map()) :: boolean()
  defp in_callout_title?(tree, id, extension) do
    tree
    |> Tree.ancestors(id)
    |> Enum.any?(fn ancestor ->
      Tree.is?(tree, ancestor, MDEx.CalloutTitle) and
        case Tree.parent(tree, ancestor) do
          nil -> false
          parent -> match?(%MDEx.Callout{}, Tree.value(tree, parent)) and callout_header_holds?(Tree.value(tree, parent), extension)
        end
    end)
  end

  @spec links_holding_links(Tree.t(), map()) :: {MapSet.t(Tree.id()), %{optional(Tree.id()) => binary()}}
  defp links_holding_links(tree, extension) do
    {_holds, holding, encoded} = link_walk(tree, 0, false, extension, {MapSet.new(), %{}})
    {holding, encoded}
  end

  @spec link_walk(Tree.t(), Tree.id(), boolean(), map(), {MapSet.t(Tree.id()), map()}) :: {boolean(), MapSet.t(Tree.id()), map()}
  defp link_walk(tree, id, inside_link, extension, {holding, encoded}) do
    link = Tree.is?(tree, id, MDEx.Link)

    {holds, holding, encoded} =
      tree
      |> Tree.children(id)
      |> Enum.reduce({false, holding, encoded}, fn child, {holds, holding, encoded} ->
        {child_holds, holding, encoded} = link_walk(tree, child, inside_link or link, extension, {holding, encoded})
        {holds or child_holds, holding, encoded}
      end)

    if link do
      holding = if holds, do: MapSet.put(holding, id), else: holding

      if inside_link do
        {autolink, encoded} = nested_autolink(tree, id, extension, encoded)
        {holds or not autolink, holding, encoded}
      else
        {false, holding, encoded}
      end
    else
      {holds, holding, encoded}
    end
  end

  @spec nested_autolink(Tree.t(), Tree.id(), map(), map()) :: {boolean(), map()}
  defp nested_autolink(tree, id, extension, encoded) do
    if autolink?(tree, id) do
      {not opens_heex_tag?(extension, "<" <> autolink_address(Tree.value(tree, id)) <> ">"), encoded}
    else
      case encoded_autolink(tree, id) do
        nil ->
          {false, encoded}

        written ->
          if opens_heex_tag?(extension, written), do: {false, encoded}, else: {true, Map.put(encoded, id, written)}
      end
    end
  end

  @spec opens_heex_tag?(map(), binary()) :: boolean()
  def opens_heex_tag?(extension, s), do: extension.phoenix_heex and (String.starts_with?(s, "<%") or MDExPure.Scanners.phoenix_opening_tag(s) != nil)

  @spec autolink_address(MDEx.Link.t()) :: binary()
  def autolink_address(%{url: "mailto:" <> address}), do: address
  def autolink_address(%{url: url}), do: url

  @spec autolink?(Tree.t(), Tree.id()) :: boolean()
  def autolink?(tree, id) do
    %{url: url, title: title} = link = Tree.value(tree, id)

    with true <- url != "" and MDExPure.Scanners.scheme(url) != nil and not attributes?(link),
         true <- title == "",
         [child] <- Tree.children(tree, id),
         %MDEx.Text{literal: text} <- Tree.value(tree, child),
         candidate = autolink_address(link),
         true <- candidate == text,
         delimited = candidate <> ">",
         kind when kind != nil <- autolink_kind(delimited) do
      Strings.clean_autolink(candidate, kind) == url and MDExPure.Entity.unescape_html(candidate) == candidate
    else
      _ -> false
    end
  end

  @spec autolink_kind(binary()) :: :uri | :email | nil
  defp autolink_kind(delimited) do
    size = byte_size(delimited)

    case MDExPure.Scanners.autolink_uri(delimited) do
      ^size -> :uri
      nil -> if MDExPure.Scanners.autolink_email(delimited) == size, do: :email
      _shorter -> nil
    end
  end

  @spec encoded_autolink(Tree.t(), Tree.id()) :: binary() | nil
  def encoded_autolink(tree, id) do
    %{url: url, title: title} = link = Tree.value(tree, id)

    with true <- title == "" and not attributes?(link),
         [child] <- Tree.children(tree, id),
         %MDEx.Text{literal: text} <- Tree.value(tree, child),
         encoded = encode_autolink(text, []),
         delimited = encoded <> ">",
         true <- MDExPure.Scanners.autolink_uri(delimited) == byte_size(delimited),
         true <- Strings.clean_autolink(encoded, :uri) == String.replace(url, <<0>>, "\uFFFD") do
      "<" <> encoded <> ">"
    else
      _ -> nil
    end
  end

  @spec encode_autolink(binary(), iodata()) :: binary()
  defp encode_autolink(<<0, rest::binary>>, acc), do: encode_autolink(rest, ["\uFFFD" | acc])

  defp encode_autolink(<<byte, rest::binary>>, acc) when byte < 0x20 or byte == 0x7F or byte in [?\s, ?<, ?>, ?&],
    do: encode_autolink(rest, ["&##{byte};" | acc])

  defp encode_autolink(<<byte, rest::binary>>, acc), do: encode_autolink(rest, [byte | acc])
  defp encode_autolink(<<>>, acc), do: acc |> :lists.reverse() |> IO.iodata_to_binary()

  @spec attributes?(MDExPure.ast_node()) :: boolean()
  def attributes?(node), do: attribute_parts(node) != []

  @spec attribute_parts(MDExPure.ast_node()) :: [binary()]
  def attribute_parts(%{attrs: %MDEx.Attributes{id: id, classes: classes, pairs: pairs}}) do
    ids = if id, do: ["#" <> attribute_value(id)], else: []
    classes = for class <- classes, class != "", do: "." <> attribute_value(class)
    pairs = for {key, value} <- pairs, attribute_key_holds?(key), do: key <> "=" <> attribute_value(value)
    ids ++ classes ++ pairs
  end

  def attribute_parts(_node), do: []

  @spec attribute_key_holds?(binary()) :: boolean()
  defp attribute_key_holds?(<<first, rest::binary>> = key) when first in ?a..?z or first in ?A..?Z or first in [?_, ?:] do
    key_rest?(rest) and String.downcase(key, :ascii) not in ["id", "class"]
  end

  defp attribute_key_holds?(_key), do: false

  @spec key_rest?(binary()) :: boolean()
  defp key_rest?(<<byte, rest::binary>>) when byte in ?a..?z or byte in ?A..?Z or byte in ?0..?9 or byte in [?-, ?_, ?:, ?.], do: key_rest?(rest)
  defp key_rest?(rest), do: rest == <<>>

  @spec attribute_value(binary()) :: binary()
  defp attribute_value(value) do
    if value != "" and bare_value?(value) do
      value
    else
      quoted =
        for <<char::utf8 <- value>>, into: "" do
          case char do
            ?" -> "\\\""
            ?\\ -> "\\\\"
            ?& -> "&amp;"
            ?\n -> "&#10;"
            ?\r -> "&#13;"
            _ -> <<char::utf8>>
          end
        end

      "\"" <> quoted <> "\""
    end
  end

  @spec bare_value?(binary()) :: boolean()
  defp bare_value?(<<byte, rest::binary>>) when byte in ?a..?z or byte in ?A..?Z or byte in ?0..?9 or byte in [?-, ?_, ?:, ?., ?%],
    do: bare_value?(rest)

  defp bare_value?(rest), do: rest == <<>>

  @spec rebulleted_lists(Tree.t(), options(), blanks()) :: MapSet.t(Tree.id())
  defp rebulleted_lists(tree, options, blanks) do
    for id <- Tree.descendants(tree, 0),
        %MDEx.CodeBlock{literal: literal} = code <- [Tree.value(tree, id)],
        item = marked_item(tree, blanks, id),
        keeps_default_info_off?(code, code, options),
        continues_thematic_break?(literal, bullet(options.render.list_style), bullets_on_line(tree, blanks, item)),
        list = Tree.parent(tree, item),
        Tree.is?(tree, list, MDEx.List),
        into: MapSet.new(),
        do: list
  end

  @spec continues_thematic_break?(binary(), byte(), non_neg_integer()) :: boolean()
  defp continues_thematic_break?(literal, bullet, bullets_before) do
    [line | _] = :binary.split(literal, ["\r", "\n"])
    bullets = length(:binary.matches(line, <<bullet>>))

    bullet in [?-, ?*] and bullets > 0 and bullets_before + bullets >= @thematic_break_length and
      line |> :binary.replace(<<bullet>>, "", [:global]) |> Strings.blank?()
  end

  @doc """
  Whether the code block of `node` is written indented because a fence without
  an info string would get `parse: [default_info_string: info]`.
  """
  @spec keeps_default_info_off?(
          MDExPure.ast_node(),
          %{:fenced => boolean(), :info => binary(), :literal => binary(), optional(atom()) => term()},
          options()
        ) :: boolean()
  def keeps_default_info_off?(node, %{fenced: fenced, info: info, literal: literal}, options) do
    not (fenced or Strings.blank_to_line_end?(literal)) and info == "" and
      Strings.trim_slice(options.parse.default_info_string || "") != "" and not options.render.prefer_fenced and
      not (options.extension.fenced_code_attributes and attributes?(node))
  end

  @spec blanks(Tree.t(), boolean(), boolean(), MapSet.t(Tree.id())) :: blanks()
  defp blanks(tree, comments, empty_links, unwrapped) do
    last = Tree.last_descendant(tree, 0)
    blanks = %{comments: comments, empty_links: empty_links, unwrapped: unwrapped, containers: %{}, leading: MapSet.new(), trailing: MapSet.new()}
    blanks = Enum.reduce(last..0//-1, blanks, &contain(tree, &1, &2))

    Enum.reduce(0..last//1, blanks, fn id, blanks ->
      if Tree.block?(tree, id) do
        leading = leading_breaks(tree, blanks, id + 1, Tree.last_descendant(tree, id), blanks.leading)
        trailing = trailing_breaks(tree, blanks, :lists.reverse(Tree.children(tree, id)), blanks.trailing)
        %{blanks | leading: leading, trailing: trailing}
      else
        blanks
      end
    end)
  end

  @spec contain(Tree.t(), Tree.id(), blanks()) :: blanks()
  defp contain(tree, id, blanks) do
    kind = Tree.kind(tree, id)
    container = kind == MDEx.Paragraph or emphasis?(kind) or kind == MDEx.Escaped or (blanks.empty_links and kind == MDEx.Link)

    if container do
      case Enum.reduce_while(Tree.children(tree, id), false, fn child, acc ->
             case breaks(tree, blanks, child) do
               nil -> {:halt, nil}
               child_breaks -> {:cont, child_breaks or acc}
             end
           end) do
        nil -> blanks
        true when kind == MDEx.SpoileredText -> blanks
        breaks -> %{blanks | containers: Map.put(blanks.containers, id, breaks)}
      end
    else
      blanks
    end
  end

  @spec leading_breaks(Tree.t(), blanks(), Tree.id(), Tree.id(), MapSet.t(Tree.id())) :: MapSet.t(Tree.id())
  defp leading_breaks(_tree, _blanks, id, last, leading) when id > last, do: leading

  defp leading_breaks(tree, blanks, id, last, leading) do
    case breaks(tree, blanks, id) do
      nil -> leading
      _breaks -> leading_breaks(tree, blanks, id + 1, last, if(line_break?(tree, id), do: MapSet.put(leading, id), else: leading))
    end
  end

  @spec trailing_breaks(Tree.t(), blanks(), [Tree.id()], MapSet.t(Tree.id())) :: MapSet.t(Tree.id())
  defp trailing_breaks(_tree, _blanks, [], trailing), do: trailing

  defp trailing_breaks(tree, blanks, [id | stack], trailing) do
    case breaks(tree, blanks, id) do
      nil ->
        trailing

      _breaks ->
        trailing = if line_break?(tree, id), do: MapSet.put(trailing, id), else: trailing
        trailing_breaks(tree, blanks, :lists.reverse(Tree.children(tree, id)) ++ stack, trailing)
    end
  end

  @spec line_break?(Tree.t(), Tree.id()) :: boolean()
  def line_break?(tree, id), do: Tree.is?(tree, id, [MDEx.SoftBreak, MDEx.LineBreak])

  @spec breaks(Tree.t(), blanks(), Tree.id()) :: boolean() | nil
  def breaks(tree, blanks, id) do
    case Tree.value(tree, id) do
      %MDEx.Text{literal: ""} ->
        false

      %MDEx.CommentInline{} when not blanks.comments ->
        false

      %MDEx.CommentInline{literal: literal} ->
        if inline_comment_holds?(literal), do: Map.get(blanks.containers, id), else: false

      %{__struct__: kind} when kind in [MDEx.SoftBreak, MDEx.LineBreak] ->
        true

      _node ->
        Map.get(blanks.containers, id)
    end
  end

  @spec inline_comment_holds?(binary()) :: boolean()
  def inline_comment_holds?(literal), do: not String.contains?(literal, ["\n", "\r", "%%"]) and not String.ends_with?(literal, "%")

  @spec empty?(Tree.t(), blanks(), Tree.id()) :: boolean()
  def empty?(tree, blanks, id), do: breaks(tree, blanks, id) == false

  @spec breaks?(Tree.t(), blanks(), Tree.id()) :: boolean()
  def breaks?(tree, blanks, id), do: breaks(tree, blanks, id) == true

  @spec writes_nothing?(Tree.t(), blanks(), Tree.id()) :: boolean()
  def writes_nothing?(tree, blanks, id) do
    if Tree.is?(tree, id, MDEx.SpoileredText),
      do: empty?(tree, blanks, id),
      else: Tree.find_child(tree, id, :next, &(breaks(tree, blanks, &1) == nil)) == nil
  end

  @spec unwraps?(blanks(), Tree.id()) :: boolean()
  def unwraps?(blanks, id), do: MapSet.member?(blanks.unwrapped, id)

  @spec previous_content(Tree.t(), blanks(), Tree.id()) :: Tree.id() | nil
  def previous_content(tree, blanks, id), do: Tree.find_sibling(tree, id, :previous, &(not empty?(tree, blanks, &1)))

  @spec following_content(Tree.t(), blanks(), Tree.id()) :: Tree.id() | nil
  def following_content(tree, blanks, id), do: Tree.find_sibling(tree, id, :next, &(not empty?(tree, blanks, &1)))

  @spec empty_paragraph?(Tree.t(), blanks(), Tree.id()) :: boolean()
  def empty_paragraph?(tree, blanks, id), do: Tree.is?(tree, id, MDEx.Paragraph) and breaks(tree, blanks, id) != nil

  @spec previous_block(Tree.t(), blanks(), Tree.id()) :: Tree.id() | nil
  def previous_block(tree, blanks, id), do: adjacent_block(tree, blanks, id, :previous)

  @spec next_block(Tree.t(), blanks(), Tree.id()) :: Tree.id() | nil
  def next_block(tree, blanks, id), do: adjacent_block(tree, blanks, id, :next)

  @spec adjacent_block(Tree.t(), blanks(), Tree.id(), :next | :previous) :: Tree.id() | nil
  defp adjacent_block(tree, blanks, from, direction) do
    case Tree.find_sibling(tree, from, direction, &(written_block(tree, blanks, &1, direction) != nil)) do
      nil ->
        parent = Tree.parent(tree, from)
        if parent != nil and unwraps?(blanks, parent), do: adjacent_block(tree, blanks, parent, direction)

      sibling ->
        written_block(tree, blanks, sibling, direction)
    end
  end

  @spec first_block(Tree.t(), blanks(), Tree.id()) :: Tree.id() | nil
  def first_block(tree, blanks, id), do: tree |> Tree.children(id) |> Enum.find_value(&written_block(tree, blanks, &1, :next))

  @spec written_block(Tree.t(), blanks(), Tree.id(), :next | :previous) :: Tree.id() | nil
  defp written_block(tree, blanks, id, direction) do
    cond do
      not unwraps?(blanks, id) -> if not empty_paragraph?(tree, blanks, id), do: id
      direction == :next -> first_block(tree, blanks, id)
      direction == :previous -> tree |> Tree.reverse_children(id) |> Enum.find_value(&written_block(tree, blanks, &1, :previous))
    end
  end

  @spec written_parent(Tree.t(), blanks(), Tree.id()) :: Tree.id() | nil
  def written_parent(tree, blanks, id) do
    parent = Tree.parent(tree, id)
    if parent != nil and unwraps?(blanks, parent), do: written_parent(tree, blanks, parent), else: parent
  end

  @doc """
  The list item, task item or description details whose marker is on the line `id` starts on, or `nil`.
  """
  @spec marked_item(Tree.t(), blanks(), Tree.id()) :: Tree.id() | nil
  def marked_item(tree, blanks, id) do
    parent = Tree.parent(tree, id)

    cond do
      parent == nil or Tree.previous_sibling(tree, id) != nil -> nil
      unwraps?(blanks, parent) -> marked_item(tree, blanks, parent)
      Tree.is?(tree, parent, [MDEx.ListItem, MDEx.TaskItem, MDEx.DescriptionDetails]) -> parent
      true -> nil
    end
  end

  @spec bullets_on_line(Tree.t(), blanks(), Tree.id() | nil) :: non_neg_integer()
  defp bullets_on_line(_tree, _blanks, nil), do: 0

  defp bullets_on_line(tree, blanks, item) do
    case Tree.value(tree, item) do
      %MDEx.ListItem{list_type: :bullet} ->
        list = Tree.parent(tree, item)
        1 + bullets_on_line(tree, blanks, list && marked_item(tree, blanks, list))

      _ ->
        0
    end
  end

  @spec led_block(Tree.t(), blanks(), Tree.id()) :: Tree.id() | nil
  def led_block(tree, blanks, id) do
    if MapSet.member?(blanks.leading, id), do: tree |> Tree.ancestors(id) |> Enum.find(&Tree.block?(tree, &1))
  end

  @spec trails_block?(blanks(), Tree.id()) :: boolean()
  def trails_block?(blanks, id), do: MapSet.member?(blanks.trailing, id)

  @spec edges_emphasis?(Tree.t(), blanks(), Tree.id()) :: boolean()
  def edges_emphasis?(tree, blanks, id), do: edges_emphasis_by?(tree, blanks, id, &previous_content/3) or ends_emphasis?(tree, blanks, id)

  @spec ends_emphasis?(Tree.t(), blanks(), Tree.id()) :: boolean()
  def ends_emphasis?(tree, blanks, id), do: edges_emphasis_by?(tree, blanks, id, &following_content/3)

  @spec edges_emphasis_by?(Tree.t(), blanks(), Tree.id(), (Tree.t(), blanks(), Tree.id() -> Tree.id() | nil)) :: boolean()
  defp edges_emphasis_by?(tree, blanks, inner, neighbour) do
    parent = Tree.parent(tree, inner)

    cond do
      neighbour.(tree, blanks, inner) != nil ->
        false

      parent != nil and emphasis?(Tree.kind(tree, parent)) and breaks(tree, blanks, parent) == nil ->
        not Tree.is?(tree, parent, MDEx.SpoileredText)

      parent != nil and emphasis?(Tree.kind(tree, parent)) ->
        edges_emphasis_by?(tree, blanks, parent, neighbour)

      true ->
        false
    end
  end

  @spec line_start(Tree.t(), blanks(), Tree.id(), (Tree.id() -> boolean())) :: :block | :continuation | nil
  def line_start(tree, blanks, id, writes_line_ending) do
    written = &(not empty?(tree, blanks, &1))
    previous = Tree.find_sibling(tree, id, :previous, written)

    case line_start_breaks(tree, blanks, previous, writes_line_ending, written) do
      :ends_line ->
        :continuation

      nil ->
        parent = Tree.parent(tree, id)
        if parent != nil and Tree.block?(tree, parent), do: :block

      _content ->
        nil
    end
  end

  @spec line_start_breaks(Tree.t(), blanks(), Tree.id() | nil, (Tree.id() -> boolean()), (Tree.id() -> boolean())) ::
          :ends_line | Tree.id() | nil
  defp line_start_breaks(_tree, _blanks, nil, _writes_line_ending, _written), do: nil

  defp line_start_breaks(tree, blanks, previous, writes_line_ending, written) do
    cond do
      not breaks?(tree, blanks, previous) -> previous
      writes_line_ending.(previous) -> :ends_line
      true -> line_start_breaks(tree, blanks, Tree.find_sibling(tree, previous, :previous, written), writes_line_ending, written)
    end
  end

  @spec line_end?(Tree.t(), blanks(), Tree.id()) :: boolean()
  def line_end?(tree, blanks, id) do
    case following_content(tree, blanks, id) do
      nil ->
        parent = Tree.parent(tree, id)
        parent != nil and Tree.block?(tree, parent)

      next ->
        breaks?(tree, blanks, next)
    end
  end
end
