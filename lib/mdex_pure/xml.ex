defmodule MDExPure.Xml do
  @moduledoc false

  alias MDExPure.Html

  @max_indent 40
  @escaped_tags ["|", "~", "~~", "==", "++"]

  @typep context :: %{sourcepos: boolean(), escaped_char_spans: boolean(), math_code: boolean()}
  @typep alignment :: :none | :left | :center | :right
  @typep inherited :: [alignment()] | alignment() | nil

  @doc """
  comrak's `format_document` of `xml.rs`: the CommonMark XML of `document`.
  """
  @spec format_document(MDExPure.Document.t(), MDExPure.Options.t()) :: binary()
  def format_document(document, options) do
    context = %{
      sourcepos: Map.get(options.render, :sourcepos, false),
      escaped_char_spans: Map.get(options.render, :escaped_char_spans, false),
      math_code: Map.get(options.extension, :math_code, false)
    }

    IO.iodata_to_binary([
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n",
      "<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n",
      format_node(document, 0, nil, context)
    ])
  end

  @spec format_node(MDExPure.ast_node(), non_neg_integer(), inherited(), context()) :: iodata()
  defp format_node(%MDExPure.Escaped{} = node, indent, _inherited, %{escaped_char_spans: false} = context),
    do: format_children(node, indent, nil, context)

  defp format_node(%MDExPure.EscapedTag{literal: literal} = node, indent, inherited, context) when literal not in @escaped_tags,
    do: format_node(Map.put(%MDExPure.Text{literal: literal, sourcepos: node.sourcepos}, :nodes, node.nodes), indent, inherited, context)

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
  defp format_children(%MDExPure.Table{nodes: rows, alignments: alignments}, indent, _inherited, context),
    do: Enum.map(rows, &format_node(&1, indent, alignments, context))

  defp format_children(%MDExPure.TableRow{header: true, nodes: cells}, indent, alignments, context) when is_list(alignments),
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
  defp sourcepos(%{sourcepos: %MDExPure.Sourcepos{start: {line, column}, end: {end_line, end_column}}}, %{sourcepos: true}) when line != 0,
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
  defp attributes(%MDExPure.Document{}, _inherited, _context), do: {" xmlns=\"http://commonmark.org/xml/1.0\"", nil}

  defp attributes(%module{literal: literal}, _inherited, _context)
       when module in [
              MDExPure.Text,
              MDExPure.Code,
              MDExPure.HtmlBlock,
              MDExPure.HtmlInline,
              MDExPure.FrontMatter,
              MDExPure.Raw,
              MDExPure.HeexBlock,
              MDExPure.HeexInline,
              MDExPure.MultilineComment,
              MDExPure.CommentInline
            ],
       do: {[], literal}

  defp attributes(%MDExPure.List{} = list, _inherited, _context) do
    type =
      case list.list_type do
        :bullet -> " type=\"bullet\""
        :ordered -> [" type=\"ordered\" start=\"", Integer.to_string(list.start), "\" delim=\"", Atom.to_string(list.delimiter), "\""]
      end

    {[type, if(list.is_task_list, do: " tasklist=\"true\"", else: []), attribute("tight", Atom.to_string(list.tight))], nil}
  end

  defp attributes(%MDExPure.DescriptionItem{tight: tight}, _inherited, _context), do: {attribute("tight", Atom.to_string(tight)), nil}
  defp attributes(%MDExPure.Heading{level: level}, _inherited, _context), do: {attribute("level", Integer.to_string(level)), nil}

  defp attributes(%MDExPure.CodeBlock{info: info, literal: literal}, _inherited, context) do
    info_attributes =
      cond do
        info == "" -> []
        context.math_code and math_info?(info) -> [attribute("info", escape_attr(info)), " math_style=\"display\""]
        true -> attribute("info", escape_attr(info))
      end

    {info_attributes, literal}
  end

  defp attributes(%module{url: url, title: title}, _inherited, _context) when module in [MDExPure.Link, MDExPure.Image],
    do: {[attribute("destination", Html.escape(url)), attribute("title", Html.escape(title || ""))], nil}

  defp attributes(%MDExPure.LinkReferenceDefinition{} = definition, _inherited, _context) do
    {[
       attribute("label", definition.label |> MDExPure.Strings.normalize_label(:preserve) |> Html.escape()),
       attribute("destination", Html.escape(definition.url)),
       attribute("title", Html.escape(definition.title))
     ], nil}
  end

  defp attributes(%MDExPure.GridTable{columns: columns}, _inherited, _context) do
    alignments = columns |> Enum.map(&Atom.to_string(&1.alignment)) |> Enum.intersperse(" ")
    widths = columns |> Enum.map(&Integer.to_string(&1.width)) |> Enum.intersperse(" ")
    {[attribute("alignments", alignments), attribute("widths", widths)], nil}
  end

  defp attributes(%MDExPure.GridTableRow{section: section}, _inherited, _context), do: {attribute("section", Atom.to_string(section)), nil}

  defp attributes(%MDExPure.GridTableCell{} = cell, _inherited, _context) do
    {[
       attribute("column", Integer.to_string(cell.column)),
       attribute("colspan", Integer.to_string(cell.colspan)),
       attribute("rowspan", Integer.to_string(cell.rowspan))
     ], nil}
  end

  defp attributes(%MDExPure.TableCell{}, alignment, _context) when alignment in [:left, :center, :right],
    do: {attribute("align", Atom.to_string(alignment)), nil}

  defp attributes(%module{name: name}, _inherited, _context) when module in [MDExPure.FootnoteDefinition, MDExPure.FootnoteReference],
    do: {attribute("label", Html.escape(name)), nil}

  defp attributes(%MDExPure.TaskItem{marker: marker}, _inherited, _context), do: {attribute("completed", Atom.to_string(marker != "")), nil}
  defp attributes(%MDExPure.ShortCode{code: code}, _inherited, _context), do: {attribute("id", Html.escape(code)), nil}

  defp attributes(%MDExPure.Math{display_math: display, literal: literal}, _inherited, _context),
    do: {attribute("math_style", if(display, do: "display", else: "inline")), literal}

  defp attributes(%MDExPure.MathBlock{literal: literal}, _inherited, _context), do: {" math_style=\"display\"", literal}

  defp attributes(%MDExPure.WikiLink{url: url, embed: embed}, _inherited, _context),
    do: {[attribute("destination", Html.escape(url)), attribute("embed", Atom.to_string(embed))], nil}

  defp attributes(%MDExPure.EscapedTag{literal: literal}, _inherited, _context), do: {attribute("tag", Html.escape(literal)), nil}
  defp attributes(%MDExPure.BlockId{name: name}, _inherited, _context), do: {attribute("name", Html.escape(name)), nil}

  defp attributes(%MDExPure.Alert{} = alert, _inherited, _context) do
    title = if alert.title, do: attribute("title", Html.escape(alert.title)), else: []
    {[attribute("type", Atom.to_string(alert.alert_type)), title, if(alert.multiline, do: " multiline=\"true\"", else: [])], nil}
  end

  defp attributes(%MDExPure.Callout{} = callout, _inherited, _context) do
    metadata = if callout.metadata, do: attribute("metadata", escape_attr(callout.metadata)), else: []
    {[attribute("type", escape_attr(callout.callout_type)), metadata, attribute("fold", Atom.to_string(callout.fold))], nil}
  end

  defp attributes(%MDExPure.BlockDirective{info: info}, _inherited, _context), do: {attribute("info", Html.escape(info)), nil}
  defp attributes(_node, _inherited, _context), do: {[], nil}

  @spec math_info?(binary()) :: boolean()
  defp math_info?(info), do: info |> :binary.split([" ", "\t", "\n", "\r"]) |> hd() == "math"

  @spec name(MDExPure.ast_node()) :: binary()
  defp name(%MDExPure.Document{}), do: "document"
  defp name(%MDExPure.BlockQuote{}), do: "block_quote"
  defp name(%MDExPure.FootnoteDefinition{}), do: "footnote_definition"
  defp name(%MDExPure.List{}), do: "list"
  defp name(%MDExPure.DescriptionList{}), do: "description_list"
  defp name(%MDExPure.DescriptionItem{}), do: "description_item"
  defp name(%MDExPure.DescriptionTerm{}), do: "description_term"
  defp name(%MDExPure.DescriptionDetails{}), do: "description_details"
  defp name(%MDExPure.ListItem{}), do: "item"
  defp name(%MDExPure.CodeBlock{}), do: "code_block"
  defp name(%MDExPure.HtmlBlock{}), do: "html_block"
  defp name(%MDExPure.HeexBlock{}), do: "heex_block"
  defp name(%MDExPure.Paragraph{}), do: "paragraph"
  defp name(%MDExPure.Heading{}), do: "heading"
  defp name(%MDExPure.ThematicBreak{}), do: "thematic_break"
  defp name(%MDExPure.LinkReferenceDefinition{}), do: "link_reference_definition"
  defp name(%MDExPure.Table{}), do: "table"
  defp name(%MDExPure.TableRow{header: true}), do: "table_header"
  defp name(%MDExPure.TableRow{}), do: "table_row"
  defp name(%MDExPure.TableCell{}), do: "table_cell"
  defp name(%MDExPure.GridTable{}), do: "grid_table"
  defp name(%MDExPure.GridTableRow{}), do: "grid_table_row"
  defp name(%MDExPure.GridTableCell{}), do: "grid_table_cell"
  defp name(%MDExPure.Text{}), do: "text"
  defp name(%MDExPure.SoftBreak{}), do: "softbreak"
  defp name(%MDExPure.LineBreak{}), do: "linebreak"
  defp name(%MDExPure.Image{}), do: "image"
  defp name(%MDExPure.Link{}), do: "link"
  defp name(%MDExPure.Emph{}), do: "emph"
  defp name(%MDExPure.Strong{}), do: "strong"
  defp name(%MDExPure.Code{}), do: "code"
  defp name(%MDExPure.HtmlInline{}), do: "html_inline"
  defp name(%MDExPure.HeexInline{}), do: "heex_inline"
  defp name(%MDExPure.Raw{}), do: "raw"
  defp name(%MDExPure.Strikethrough{}), do: "strikethrough"
  defp name(%MDExPure.Highlight{}), do: "highlight"
  defp name(%MDExPure.Insert{}), do: "insert"
  defp name(%MDExPure.FrontMatter{}), do: "frontmatter"
  defp name(%MDExPure.TaskItem{}), do: "taskitem"
  defp name(%MDExPure.Superscript{}), do: "superscript"
  defp name(%MDExPure.FootnoteReference{}), do: "footnote_reference"
  defp name(%MDExPure.ShortCode{}), do: "shortcode"
  defp name(%MDExPure.MultilineBlockQuote{}), do: "multiline_block_quote"
  defp name(%MDExPure.Escaped{}), do: "escaped"
  defp name(%MDExPure.Math{}), do: "math"
  defp name(%MDExPure.MathBlock{}), do: "math_block"
  defp name(%MDExPure.WikiLink{}), do: "wikilink"
  defp name(%MDExPure.Underline{}), do: "underline"
  defp name(%MDExPure.Subscript{}), do: "subscript"
  defp name(%MDExPure.SpoileredText{}), do: "spoiler"
  defp name(%MDExPure.EscapedTag{}), do: "escaped_tag"
  defp name(%MDExPure.BlockId{}), do: "block_id"
  defp name(%module{}) when module in [MDExPure.CommentInline, MDExPure.MultilineComment], do: "comment"
  defp name(%MDExPure.Alert{}), do: "alert"
  defp name(%MDExPure.Callout{}), do: "callout"
  defp name(%MDExPure.CalloutTitle{}), do: "callout_title"
  defp name(%MDExPure.Subtext{}), do: "subtext"
  defp name(%MDExPure.BlockDirective{}), do: "block_directive"
end
