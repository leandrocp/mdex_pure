defmodule MDExPure.Xml do
  @moduledoc false

  alias MDExPure.Html

  @max_indent 40
  @escaped_tags ["|", "~", "~~", "==", "++"]

  @typep context :: %{sourcepos: boolean(), escaped_char_spans: boolean(), math_code: boolean(), source: :markdown | :document}
  @typep alignment :: :none | :left | :center | :right
  @typep inherited :: [alignment()] | alignment() | nil

  @doc """
  comrak's `format_document` of `xml.rs`: the CommonMark XML of `document`.

  A `LinkReferenceDefinition` label of a `:document` source is normalized again, as mdex_native's decoder does
  with `NodeLinkReferenceDefinition::new`; one parsed from `:markdown` is written as it is, as comrak does.
  """
  @spec format_document(MDExPure.Document.t(), MDExPure.Options.t(), :markdown | :document) :: binary()
  def format_document(document, options, source) do
    context = %{
      sourcepos: Map.get(options.render, :sourcepos, false),
      escaped_char_spans: Map.get(options.render, :escaped_char_spans, false),
      math_code: Map.get(options.extension, :math_code, false),
      source: source
    }

    IO.iodata_to_binary([
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n",
      "<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n",
      format_node(document, 0, nil, context)
    ])
  end

  @spec format_node(MDExPure.ast_node(), non_neg_integer(), inherited(), context()) :: iodata()
  defp format_node(%MDEx.Escaped{} = node, indent, _inherited, %{escaped_char_spans: false} = context),
    do: format_children(node, indent, nil, context)

  defp format_node(%MDEx.EscapedTag{literal: literal} = node, indent, inherited, context) when literal not in @escaped_tags,
    do: format_node(Map.put(%MDEx.Text{literal: literal, sourcepos: node.sourcepos}, :nodes, node.nodes), indent, inherited, context)

  defp format_node(node, indent, inherited, context) do
    name = name(node)
    {attributes, literal} = attributes(node, inherited, context)
    literal = if literal, do: [" xml:space=\"preserve\">", Html.escape(literal), "</", name], else: []
    head = [spaces(indent), "<", name, sourcepos(node, context), attributes, literal]

    case Map.get(node, :nodes, []) do
      [] -> [head, if(literal == [], do: " />\n", else: ">\n")]
      _children -> [head, ">\n", format_children(node, indent + 2, inherited, context), spaces(indent), "</", name, ">\n"]
    end
  end

  @spec format_children(MDExPure.ast_node(), non_neg_integer(), inherited(), context()) :: iodata()
  defp format_children(%MDEx.Table{nodes: rows, alignments: alignments}, indent, _inherited, context),
    do: Enum.map(rows, &format_node(&1, indent, alignments, context))

  defp format_children(%MDEx.TableRow{header: true, nodes: cells}, indent, alignments, context) when is_list(alignments),
    do: format_header_cells(cells, alignments, indent, context)

  defp format_children(node, indent, _inherited, context), do: node |> Map.get(:nodes, []) |> Enum.map(&format_node(&1, indent, nil, context))

  @spec format_header_cells([MDExPure.ast_node()], [alignment()], non_neg_integer(), context()) :: iodata()
  defp format_header_cells([], _alignments, _indent, _context), do: []

  defp format_header_cells([cell | cells], [alignment | alignments], indent, context),
    do: [format_node(cell, indent, alignment, context) | format_header_cells(cells, alignments, indent, context)]

  defp format_header_cells([cell | cells], [], indent, context),
    do: [format_node(cell, indent, nil, context) | format_header_cells(cells, [], indent, context)]

  @spec spaces(non_neg_integer()) :: binary()
  defp spaces(indent), do: :binary.copy(" ", min(indent, @max_indent))

  @spec sourcepos(MDExPure.ast_node(), context()) :: iodata()
  defp sourcepos(%{sourcepos: %MDEx.Sourcepos{start: {line, column}, end: {end_line, end_column}}}, %{sourcepos: true}) when line != 0,
    do: [
      " sourcepos=\"",
      Integer.to_string(line),
      ":",
      Integer.to_string(column),
      "-",
      Integer.to_string(end_line),
      ":",
      Integer.to_string(end_column),
      "\""
    ]

  defp sourcepos(_node, _context), do: []

  @spec escape_attr(binary()) :: iodata()
  defp escape_attr(text), do: text |> :binary.split("\t", [:global]) |> Enum.map(&Html.escape/1) |> Enum.intersperse("&#9;")

  @spec attribute(binary(), iodata()) :: iodata()
  defp attribute(name, value), do: [" ", name, "=\"", value, "\""]

  @spec attributes(MDExPure.ast_node(), inherited(), context()) :: {iodata(), binary() | nil}
  defp attributes(%module{}, _inherited, _context) when module in [MDExPure.Document, MDEx.Document],
    do: {" xmlns=\"http://commonmark.org/xml/1.0\"", nil}

  defp attributes(%module{literal: literal}, _inherited, _context)
       when module in [
              MDEx.Text,
              MDEx.Code,
              MDEx.HtmlBlock,
              MDEx.HtmlInline,
              MDEx.FrontMatter,
              MDEx.Raw,
              MDEx.HeexBlock,
              MDEx.HeexInline,
              MDEx.MultilineComment,
              MDEx.CommentInline
            ],
       do: {[], literal}

  defp attributes(%MDEx.List{} = list, _inherited, _context) do
    type =
      case list.list_type do
        :bullet -> " type=\"bullet\""
        :ordered -> [" type=\"ordered\" start=\"", Integer.to_string(list.start), "\" delim=\"", Atom.to_string(list.delimiter), "\""]
      end

    {[type, if(list.is_task_list, do: " tasklist=\"true\"", else: []), attribute("tight", Atom.to_string(list.tight))], nil}
  end

  defp attributes(%MDEx.DescriptionItem{tight: tight}, _inherited, _context), do: {attribute("tight", Atom.to_string(tight)), nil}
  defp attributes(%MDEx.Heading{level: level}, _inherited, _context), do: {attribute("level", Integer.to_string(level)), nil}

  defp attributes(%MDEx.CodeBlock{info: info, literal: literal}, _inherited, context) do
    info_attributes =
      cond do
        info == "" -> []
        context.math_code and math_info?(info) -> [attribute("info", escape_attr(info)), " math_style=\"display\""]
        true -> attribute("info", escape_attr(info))
      end

    {info_attributes, literal}
  end

  defp attributes(%module{url: url, title: title}, _inherited, _context) when module in [MDEx.Link, MDEx.Image],
    do: {[attribute("destination", Html.escape(url)), attribute("title", Html.escape(title || ""))], nil}

  defp attributes(%MDEx.LinkReferenceDefinition{} = definition, _inherited, context) do
    label = if context.source == :document, do: MDExPure.Strings.normalize_label(definition.label, :preserve), else: definition.label

    {[
       attribute("label", Html.escape(label)),
       attribute("destination", Html.escape(definition.url)),
       attribute("title", Html.escape(definition.title))
     ], nil}
  end

  defp attributes(%MDEx.GridTable{columns: columns}, _inherited, _context) do
    alignments = columns |> Enum.map(&Atom.to_string(&1.alignment)) |> Enum.intersperse(" ")
    widths = columns |> Enum.map(&Integer.to_string(&1.width)) |> Enum.intersperse(" ")
    {[attribute("alignments", alignments), attribute("widths", widths)], nil}
  end

  defp attributes(%MDEx.GridTableRow{section: section}, _inherited, _context), do: {attribute("section", Atom.to_string(section)), nil}

  defp attributes(%MDEx.GridTableCell{} = cell, _inherited, _context) do
    {[
       attribute("column", Integer.to_string(cell.column)),
       attribute("colspan", Integer.to_string(cell.colspan)),
       attribute("rowspan", Integer.to_string(cell.rowspan))
     ], nil}
  end

  defp attributes(%MDEx.TableCell{}, alignment, _context) when alignment in [:left, :center, :right],
    do: {attribute("align", Atom.to_string(alignment)), nil}

  defp attributes(%module{name: name}, _inherited, _context) when module in [MDEx.FootnoteDefinition, MDEx.FootnoteReference],
    do: {attribute("label", Html.escape(name)), nil}

  defp attributes(%MDEx.TaskItem{marker: marker}, _inherited, _context), do: {attribute("completed", Atom.to_string(marker != "")), nil}
  defp attributes(%MDEx.ShortCode{code: code}, _inherited, _context), do: {attribute("id", Html.escape(code)), nil}

  defp attributes(%MDEx.Math{display_math: display, literal: literal}, _inherited, _context),
    do: {attribute("math_style", if(display, do: "display", else: "inline")), literal}

  defp attributes(%MDEx.MathBlock{literal: literal}, _inherited, _context), do: {" math_style=\"display\"", literal}

  defp attributes(%MDEx.WikiLink{url: url, embed: embed}, _inherited, _context),
    do: {[attribute("destination", Html.escape(url)), attribute("embed", Atom.to_string(embed))], nil}

  defp attributes(%MDEx.EscapedTag{literal: literal}, _inherited, _context), do: {attribute("tag", Html.escape(literal)), nil}
  defp attributes(%MDEx.BlockId{name: name}, _inherited, _context), do: {attribute("name", Html.escape(name)), nil}

  defp attributes(%MDEx.Alert{} = alert, _inherited, _context) do
    title = if alert.title, do: attribute("title", Html.escape(alert.title)), else: []
    {[attribute("type", Atom.to_string(alert.alert_type)), title, if(alert.multiline, do: " multiline=\"true\"", else: [])], nil}
  end

  defp attributes(%MDEx.Callout{} = callout, _inherited, _context) do
    metadata = if callout.metadata, do: attribute("metadata", escape_attr(callout.metadata)), else: []
    {[attribute("type", escape_attr(callout.callout_type)), metadata, attribute("fold", Atom.to_string(callout.fold))], nil}
  end

  defp attributes(%MDEx.BlockDirective{info: info}, _inherited, _context), do: {attribute("info", Html.escape(info)), nil}
  defp attributes(_node, _inherited, _context), do: {[], nil}

  @spec math_info?(binary()) :: boolean()
  defp math_info?(info), do: info |> :binary.split([" ", "\t", "\n", "\r"]) |> hd() == "math"

  @spec name(MDExPure.ast_node()) :: binary()
  defp name(%module{}) when module in [MDExPure.Document, MDEx.Document], do: "document"
  defp name(%MDEx.BlockQuote{}), do: "block_quote"
  defp name(%MDEx.FootnoteDefinition{}), do: "footnote_definition"
  defp name(%MDEx.List{}), do: "list"
  defp name(%MDEx.DescriptionList{}), do: "description_list"
  defp name(%MDEx.DescriptionItem{}), do: "description_item"
  defp name(%MDEx.DescriptionTerm{}), do: "description_term"
  defp name(%MDEx.DescriptionDetails{}), do: "description_details"
  defp name(%MDEx.ListItem{}), do: "item"
  defp name(%MDEx.CodeBlock{}), do: "code_block"
  defp name(%MDEx.HtmlBlock{}), do: "html_block"
  defp name(%MDEx.HeexBlock{}), do: "heex_block"
  defp name(%MDEx.Paragraph{}), do: "paragraph"
  defp name(%MDEx.Heading{}), do: "heading"
  defp name(%MDEx.ThematicBreak{}), do: "thematic_break"
  defp name(%MDEx.LinkReferenceDefinition{}), do: "link_reference_definition"
  defp name(%MDEx.Table{}), do: "table"
  defp name(%MDEx.TableRow{header: true}), do: "table_header"
  defp name(%MDEx.TableRow{}), do: "table_row"
  defp name(%MDEx.TableCell{}), do: "table_cell"
  defp name(%MDEx.GridTable{}), do: "grid_table"
  defp name(%MDEx.GridTableRow{}), do: "grid_table_row"
  defp name(%MDEx.GridTableCell{}), do: "grid_table_cell"
  defp name(%MDEx.Text{}), do: "text"
  defp name(%MDEx.SoftBreak{}), do: "softbreak"
  defp name(%MDEx.LineBreak{}), do: "linebreak"
  defp name(%MDEx.Image{}), do: "image"
  defp name(%MDEx.Link{}), do: "link"
  defp name(%MDEx.Emph{}), do: "emph"
  defp name(%MDEx.Strong{}), do: "strong"
  defp name(%MDEx.Code{}), do: "code"
  defp name(%MDEx.HtmlInline{}), do: "html_inline"
  defp name(%MDEx.HeexInline{}), do: "heex_inline"
  defp name(%MDEx.Raw{}), do: "raw"
  defp name(%MDEx.Strikethrough{}), do: "strikethrough"
  defp name(%MDEx.Highlight{}), do: "highlight"
  defp name(%MDEx.Insert{}), do: "insert"
  defp name(%MDEx.FrontMatter{}), do: "frontmatter"
  defp name(%MDEx.TaskItem{}), do: "taskitem"
  defp name(%MDEx.Superscript{}), do: "superscript"
  defp name(%MDEx.FootnoteReference{}), do: "footnote_reference"
  defp name(%MDEx.ShortCode{}), do: "shortcode"
  defp name(%MDEx.MultilineBlockQuote{}), do: "multiline_block_quote"
  defp name(%MDEx.Escaped{}), do: "escaped"
  defp name(%MDEx.Math{}), do: "math"
  defp name(%MDEx.MathBlock{}), do: "math_block"
  defp name(%MDEx.WikiLink{}), do: "wikilink"
  defp name(%MDEx.Underline{}), do: "underline"
  defp name(%MDEx.Subscript{}), do: "subscript"
  defp name(%MDEx.SpoileredText{}), do: "spoiler"
  defp name(%MDEx.EscapedTag{}), do: "escaped_tag"
  defp name(%MDEx.BlockId{}), do: "block_id"
  defp name(%module{}) when module in [MDEx.CommentInline, MDEx.MultilineComment], do: "comment"
  defp name(%MDEx.Alert{}), do: "alert"
  defp name(%MDEx.Callout{}), do: "callout"
  defp name(%MDEx.CalloutTitle{}), do: "callout_title"
  defp name(%MDEx.Subtext{}), do: "subtext"
  defp name(%MDEx.BlockDirective{}), do: "block_directive"
end
