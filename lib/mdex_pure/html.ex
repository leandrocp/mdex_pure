defmodule MDExPure.Html do
  @moduledoc false

  alias MDExPure.Anchorizer
  alias MDExPure.CodeBraces
  alias MDExPure.Lumis
  alias MDExPure.Makeup
  alias MDExPure.Parser.Callouts
  alias MDExPure.Sanitizer
  alias MDExPure.Scanners
  alias MDExPure.Strings

  @href_safe ~c"-_.+!*(),#@?=;:/,+$~abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
  @filtered_tags ~w(title textarea style xmp iframe noembed noframes script plaintext)
  @leaves [
    MDEx.FrontMatter,
    MDEx.CodeBlock,
    MDEx.HtmlBlock,
    MDEx.HeexBlock,
    MDEx.ThematicBreak,
    MDEx.FootnoteReference,
    MDEx.Text,
    MDEx.SoftBreak,
    MDEx.LineBreak,
    MDEx.Code,
    MDEx.HtmlInline,
    MDEx.HeexInline,
    MDEx.Raw,
    MDEx.ShortCode,
    MDEx.Math,
    MDEx.MathBlock
  ]

  @escaped_tags ["|", "~", "~~", "==", "++"]

  @marker_stops [MDEx.List, MDEx.ListItem, MDEx.TaskItem, MDEx.DescriptionList, MDEx.DescriptionItem]
  @labelled_containers [MDEx.BlockQuote, MDEx.MultilineBlockQuote, MDEx.Table, MDEx.Callout, MDEx.Alert] ++
                         [
                           MDEx.DescriptionTerm,
                           MDEx.DescriptionDetails,
                           MDEx.Subtext,
                           MDEx.BlockDirective,
                           MDEx.ListItem,
                           MDEx.TaskItem
                         ]

  @typedoc "The comrak options."
  @type options :: MDEx.Options.t()

  @typedoc "The makeup or Lumis highlighter, and whether it highlights inline code."
  @type highlighter :: %{makeup: Makeup.t(), inline_code: boolean()} | %{lumis: Lumis.t(), inline_code: boolean()}

  @typedoc "The unit of the column widths of a grid table."
  @type width_unit :: :percent | :ch

  @typedoc "The markup of an alert: GitHub's `div` or an `aside`."
  @type alert_style :: :specific | :semantic

  @typedoc "The HTML written so far: iodata built with improper lists."
  @type output :: iolist()

  @typedoc "The footnote definitions opened, the last one with its backreferences written, and the heading ids taken."
  @type footnotes :: {footnote_ix :: non_neg_integer(), written :: non_neg_integer(), anchorizer :: Anchorizer.t() | nil}

  @typedoc "The output, whether its last byte is a line feed, and the footnote state."
  @type out :: {html :: output(), lf :: boolean(), footnotes :: footnotes()}

  @typep context :: %{
           required(:unsafe) => boolean(),
           required(:escape) => boolean(),
           required(:hardbreaks) => boolean(),
           required(:sourcepos) => boolean(),
           required(:github_pre_lang) => boolean(),
           required(:full_info_string) => boolean(),
           required(:gfm_quirks) => boolean(),
           required(:compact) => boolean(),
           required(:escaped_char_spans) => boolean(),
           required(:figure_with_caption) => boolean(),
           required(:grid_table_widths) => boolean(),
           required(:grid_table_width_unit) => width_unit(),
           required(:math_code) => boolean(),
           required(:relaxed_autolinks) => boolean(),
           required(:tasklist_classes) => boolean(),
           required(:tagfilter) => boolean(),
           required(:alert_style) => alert_style(),
           required(:attributes) => boolean(),
           required(:header_id_prefix) => binary() | nil,
           required(:header_id_prefix_in_href) => boolean(),
           required(:block_ids) => block_ids() | nil,
           required(:tight_paragraphs) => boolean(),
           required(:highlighter) => highlighter() | nil,
           required(:image_url_rewriter) => binary() | nil,
           required(:link_url_rewriter) => binary() | nil,
           optional(:footnote_definition) => MDEx.FootnoteDefinition.t(),
           optional(:table_alignments) => [MDExPure.Parser.Table.alignment()],
           optional(:grid_alignments) => column_alignments()
         }

  @typep block_ids :: {marker :: binary() | nil, owned :: MapSet.t(binary()), id :: binary() | nil}

  @typep env :: %{
           tight: boolean(),
           parent: module() | nil,
           previous: module() | nil,
           previous_node: MDExPure.ast_node() | nil,
           next: module() | nil,
           following: [MDExPure.ast_node()]
         }
  @typep column_alignments :: tuple()
  @typep attribute :: {name :: binary(), value :: binary()}
  @typep written_id :: binary() | {:heading, id :: binary()}
  @typep heading_anchor :: {id :: binary(), text :: binary()}

  @typep span_node ::
           MDEx.Highlight.t()
           | MDEx.Insert.t()
           | MDEx.Subscript.t()
           | MDEx.Superscript.t()
           | MDEx.Underline.t()
           | MDEx.SpoileredText.t()

  @typep attributed_node :: MDEx.Heading.t() | MDEx.Code.t() | MDEx.Link.t() | MDEx.Image.t()

  @doc """
  Renders an `MDExPure.Document` to HTML.
  """
  @spec format_document(MDExPure.Document.t(), options(), highlighter() | nil) :: {:ok, MDExPure.html()} | {:error, MDEx.SyntaxHighlightError.t()}
  def format_document(%MDExPure.Document{nodes: nodes}, options, highlighter) do
    if match?(%{makeup: _makeup}, highlighter), do: Makeup.start()
    render = options.render

    context = %{
      unsafe: Map.get(render, :unsafe, false),
      escape: Map.get(render, :escape, false),
      hardbreaks: Map.get(render, :hardbreaks, false),
      sourcepos: Map.get(render, :sourcepos, false),
      github_pre_lang: Map.get(render, :github_pre_lang, false),
      full_info_string: Map.get(render, :full_info_string, false),
      gfm_quirks: Map.get(render, :gfm_quirks, false),
      compact: Map.get(render, :compact_html, false),
      escaped_char_spans: Map.get(render, :escaped_char_spans, false),
      figure_with_caption: Map.get(render, :figure_with_caption, false),
      grid_table_widths: Map.get(render, :grid_table_widths, false),
      grid_table_width_unit: Map.get(render, :grid_table_width_unit, :percent),
      math_code: Map.get(options.extension, :math_code, false),
      relaxed_autolinks: Map.get(options.parse, :relaxed_autolinks, false),
      tasklist_classes: Map.get(options.render, :tasklist_classes, false),
      tagfilter: Map.get(options.extension, :tagfilter, false) and Map.get(render, :unsafe, false) and not Map.get(render, :escape, false),
      alert_style: Map.get(render, :alert_style, :specific),
      attributes: Map.get(render, :attributes, false) and Map.get(render, :unsafe, false),
      header_id_prefix: Map.get(options.extension, :header_id_prefix),
      header_id_prefix_in_href: Map.get(options.extension, :header_id_prefix_in_href, false),
      image_url_rewriter: Map.get(options.extension, :image_url_rewriter),
      link_url_rewriter: Map.get(options.extension, :link_url_rewriter),
      block_ids: if(Map.get(options.extension, :ofm_block_ids, false) and block_id?(nodes), do: {trailing_marker(nodes), MapSet.new(), nil}),
      tight_paragraphs: false,
      highlighter: highlighter
    }

    anchorizer = if context.header_id_prefix, do: reserve_written_ids(nodes, context)
    {html, _lf, _state} = nodes |> render_nodes({[], true, {0, 0, anchorizer}}, context, false, nil) |> finish(context)
    html = IO.iodata_to_binary(html)
    html = if options.sanitize in [nil, false], do: html, else: Sanitizer.clean(html, sanitize_options(options.sanitize, highlighter))
    html = if Map.get(options.extension, :phoenix_heex, false), do: CodeBraces.escape(html), else: html
    {:ok, CodeBraces.unescape_entities(html)}
  catch
    {:lumis_error, reason} -> {:error, %MDEx.SyntaxHighlightError{message: "Lumis failed to highlight a code block.\n\n#{reason}\n\n"}}
  end

  @spec sanitize_options(:clean | map(), highlighter() | nil) :: :clean | map()
  defp sanitize_options(sanitize, %{lumis: lumis}), do: Lumis.sanitize_options(sanitize, lumis)
  defp sanitize_options(sanitize, _highlighter), do: sanitize

  @spec render_nodes([MDExPure.ast_node()], out(), context(), boolean(), module() | nil) :: out()
  defp render_nodes(nodes, out, context, tight, parent), do: render_nodes(nodes, out, context, tight, parent, nil, nil)

  @spec render_nodes([MDExPure.ast_node()], out(), context(), boolean(), module() | nil, module() | nil, MDExPure.ast_node() | nil) :: out()
  defp render_nodes([%module{} = node | rest], out, context, tight, parent, previous, previous_node) do
    out = render_node(node, rest, out, context, tight, parent, previous, previous_node)
    render_nodes(rest, out, context, tight, parent, if(module == MDEx.MultilineComment, do: previous, else: module), node)
  end

  defp render_nodes([], out, _context, _tight, _parent, _previous, _previous_node), do: out

  @compile {:inline, render_node: 8}
  @spec render_node(
          MDExPure.ast_node(),
          [MDExPure.ast_node()],
          out(),
          context(),
          boolean(),
          module() | nil,
          module() | nil,
          MDExPure.ast_node() | nil
        ) ::
          out()
  defp render_node(node, rest, out, context, tight, parent, previous, previous_node) do
    next =
      case rest do
        [%next{} | _] -> next
        [] -> nil
      end

    env = %{tight: context.tight_paragraphs, parent: parent, previous: previous, previous_node: previous_node, next: next, following: rest}
    inner = %{enter_block(context, node, rest == []) | tight_paragraphs: tight or match?(%MDEx.DescriptionTerm{}, node)}
    out = format_node(node, out, inner, env)
    render_leaf_children(node, out, %{context | tight_paragraphs: inner.tight_paragraphs})
  end

  @spec render_leaf_children(MDExPure.ast_node(), out(), context()) :: out()
  defp render_leaf_children(%{__struct__: module, nodes: [_child | _rest] = nodes}, out, context) when module in @leaves,
    do: render_nodes(nodes, out, context, false, module)

  defp render_leaf_children(_node, out, _context), do: out

  @spec format_node(MDExPure.ast_node(), out(), context(), env()) :: out()
  defp format_node(%module{} = node, out, context, _env) when module in [MDEx.BlockQuote, MDEx.MultilineBlockQuote] do
    out = out |> cr(context) |> write("<blockquote") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">") |> lf(context)
    node.nodes |> render_nodes(out, context, false, module) |> cr(context) |> write("</blockquote>") |> lf(context)
  end

  defp format_node(%MDEx.BlockDirective{} = node, out, context, _env) do
    out =
      out
      |> cr(context)
      |> write("<div class=\"")
      |> escape(node.info)
      |> write("\"")
      |> render_block_id(context)
      |> render_sourcepos(node, context)
      |> write(">")

    node.nodes |> render_nodes(out, context, false, MDEx.BlockDirective) |> cr(context) |> write("</div>") |> lf(context)
  end

  defp format_node(%MDEx.Alert{alert_type: alert_type, title: title} = node, out, context, _env) do
    {tag, class, title_class} =
      case context.alert_style do
        :specific -> {"div", "markdown-alert markdown-alert-#{alert_type}", "markdown-alert-title"}
        :semantic -> {"aside", "admonition #{alert_type}", "admonition-title"}
      end

    out =
      out
      |> cr(context)
      |> write(["<", tag, " class=\"", class, "\""])
      |> render_block_id(context)
      |> render_sourcepos(node, context)
      |> write(">")
      |> lf(context)
      |> write(["<p class=\"", title_class, "\">"])
      |> escape(title || String.capitalize(Atom.to_string(alert_type)))
      |> write("</p>")
      |> lf(context)

    node.nodes |> render_nodes(out, context, false, MDEx.Alert) |> cr(context) |> write(["</", tag, ">"]) |> lf(context)
  end

  defp format_node(%MDEx.Callout{} = node, out, context, _env) do
    metadata = if node.metadata, do: [" data-callout-metadata=\"", escape(node.metadata), "\""], else: []

    out =
      out
      |> cr(context)
      |> write(["<div class=\"callout\" data-callout=\"", escape(node.callout_type), "\"", metadata])
      |> write([" data-callout-fold=\"", Atom.to_string(node.fold), "\""])
      |> render_block_id(context)
      |> render_sourcepos(node, context)
      |> write(">")
      |> lf(context)

    out =
      case node.nodes do
        [%MDEx.CalloutTitle{} | _] ->
          out

        _ ->
          out
          |> write(["<div class=\"callout-title\">", escape(Callouts.default_title(node.callout_type)), "</div>"])
          |> lf(context)
          |> write("<div class=\"callout-content\">")
          |> lf(context)
      end

    node.nodes
    |> render_nodes(out, context, false, MDEx.Callout)
    |> cr(context)
    |> write("</div>")
    |> lf(context)
    |> write("</div>")
    |> lf(context)
  end

  defp format_node(%MDEx.CalloutTitle{} = node, out, context, _env) do
    out = out |> write("<div class=\"callout-title\"") |> render_sourcepos(node, context) |> write(">") |> lf(context)

    node.nodes
    |> render_nodes(out, context, false, MDEx.CalloutTitle)
    |> cr(context)
    |> write("</div>")
    |> lf(context)
    |> write("<div class=\"callout-content\">")
    |> lf(context)
  end

  defp format_node(%MDEx.List{} = node, out, context, _env) do
    {tag, start} =
      case node do
        %{list_type: :bullet} -> {"ul", []}
        %{start: 1} -> {"ol", []}
        %{start: start} -> {"ol", [" start=\"", Integer.to_string(start), "\""]}
      end

    class = if node.is_task_list and context.tasklist_classes, do: " class=\"contains-task-list\"", else: []
    out = out |> cr(context) |> write(["<", tag, class]) |> render_sourcepos(node, context) |> write([start, ">"]) |> lf(context)
    node.nodes |> render_nodes(out, context, node.tight, MDEx.List) |> write(["</", tag, ">"]) |> lf(context)
  end

  defp format_node(%MDEx.ListItem{} = node, out, context, _env) do
    out = out |> cr(context) |> write("<li") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDEx.ListItem) |> write("</li>") |> lf(context)
  end

  defp format_node(%MDEx.TaskItem{} = node, out, context, %{parent: MDEx.List}) do
    class = if context.tasklist_classes, do: " class=\"task-list-item\"", else: []

    out =
      out
      |> cr(context)
      |> write(["<li", class])
      |> render_block_id(context)
      |> render_sourcepos(node, context)
      |> write(">")
      |> write_checkbox(node, context, false)

    node.nodes |> render_nodes(out, context, false, MDEx.ListItem) |> write("</li>") |> lf(context)
  end

  defp format_node(%MDEx.TaskItem{} = node, out, context, _env) do
    node.nodes |> render_nodes(write_checkbox(out, node, context, true), context, false, MDEx.TaskItem)
  end

  defp format_node(%MDEx.DescriptionList{} = node, out, context, _env) do
    out = out |> cr(context) |> write("<dl") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">") |> lf(context)
    node.nodes |> render_nodes(out, context, false, MDEx.DescriptionList) |> write("</dl>") |> lf(context)
  end

  defp format_node(%MDEx.DescriptionItem{} = node, out, context, _env) do
    render_nodes(node.nodes, out, context, node.tight, MDEx.DescriptionItem)
  end

  defp format_node(%MDEx.DescriptionTerm{} = node, out, context, _env) do
    out = out |> write("<dt") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDEx.DescriptionTerm) |> write("</dt>") |> lf(context)
  end

  defp format_node(%MDEx.DescriptionDetails{} = node, out, context, _env) do
    out = out |> write("<dd") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDEx.DescriptionDetails) |> write("</dd>") |> lf(context)
  end

  defp format_node(%MDEx.Paragraph{} = node, out, context, %{parent: MDEx.CalloutTitle}) do
    render_nodes(node.nodes, out, context, false, MDEx.Paragraph)
  end

  defp format_node(%MDEx.Paragraph{} = node, out, context, %{tight: true} = env) do
    out = if env.previous == MDEx.Paragraph, do: write(out, "\n"), else: out
    render_nodes(node.nodes, out, context, false, MDEx.Paragraph)
  end

  defp format_node(%MDEx.Paragraph{} = node, out, context, %{parent: MDEx.FootnoteDefinition, next: nil}) do
    out = out |> cr(context) |> write("<p") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">")

    {_written, out} =
      node.nodes |> render_nodes(out, context, false, MDEx.Paragraph) |> write(" ") |> put_footnote_backref(context.footnote_definition, context)

    out |> write("</p>") |> lf(context)
  end

  defp format_node(%MDEx.Paragraph{} = node, out, context, _env) do
    out = out |> cr(context) |> write("<p") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDEx.Paragraph) |> write("</p>") |> lf(context)
  end

  defp format_node(%MDEx.FootnoteDefinition{name: name} = node, {html, lf, {footnote_ix, written, anchorizer}}, context, _env) do
    out = {html, lf, {footnote_ix + 1, written, anchorizer}}

    out =
      if footnote_ix == 0,
        do:
          out
          |> write("<section")
          |> render_sourcepos(node, context)
          |> write(" class=\"footnotes\" data-footnotes>")
          |> lf(context)
          |> write("<ol>")
          |> lf(context),
        else: out

    out =
      out
      |> write("<li")
      |> render_sourcepos(node, context)
      |> write(" id=\"fn-")
      |> escape_href(name, context.relaxed_autolinks)
      |> write("\">")
      |> cr(context)

    out = render_nodes(node.nodes, out, Map.put(context, :footnote_definition, node), false, MDEx.FootnoteDefinition)

    case put_footnote_backref(out, node, context) do
      {true, out} -> out |> lf(context) |> write("</li>") |> lf(context)
      {false, out} -> out |> write("</li>") |> lf(context)
    end
  end

  defp format_node(%MDEx.FootnoteReference{name: name, ix: ix} = node, out, context, _env) do
    out
    |> write("<sup")
    |> render_sourcepos(node, context)
    |> write(" class=\"footnote-ref\"><a href=\"#fn-")
    |> escape_href(name, context.relaxed_autolinks)
    |> write("\" id=\"")
    |> escape_href(footnote_ref_id(node), context.relaxed_autolinks)
    |> write(["\" data-footnote-ref>", Integer.to_string(ix || 0), "</a></sup>"])
  end

  defp format_node(%MDEx.Heading{level: level} = node, out, context, _env) do
    level = Integer.to_string(level)
    {out, anchor} = out |> cr(context) |> write(["<h", level]) |> write_heading_id(node, context)
    written = if context.header_id_prefix || match?(%{block_ids: {_marker, _owned, id}} when id != nil, context), do: ["id"], else: []

    out =
      out
      |> render_block_id(context)
      |> render_sourcepos(node, context)
      |> write_attributes(node, context.attributes, written, context)
      |> write(">")

    node.nodes
    |> render_nodes(out, context, false, MDEx.Heading)
    |> write_heading_anchor(anchor, context)
    |> write(["</h", level, ">"])
    |> lf(context)
  end

  defp format_node(%MDEx.Subtext{} = node, out, context, _env) do
    out = out |> cr(context) |> write("<p><sub") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDEx.Subtext) |> write("</sub></p>") |> lf(context)
  end

  defp format_node(%MDEx.CodeBlock{} = node, out, %{highlighter: %{lumis: lumis}} = context, env) do
    {pre_attributes, _code_attributes} = code_block_attributes(node, context)
    {lang, meta} = split_info_string(node.info)

    if context.math_code and lang == "math" do
      format_node(node, out, %{context | highlighter: nil}, env)
    else
      meta = if context.full_info_string, do: meta, else: ""

      case Lumis.highlight_block(node.literal, lang, meta, pre_attributes, lumis) do
        {:ok, {html, nil}} -> out |> cr(context) |> write(html) |> lf(context)
        {:ok, {html, close_tag}} -> out |> cr(context) |> write(html) |> lf(context) |> write(close_tag) |> lf(context)
        {:error, reason} -> throw({:lumis_error, reason})
      end
    end
  end

  defp format_node(%MDEx.CodeBlock{} = node, out, context, _env) do
    {pre_attributes, code_attributes} = code_block_attributes(node, context)
    {lang, _meta} = split_info_string(node.info)
    highlighter = if context.math_code and lang == "math", do: nil, else: context.highlighter
    {pre_attributes, code} = highlight(node.literal, lang, pre_attributes, highlighter)

    out
    |> cr(context)
    |> write_opening_tag("pre", Enum.sort(pre_attributes))
    |> write_opening_tag("code", code_attributes)
    |> write(code)
    |> write("</code></pre>")
    |> lf(context)
  end

  defp format_node(%MDEx.MathBlock{literal: literal} = node, out, context, _env) do
    out
    |> cr(context)
    |> write("<div data-math-style=\"display\"")
    |> render_sourcepos(node, context)
    |> write(">")
    |> lf(context)
    |> escape(literal)
    |> write("</div>")
    |> lf(context)
  end

  defp format_node(%MDEx.Math{literal: literal, dollar_math: dollar_math, display_math: display_math} = node, out, context, _env) do
    tag = if dollar_math, do: "span", else: "code"

    out
    |> write(["<", tag, " data-math-style=\"", if(display_math, do: "display", else: "inline"), "\""])
    |> render_sourcepos(node, context)
    |> write(">")
    |> escape(literal)
    |> write(["</", tag, ">"])
  end

  defp format_node(%MDEx.HtmlBlock{literal: literal}, out, %{tagfilter: true} = context, _env) do
    [first | tags] = :binary.split(literal, "<", [:global])
    filtered = for tag <- tags, do: [if(filtered_tag?(tag), do: "&lt;", else: "<"), tag]
    out |> cr(context) |> write(IO.iodata_to_binary([first | filtered])) |> cr(context)
  end

  defp format_node(%MDEx.HtmlBlock{literal: literal}, out, context, env) do
    out |> cr_beside(env.previous, context, env) |> raw_html(literal, context) |> cr_beside(next_block(env.following), context, env)
  end

  defp format_node(%MDEx.ThematicBreak{} = node, out, context, _env) do
    out |> cr(context) |> write("<hr") |> render_sourcepos(node, context) |> write(" />") |> lf(context)
  end

  defp format_node(%MDEx.Table{nodes: rows, alignments: alignments} = node, out, context, _env) do
    out = out |> cr(context) |> write("<table") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">") |> lf(context)

    out = render_nodes(rows, out, Map.put(context, :table_alignments, alignments), false, MDEx.Table)
    out = if match?([_, _ | _], rows), do: out |> cr(context) |> write("</tbody>") |> lf(context), else: out
    out |> cr(context) |> write("</table>") |> lf(context)
  end

  defp format_node(%MDEx.GridTable{nodes: rows, columns: columns} = node, out, context, _env) do
    out = out |> cr(context) |> write("<table") |> render_block_id(context) |> render_sourcepos(node, context) |> write(">")
    out = if context.grid_table_widths, do: render_colgroup(out, columns, context), else: out
    alignments = columns |> Enum.map(& &1.alignment) |> List.to_tuple()
    out = lf(out, context)

    rows
    |> render_nodes(out, Map.put(context, :grid_alignments, alignments), false, MDEx.GridTable)
    |> cr(context)
    |> write("</table>")
    |> lf(context)
  end

  defp format_node(%MDEx.TableRow{} = row, out, context, env) do
    render_table_row(row, out, context, Map.get(context, :table_alignments, []), match?(%MDEx.TableRow{header: true}, env.previous_node))
  end

  defp format_node(%MDEx.GridTableRow{} = row, out, context, env) do
    render_grid_table_row(row, out, context, Map.get(context, :grid_alignments, {}), env)
  end

  defp format_node(%MDEx.LinkReferenceDefinition{}, out, _context, _env), do: out
  defp format_node(%MDEx.FrontMatter{}, out, _context, _env), do: out
  defp format_node(%module{}, out, _context, _env) when module in [MDEx.CommentInline, MDEx.MultilineComment, MDEx.BlockId], do: out

  defp format_node(%MDEx.Text{literal: literal}, out, _context, _env), do: escape(out, literal)
  defp format_node(%MDEx.ShortCode{emoji: emoji}, out, _context, _env), do: write(out, emoji)

  defp format_node(%MDEx.Code{literal: literal} = node, out, %{highlighter: %{lumis: lumis, inline_code: true}} = context, env) do
    case inline_code_language(literal, node.attrs) do
      {code, lang} ->
        case Lumis.highlight_inline(code, lang, inline_code_attributes(node, context), lumis) do
          {:ok, html} -> write(out, html)
          {:error, reason} -> throw({:lumis_error, reason})
        end

      nil ->
        format_node(node, out, %{context | highlighter: nil}, env)
    end
  end

  defp format_node(%MDEx.Code{literal: literal} = node, out, %{highlighter: %{inline_code: true} = highlighter} = context, env) do
    case inline_code_language(literal, node.attrs) do
      {code, lang} ->
        {attributes, code} = highlight(code, lang, inline_code_attributes(node, context), highlighter)
        out |> write_opening_tag("code", attributes) |> write(code) |> write("</code>")

      nil ->
        format_node(node, out, %{context | highlighter: nil}, env)
    end
  end

  defp format_node(%MDEx.Code{literal: literal} = node, out, context, _env) do
    out
    |> write("<code")
    |> render_sourcepos(node, context)
    |> write_attributes(node, context.attributes, [], context)
    |> write(">")
    |> escape(literal)
    |> write("</code>")
  end

  defp format_node(%MDEx.HtmlInline{literal: <<?<, tag::binary>> = literal}, out, %{tagfilter: true}, _env),
    do: if(filtered_tag?(tag), do: write(out, "&lt;" <> tag), else: write(out, literal))

  defp format_node(%MDEx.HtmlInline{literal: literal}, out, context, _env), do: raw_html(out, literal, context)
  defp format_node(%MDEx.HeexInline{literal: literal}, out, context, _env), do: raw_html(out, literal, context)
  defp format_node(%MDEx.Raw{literal: literal}, out, _context, _env), do: write(out, literal)

  defp format_node(%MDEx.HeexBlock{literal: literal}, out, context, env) do
    out |> cr_beside(env.previous, context, env) |> raw_html(literal, context) |> cr_beside(next_block(env.following), context, env)
  end

  defp format_node(%MDEx.SoftBreak{} = node, out, %{hardbreaks: true} = context, _env) do
    out |> write("<br") |> render_sourcepos(node, context) |> write(" />") |> lf(context)
  end

  defp format_node(%MDEx.SoftBreak{}, out, _context, _env), do: write(out, "\n")

  defp format_node(%MDEx.LineBreak{} = node, out, context, _env) do
    out |> write("<br") |> render_sourcepos(node, context) |> write(" />") |> lf(context)
  end

  defp format_node(%MDEx.Escaped{} = node, out, %{escaped_char_spans: true} = context, _env) do
    out = out |> write("<span data-escaped-char") |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDEx.Escaped) |> write("</span>")
  end

  defp format_node(%MDEx.Escaped{} = node, out, context, _env), do: render_nodes(node.nodes, out, context, false, MDEx.Escaped)

  defp format_node(%MDEx.Emph{} = node, out, context, _env) do
    out = out |> write("<em") |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDEx.Emph) |> write("</em>")
  end

  defp format_node(%MDEx.Strikethrough{} = node, out, context, _env) do
    out = out |> write("<del") |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDEx.Strikethrough) |> write("</del>")
  end

  defp format_node(%MDEx.Highlight{} = node, out, context, _env), do: format_span(node, out, context, "<mark", ">", "</mark>")
  defp format_node(%MDEx.Insert{} = node, out, context, _env), do: format_span(node, out, context, "<ins", ">", "</ins>")
  defp format_node(%MDEx.Subscript{} = node, out, context, _env), do: format_span(node, out, context, "<sub", ">", "</sub>")
  defp format_node(%MDEx.Superscript{} = node, out, context, _env), do: format_span(node, out, context, "<sup", ">", "</sup>")
  defp format_node(%MDEx.Underline{} = node, out, context, _env), do: format_span(node, out, context, "<u", ">", "</u>")

  defp format_node(%MDEx.SpoileredText{} = node, out, context, _env),
    do: format_span(node, out, context, "<span", " class=\"spoiler\">", "</span>")

  defp format_node(%MDEx.EscapedTag{literal: literal} = node, out, context, _env) when literal not in @escaped_tags do
    render_nodes(node.nodes, escape(out, literal), context, false, MDEx.Text)
  end

  defp format_node(%MDEx.EscapedTag{literal: literal} = node, out, context, _env) do
    node.nodes |> render_nodes(write(out, literal), context, false, MDEx.EscapedTag) |> write(literal)
  end

  defp format_node(%MDEx.Strong{} = node, out, %{gfm_quirks: true} = context, %{parent: MDEx.Strong}) do
    render_nodes(node.nodes, out, context, false, MDEx.Strong)
  end

  defp format_node(%MDEx.Strong{} = node, out, context, _env) do
    out = out |> write("<strong") |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDEx.Strong) |> write("</strong>")
  end

  defp format_node(%MDEx.Link{} = node, out, %{relaxed_autolinks: true} = context, %{parent: MDEx.Link}) do
    render_nodes(node.nodes, out, context, false, MDEx.Link)
  end

  defp format_node(%MDEx.Link{} = node, out, context, _env) do
    out = out |> write("<a") |> render_sourcepos(node, context) |> write(" href=\"") |> url(node.url, context.link_url_rewriter, context)
    out = if node.title == "", do: out, else: out |> write("\" title=\"") |> escape(node.title)

    out =
      out |> write("\"") |> write_attributes(node, context.unsafe, if(node.title == "", do: ["href"], else: ["href", "title"]), context) |> write(">")

    node.nodes |> render_nodes(out, context, false, MDEx.Link) |> write("</a>")
  end

  defp format_node(%MDEx.WikiLink{} = node, out, context, _env) do
    out =
      out |> write("<a") |> render_sourcepos(node, context) |> write(" href=\"") |> url(node.url, nil, context) |> write("\" data-wikilink=\"true\">")

    node.nodes |> render_nodes(out, context, false, MDEx.WikiLink) |> write("</a>")
  end

  defp format_node(%MDEx.Image{} = node, out, context, _env) do
    out = if context.figure_with_caption, do: write(out, "<figure>"), else: out

    out =
      out
      |> write("<img")
      |> render_sourcepos(node, context)
      |> write(" src=\"")
      |> url(node.url, context.image_url_rewriter, context)
      |> write("\" alt=\"")

    out = plain(node.nodes, out)
    out = if node.title == "", do: out, else: out |> write("\" title=\"") |> escape(node.title)

    out =
      out
      |> write("\"")
      |> write_attributes(node, context.unsafe, if(node.title == "", do: ["src", "alt"], else: ["src", "alt", "title"]), context)
      |> write(" />")

    cond do
      not context.figure_with_caption -> out
      node.title == "" -> write(out, "</figure>")
      true -> out |> write("<figcaption>") |> escape(node.title) |> write("</figcaption></figure>")
    end
  end

  defp format_node(%module{} = node, out, context, _env) when module in [MDExPure.Document, MDEx.Document],
    do: render_nodes(node.nodes, out, context, false, MDExPure.Document)

  defp format_node(%module{}, _out, _context, _env) do
    raise ArgumentError, "MDExPure cannot render #{inspect(module)} to HTML yet"
  end

  @spec render_table_row(MDEx.TableRow.t(), out(), context(), [MDExPure.Parser.Table.alignment()], boolean()) :: out()
  defp render_table_row(%MDEx.TableRow{header: header, nodes: cells} = row, out, context, alignments, previous_header) do
    out = cr(out, context)

    out =
      cond do
        header -> out |> write("<thead>") |> lf(context)
        previous_header -> out |> write("<tbody>") |> lf(context)
        true -> out
      end

    out = out |> write("<tr") |> render_sourcepos(row, context) |> write(">")
    tag = if header, do: "th", else: "td"

    render_cell = fn cell, alignment, out ->
      out = out |> cr(context) |> write(["<", tag]) |> render_sourcepos(cell, context) |> write([render_alignment(alignment), ">"])
      cell.nodes |> render_nodes(out, enter_block(context, cell, false), false, MDEx.TableCell) |> write(["</", tag, ">"])
    end

    out = render_row_children(cells, out, context, alignments, MDEx.TableRow, nil, nil, render_cell)

    out = out |> cr(context) |> write("</tr>")
    if header, do: out |> cr(context) |> write("</thead>"), else: out
  end

  @spec render_colgroup(out(), [MDEx.GridTableColumn.t()], context()) :: out()
  defp render_colgroup(out, columns, context) do
    total = columns |> Enum.map(& &1.width) |> Enum.sum()

    columns
    |> Enum.reduce(out |> lf(context) |> write("<colgroup>"), fn %{width: width}, out ->
      width = if context.grid_table_width_unit == :ch, do: [Integer.to_string(width), "ch"], else: [percent(width, total), "%"]
      out |> lf(context) |> write(["<col style=\"width:", width, "\" />"])
    end)
    |> lf(context)
    |> write("</colgroup>")
  end

  @spec percent(width :: non_neg_integer(), total :: non_neg_integer()) :: binary()
  defp percent(_width, 0), do: "NaN"

  defp percent(width, total) do
    percent = round(width * 10_000.0 / total) / 100.0
    if percent == trunc(percent), do: Integer.to_string(trunc(percent)), else: Float.to_string(percent)
  end

  @spec render_grid_table_row(MDEx.GridTableRow.t(), out(), context(), column_alignments(), env()) :: out()
  defp render_grid_table_row(%MDEx.GridTableRow{section: section, nodes: cells} = row, out, context, alignments, env) do
    {section_tag, tag} =
      case section do
        :head -> {"thead", "th"}
        :body -> {"tbody", "td"}
        :foot -> {"tfoot", "td"}
      end

    out = cr(out, context)
    out = if match?(%MDEx.GridTableRow{section: ^section}, env.previous_node), do: out, else: out |> write(["<", section_tag, ">"]) |> lf(context)
    out = out |> write("<tr") |> render_sourcepos(row, context) |> write(">")

    render_cell = fn cell, _alignment, out ->
      alignment = if cell.column < tuple_size(alignments), do: elem(alignments, cell.column), else: :none
      out = out |> cr(context) |> write(["<", tag]) |> render_sourcepos(cell, context)
      out = if cell.colspan > 1, do: write(out, [" colspan=\"", Integer.to_string(cell.colspan), "\""]), else: out
      out = if cell.rowspan > 1, do: write(out, [" rowspan=\"", Integer.to_string(cell.rowspan), "\""]), else: out
      out = write(out, [render_alignment(alignment), ">"])

      cell.nodes
      |> render_nodes(out, %{enter_block(context, cell, false) | tight_paragraphs: match?([_only], cell.nodes)}, false, MDEx.GridTableCell)
      |> write(["</", tag, ">"])
    end

    out = render_row_children(cells, out, context, [], MDEx.GridTableRow, nil, nil, render_cell)

    out = out |> cr(context) |> write("</tr>")

    case env.following do
      [%MDEx.GridTableRow{section: ^section} | _] -> out
      _ -> out |> cr(context) |> write(["</", section_tag, ">"])
    end
  end

  @spec render_row_children(
          [MDExPure.ast_node()],
          out(),
          context(),
          [MDExPure.Parser.Table.alignment()],
          MDEx.TableRow | MDEx.GridTableRow,
          module() | nil,
          MDExPure.ast_node() | nil,
          (MDEx.TableCell.t() | MDEx.GridTableCell.t(), MDExPure.Parser.Table.alignment(), out() -> out())
        ) :: out()
  defp render_row_children([], out, _context, _alignments, _row, _previous, _previous_node, _render_cell), do: out

  defp render_row_children([%module{} = child | rest], out, context, alignments, row, previous, previous_node, render_cell) do
    {alignment, alignments} =
      case alignments do
        [alignment | alignments] -> {alignment, alignments}
        [] -> {:none, []}
      end

    out =
      case {row, child} do
        {MDEx.TableRow, %MDEx.TableCell{}} -> render_cell.(child, alignment, out)
        {MDEx.GridTableRow, %MDEx.GridTableCell{}} -> render_cell.(child, alignment, out)
        _other -> render_node(child, rest, out, context, false, row, previous, previous_node)
      end

    previous = if module == MDEx.MultilineComment, do: previous, else: module
    render_row_children(rest, out, context, alignments, row, previous, child, render_cell)
  end

  @spec render_alignment(MDExPure.Parser.Table.alignment()) :: binary() | []
  defp render_alignment(:left), do: " align=\"left\""
  defp render_alignment(:right), do: " align=\"right\""
  defp render_alignment(:center), do: " align=\"center\""
  defp render_alignment(:none), do: []

  @spec format_span(span_node(), out(), context(), binary(), binary(), binary()) :: out()
  defp format_span(%module{} = node, out, context, open, open_end, close) do
    out = out |> write(open) |> render_sourcepos(node, context) |> write(open_end)
    node.nodes |> render_nodes(out, context, false, module) |> write(close)
  end

  @spec plain([MDExPure.ast_node()], out()) :: out()
  defp plain(nodes, out) do
    Enum.reduce(nodes, out, fn
      %MDEx.EscapedTag{literal: literal, nodes: nodes}, out when literal not in @escaped_tags ->
        plain(nodes, escape(out, literal))

      %MDEx.EscapedTag{literal: literal, nodes: nodes}, out ->
        nodes |> plain(escape(out, literal)) |> escape(literal)

      %module{literal: literal} = node, out when module in [MDEx.Text, MDEx.Code, MDEx.HtmlInline, MDEx.Math] ->
        node |> leaf_children() |> plain(escape(out, literal))

      %module{} = node, out when module in [MDEx.LineBreak, MDEx.SoftBreak] ->
        node |> leaf_children() |> plain(write(out, " "))

      %MDEx.ShortCode{emoji: emoji} = node, out ->
        node |> leaf_children() |> plain(escape(out, emoji))

      %{nodes: nodes}, out ->
        plain(nodes, out)

      _node, out ->
        out
    end)
  end

  @spec leaf_children(MDExPure.ast_node()) :: [MDExPure.ast_node()]
  defp leaf_children(%{nodes: nodes}), do: nodes
  defp leaf_children(_node), do: []

  @spec filtered_tag?(binary()) :: boolean()
  defp filtered_tag?(<<?/, name::binary>>), do: filtered_name?(name)
  defp filtered_tag?(name), do: filtered_name?(name)

  @spec filtered_name?(binary()) :: boolean()
  defp filtered_name?(name) do
    Enum.any?(@filtered_tags, fn tag ->
      size = byte_size(tag)

      case name do
        <<start::binary-size(^size), next, rest::binary>> ->
          String.downcase(start, :ascii) == tag and (next in ~c" \t\n\r>" or (next == ?/ and match?(<<?>, _::binary>>, rest)))

        _ ->
          false
      end
    end)
  end

  @spec raw_html(out(), binary(), context()) :: out()
  defp raw_html(out, literal, %{escape: true}), do: escape(out, literal)
  defp raw_html(out, literal, %{unsafe: true}), do: write(out, literal)
  defp raw_html(out, _literal, _context), do: write(out, "<!-- raw HTML omitted -->")

  @spec url(out(), binary(), rewriter :: binary() | nil, context()) :: out()
  defp url(out, url, rewriter, context) do
    cond do
      not context.unsafe and dangerous_url(url) -> out
      rewriter == nil -> escape_href(out, url, context.relaxed_autolinks)
      true -> escape_href(out, :binary.replace(rewriter, "{@url}", url, [:global]), context.relaxed_autolinks)
    end
  end

  @doc """
  Whether comrak leaves the URL out of `href` and `src` unless `render: [unsafe: true]` is set.
  """
  @spec dangerous_url(binary()) :: boolean()
  def dangerous_url(url), do: Scanners.dangerous_url(url) != nil

  @spec code_block_attributes(MDEx.CodeBlock.t(), context()) :: {pre :: [attribute()], code :: [attribute()]}
  defp code_block_attributes(%{info: info} = node, context) do
    {lang, meta} = split_info_string(info)

    lang_attributes =
      if(info == "", do: [], else: [if(context.github_pre_lang, do: {"lang", lang}, else: {"class", "language-" <> lang})]) ++
        if(info != "" and context.full_info_string and meta != "", do: [{"data-meta", meta}], else: []) ++
        if(context.math_code and lang == "math", do: [{"data-math-style", "display"}], else: [])

    sourcepos = if context.sourcepos, do: [{"data-sourcepos", sourcepos(node)}], else: []

    {pre_attributes, code_attributes} = if context.github_pre_lang, do: {lang_attributes ++ sourcepos, []}, else: {sourcepos, lang_attributes}
    authored = if context.attributes, do: authored_attributes(node.attrs), else: []
    pre_attributes = Enum.reduce(authored, Map.new(pre_attributes), fn {name, value}, attributes -> Map.put_new(attributes, name, value) end)

    {Enum.sort(pre_attributes), Enum.sort(code_attributes)}
  end

  @spec inline_code_attributes(MDEx.Code.t(), context()) :: [attribute()]
  defp inline_code_attributes(node, %{sourcepos: sourcepos?} = context) do
    authored = if context.unsafe, do: authored_attributes(node.attrs), else: []
    authored = Enum.reject(authored, fn {name, _value} -> sourcepos? and String.downcase(name, :ascii) == "data-sourcepos" end)

    case node.sourcepos do
      %{start: {line, _column}} when sourcepos? and line > 0 -> [{"data-sourcepos", sourcepos(node)} | authored]
      _ -> authored
    end
  end

  @spec highlight(code :: binary(), lang :: binary(), [attribute()], highlighter() | nil) :: {[attribute()], iodata()}
  defp highlight(code, _lang, attributes, nil), do: {attributes, escape(code)}

  defp highlight(code, lang, attributes, %{makeup: makeup}) do
    case Makeup.highlight(code, lang, makeup) do
      {:ok, html} -> {add_class(attributes, makeup.css_class), html}
      :error -> {attributes, escape(code)}
    end
  end

  @spec add_class([attribute()], String.t()) :: [attribute()]
  defp add_class(attributes, class) do
    case List.keyfind(attributes, "class", 0) do
      {"class", authored} -> List.keyreplace(attributes, "class", 0, {"class", class <> " " <> authored})
      nil -> [{"class", class} | attributes]
    end
  end

  @spec inline_code_language(binary(), MDEx.Attributes.t() | nil) :: {code :: binary(), lang :: binary()} | nil
  defp inline_code_language(literal, attrs) do
    %{classes: classes, pairs: pairs} = attrs || %MDEx.Attributes{}

    language =
      Enum.find_value(classes, fn class -> if match?("language-" <> _, class), do: String.replace_prefix(class, "language-", "") end) ||
        Enum.find_value(pairs, fn {name, value} -> if name == "data-language", do: value end)

    cond do
      "nohighlight" in classes or "no-highlight" in classes -> nil
      language in [nil, ""] -> split_language_suffix(literal)
      true -> {literal, language}
    end
  end

  @spec split_language_suffix(binary()) :: {code :: binary(), lang :: binary()} | nil
  defp split_language_suffix(literal) do
    case Regex.run(~r/\A(.+)\{:([a-zA-Z0-9_+#-][a-zA-Z0-9_+#.-]*)\}\z/s, literal, capture: :all_but_first) do
      [code, lang] -> {code, lang}
      nil -> nil
    end
  end

  @spec authored_attributes(MDEx.Attributes.t() | nil) :: [attribute()]
  defp authored_attributes(nil), do: []

  defp authored_attributes(%MDEx.Attributes{id: id, classes: classes, pairs: pairs}) do
    if(id, do: [{"id", id}], else: []) ++
      if(classes == [], do: [], else: [{"class", Enum.join(classes, " ")}]) ++
      Enum.filter(pairs, fn {name, _value} -> attribute_name?(name) end)
  end

  @spec attribute_name?(binary()) :: boolean()
  defp attribute_name?(<<first, rest::binary>>) when first in ?a..?z or first in ?A..?Z or first == ?_ or first == ?: do
    for(<<byte <- rest>>, byte not in ?a..?z and byte not in ?A..?Z and byte not in ?0..?9 and byte not in ~c"-_:.", do: byte) == []
  end

  defp attribute_name?(_name), do: false

  @spec write_attributes(out(), attributed_node(), boolean(), written :: [binary()], context()) :: out()
  defp write_attributes(out, %{attrs: attrs}, true, written, context) do
    written = if context.sourcepos, do: ["data-sourcepos" | written], else: written

    attrs
    |> authored_attributes()
    |> Enum.reject(fn {name, _value} -> String.downcase(name, :ascii) in written end)
    |> Enum.reduce(out, fn {name, value}, out -> out |> write([" ", name, "=\""]) |> escape(value) |> write("\"") end)
  end

  defp write_attributes(out, _node, false, _written, _context), do: out

  @spec split_info_string(binary()) :: {lang :: binary(), meta :: binary()}
  defp split_info_string(info) do
    case :binary.match(info, [" ", "\t", "\n", "\r"]) do
      {pos, 1} -> {binary_part(info, 0, pos), info |> binary_part(pos, byte_size(info) - pos) |> Strings.ltrim_slice()}
      :nomatch -> {info, ""}
    end
  end

  @spec write_opening_tag(out(), binary(), [attribute()]) :: out()
  defp write_opening_tag(out, tag, attributes) do
    out = write(out, ["<", tag])
    out = Enum.reduce(attributes, out, fn {name, value}, out -> out |> write([" ", name, "=\""]) |> escape(value) |> write("\"") end)
    write(out, ">")
  end

  @spec render_sourcepos(out(), MDExPure.ast_node(), context()) :: out()
  defp render_sourcepos(out, %{sourcepos: %{start: {line, _column}}} = node, %{sourcepos: true}) when line > 0 do
    write(out, [" data-sourcepos=\"", sourcepos(node), "\""])
  end

  defp render_sourcepos(out, _node, _context), do: out

  @spec render_block_id(out(), context()) :: out()
  defp render_block_id(out, %{block_ids: {_marker, _owned, id}}) when id != nil, do: out |> write(" id=\"^") |> escape(id) |> write("\"")
  defp render_block_id(out, _context), do: out

  @spec enter_block(context(), MDExPure.ast_node(), last :: boolean()) :: context()
  defp enter_block(%{block_ids: {parent_marker, owned, _id}} = context, %module{nodes: nodes}, last) do
    marker = if last and module not in @marker_stops, do: parent_marker, else: trailing_marker(nodes)
    excluded = module == MDEx.Heading and context.header_id_prefix != nil
    id = if marker != nil and not excluded and not MapSet.member?(owned, marker), do: marker
    owned = if marker != nil and module in @labelled_containers, do: MapSet.put(owned, marker), else: owned
    %{context | block_ids: {marker, owned, id}}
  end

  defp enter_block(context, _node, _last), do: context

  @spec trailing_marker([MDExPure.ast_node()]) :: binary() | nil
  defp trailing_marker([]), do: nil

  defp trailing_marker(nodes) do
    case List.last(nodes) do
      %MDEx.BlockId{name: name} -> name
      %module{} when module in @marker_stops -> nil
      %{nodes: nodes} -> trailing_marker(nodes)
      _leaf -> nil
    end
  end

  @spec block_id?([MDExPure.ast_node()]) :: boolean()
  defp block_id?(nodes) do
    Enum.any?(nodes, fn
      %MDEx.BlockId{} -> true
      %{nodes: nodes} -> block_id?(nodes)
      _leaf -> false
    end)
  end

  @spec written_block_ids([MDExPure.ast_node()], context()) :: [written_id()]
  defp written_block_ids(_nodes, %{block_ids: nil}), do: []

  defp written_block_ids(nodes, %{block_ids: {marker, _owned, _id}} = context),
    do: written_block_ids(nodes, context, if(marker, do: ["^" <> marker], else: []))

  @spec written_block_ids([MDExPure.ast_node()], context(), [written_id()]) :: [written_id()]
  defp written_block_ids([%{nodes: children} = node | rest], context, ids) do
    %{block_ids: {_marker, _owned, id}} = entered = enter_block(context, node, rest == [])
    ids = if id, do: ["^" <> id | ids], else: ids
    written_block_ids(rest, context, written_block_ids(children, entered, ids))
  end

  defp written_block_ids([_leaf | rest], context, ids), do: written_block_ids(rest, context, ids)
  defp written_block_ids([], _context, ids), do: ids

  @spec footnote_ref_id(MDEx.FootnoteReference.t()) :: binary()
  defp footnote_ref_id(%{name: name, ref_num: ref_num}) when is_integer(ref_num) and ref_num > 1, do: "fnref-#{name}-#{ref_num}"
  defp footnote_ref_id(%{name: name}), do: "fnref-#{name}"

  @spec reserve_written_ids([MDExPure.ast_node()], context()) :: Anchorizer.t()
  defp reserve_written_ids(nodes, %{header_id_prefix: prefix} = context) do
    nodes
    |> written_ids(context, written_block_ids(nodes, context))
    |> Enum.reduce(Anchorizer.new(), fn
      {:heading, id}, anchorizer ->
        Anchorizer.reserve(anchorizer, id)

      id, anchorizer ->
        if String.starts_with?(id, prefix), do: Anchorizer.reserve(anchorizer, String.replace_prefix(id, prefix, "")), else: anchorizer
    end)
  end

  @spec written_ids(MDExPure.ast_node() | [MDExPure.ast_node()], context(), [written_id()]) :: [written_id()]
  defp written_ids(%MDEx.Heading{attrs: %{id: id}, nodes: nodes}, %{attributes: true} = context, ids) when is_binary(id),
    do: written_ids(nodes, context, [{:heading, id} | ids])

  defp written_ids(%{attrs: %{id: id}} = node, %{attributes: true} = context, ids) when is_binary(id),
    do: written_ids(Map.get(node, :nodes, []), context, [id | ids])

  defp written_ids(nodes, context, ids) when is_list(nodes), do: Enum.reduce(nodes, ids, &written_ids(&1, context, &2))

  defp written_ids(%MDEx.FootnoteDefinition{name: name, nodes: nodes}, context, ids) do
    written_ids(nodes, context, [IO.iodata_to_binary(["fn-" | href_escaped(name, context.relaxed_autolinks)]) | ids])
  end

  defp written_ids(%MDEx.FootnoteReference{} = node, context, ids) do
    [node |> footnote_ref_id() |> href_escaped(context.relaxed_autolinks) |> IO.iodata_to_binary() | ids]
  end

  defp written_ids(%{nodes: nodes}, context, ids), do: written_ids(nodes, context, ids)
  defp written_ids(_node, _context, ids), do: ids

  @spec write_heading_id(out(), MDEx.Heading.t(), context()) :: {out(), heading_anchor() | nil}
  defp write_heading_id(out, _node, %{header_id_prefix: nil}), do: {out, nil}

  defp write_heading_id({html, lf, {footnote_ix, written, anchorizer}}, node, %{header_id_prefix: prefix} = context) do
    text = node.nodes |> collect_text([]) |> IO.iodata_to_binary()

    {id, anchorizer} =
      case node.attrs do
        %{id: id} when is_binary(id) and context.attributes -> {id, anchorizer}
        _ -> Anchorizer.anchorize(anchorizer, text)
      end

    out = {html, lf, {footnote_ix, written, anchorizer}} |> write(" id=\"") |> escape(prefix) |> escape(id) |> write("\"")
    {out, {id, text}}
  end

  @spec write_heading_anchor(out(), heading_anchor() | nil, context()) :: out()
  defp write_heading_anchor(out, nil, _context), do: out

  defp write_heading_anchor(out, {id, text}, context) do
    out
    |> write("<a href=\"#")
    |> escape(if(context.header_id_prefix_in_href, do: context.header_id_prefix, else: ""))
    |> escape(id)
    |> write("\" aria-label=\"Link to heading '")
    |> escape(text)
    |> write("'\" data-heading-content=\"")
    |> escape(text)
    |> write("\" class=\"anchor\"></a>")
  end

  @spec collect_text(MDExPure.ast_node() | [MDExPure.ast_node()], iolist()) :: iolist()
  defp collect_text(nodes, text) when is_list(nodes), do: Enum.reduce(nodes, text, &collect_text/2)
  defp collect_text(%MDEx.Text{literal: literal}, text), do: [text | literal]
  defp collect_text(%module{literal: literal}, text) when module in [MDEx.Code, MDEx.Math, MDEx.MathBlock], do: [text | literal]
  defp collect_text(%module{}, text) when module in [MDEx.SoftBreak, MDEx.LineBreak], do: [text | " "]
  defp collect_text(%MDEx.EscapedTag{literal: literal}, text) when literal not in @escaped_tags, do: [text | literal]
  defp collect_text(%MDEx.EscapedTag{literal: literal, nodes: nodes}, text), do: [collect_text(nodes, [text | literal]) | literal]
  defp collect_text(%{nodes: nodes}, text), do: collect_text(nodes, text)
  defp collect_text(_node, text), do: text

  @spec put_footnote_backref(out(), MDEx.FootnoteDefinition.t(), context()) :: {written? :: boolean(), out()}
  defp put_footnote_backref({_html, _lf, {footnote_ix, written, _anchorizer}} = out, _definition, _context) when written >= footnote_ix,
    do: {false, out}

  defp put_footnote_backref({html, lf, {footnote_ix, _written, anchorizer}}, %{name: name, total_references: total_references}, context) do
    out =
      Enum.reduce(1..total_references//1, {html, lf, {footnote_ix, footnote_ix, anchorizer}}, fn ref_num, out ->
        {space, suffix, superscript} =
          if ref_num > 1, do: {" ", "-#{ref_num}", "<sup class=\"footnote-ref\">#{ref_num}</sup>"}, else: {"", "", ""}

        out
        |> write([space, "<a href=\"#fnref-"])
        |> escape_href(name, context.relaxed_autolinks)
        |> write([
          suffix,
          "\" class=\"footnote-backref\" data-footnote-backref data-footnote-backref-idx=\"#{footnote_ix}#{suffix}\" aria-label=\"Back to reference #{footnote_ix}#{suffix}\">↩",
          superscript,
          "</a>"
        ])
      end)

    {true, out}
  end

  @spec finish(out(), context()) :: out()
  defp finish({_html, _lf, {0, _written, _anchorizer}} = out, _context), do: out
  defp finish(out, context), do: out |> write("</ol>") |> lf(context) |> write("</section>") |> lf(context)

  @spec write_checkbox(out(), MDEx.TaskItem.t(), context(), sourcepos? :: boolean()) :: out()
  defp write_checkbox(out, node, context, sourcepos?) do
    out = write(out, "<input type=\"checkbox\"")
    out = if sourcepos?, do: render_sourcepos(out, node, context), else: out
    class = if context.tasklist_classes, do: " class=\"task-list-item-checkbox\"", else: []
    checked = if node.marker == "", do: [], else: " checked=\"\""
    write(out, [class, checked, " disabled=\"\" /> "])
  end

  @spec sourcepos(MDExPure.ast_node()) :: binary()
  defp sourcepos(%{sourcepos: %{start: {start_line, start_column}, end: {end_line, end_column}}}) do
    "#{start_line}:#{start_column}-#{end_line}:#{end_column}"
  end

  @spec cr(out(), context()) :: out()
  defp cr(out, %{compact: true}), do: out
  defp cr(out, _context), do: ensure_lf(out)

  @spec lf(out(), context()) :: out()
  defp lf(out, %{compact: true}), do: out
  defp lf({html, _lf, footnotes}, _context), do: {[html | "\n"], true, footnotes}

  @spec ensure_lf(out()) :: out()
  defp ensure_lf({_html, true, _footnotes} = out), do: out
  defp ensure_lf({html, false, footnotes}), do: {[html | "\n"], true, footnotes}

  @spec cr_beside(out(), sibling :: module() | nil, context(), env()) :: out()
  defp cr_beside(out, MDEx.Paragraph, _context, %{tight: true}), do: ensure_lf(out)
  defp cr_beside(out, _sibling, context, _env), do: cr(out, context)

  @spec next_block([MDExPure.ast_node()]) :: module() | nil
  defp next_block([%MDEx.MultilineComment{} | rest]), do: next_block(rest)
  defp next_block([%module{} | _rest]), do: module
  defp next_block([]), do: nil

  @spec write(out(), iodata()) :: out()
  defp write({html, lf, footnotes}, iodata) do
    case IO.iodata_length(iodata) do
      0 -> {html, lf, footnotes}
      _ -> {[html | iodata], last_byte(iodata) == ?\n, footnotes}
    end
  end

  @spec last_byte(iodata()) :: byte()
  defp last_byte(binary) when is_binary(binary), do: :binary.last(binary)
  defp last_byte(iodata), do: iodata |> IO.iodata_to_binary() |> :binary.last()

  @doc """
  Escapes text for HTML, as iodata.
  """
  @spec escape(out(), binary()) :: out()
  def escape({_html, _lf, _footnotes} = out, ""), do: out
  def escape({html, _lf, footnotes}, text), do: {[html | escape(text)], :binary.last(text) == ?\n, footnotes}

  @spec escape(binary()) :: iodata()
  def escape(text) do
    case :binary.match(text, ["\"", "&", "<", ">", <<0>>]) do
      :nomatch -> text
      _found -> escape(text, text, 0, 0, [])
    end
  end

  @doc """
  Escapes `"`, `&`, `'`, `/`, `<` and `>` in `html`, as the v_htmlescape crate does for
  `escape_content` in mdex_native's `safe_html`, as iodata.
  """
  @spec escape_content(binary()) :: iolist()
  def escape_content(html), do: escape_content(html, [])

  @spec escape_content(binary(), iolist()) :: iolist()
  for {byte, escaped} <- [{?", "&quot;"}, {?&, "&amp;"}, {?', "&#x27;"}, {?/, "&#x2f;"}, {?<, "&lt;"}, {?>, "&gt;"}] do
    defp escape_content(<<unquote(byte), rest::binary>>, acc), do: escape_content(rest, [acc | unquote(escaped)])
  end

  defp escape_content(<<byte, rest::binary>>, acc), do: escape_content(rest, [acc, byte])
  defp escape_content(<<>>, acc), do: acc

  @spec escape(rest :: binary(), text :: binary(), start :: non_neg_integer(), length :: non_neg_integer(), acc :: iolist()) :: iolist()
  for {byte, escaped} <- [{?", "&quot;"}, {?&, "&amp;"}, {?<, "&lt;"}, {?>, "&gt;"}, {0, "\u{FFFD}"}] do
    defp escape(<<unquote(byte), rest::binary>>, text, start, length, acc) do
      escape(rest, text, start + length + 1, 0, [acc, binary_part(text, start, length) | unquote(escaped)])
    end
  end

  defp escape(<<_byte, rest::binary>>, text, start, length, acc), do: escape(rest, text, start, length + 1, acc)
  defp escape(<<>>, text, start, length, acc), do: [acc | binary_part(text, start, length)]

  @spec escape_href(out(), binary(), relaxed_ipv6 :: boolean()) :: out()
  defp escape_href(out, url, relaxed_ipv6), do: write(out, href_escaped(url, relaxed_ipv6))

  @spec href_escaped(binary(), relaxed_ipv6 :: boolean()) :: iolist()
  defp href_escaped(url, relaxed_ipv6) do
    prefix = if(relaxed_ipv6, do: Scanners.ipv6_relaxed_url_start(url), else: Scanners.ipv6_url_start(url)) || 0
    rest = binary_part(url, prefix, byte_size(url) - prefix)
    [binary_part(url, 0, prefix) | escape_href(rest, rest, 0, 0, [])]
  end

  @spec escape_href(rest :: binary(), url :: binary(), start :: non_neg_integer(), length :: non_neg_integer(), acc :: iolist()) :: iolist()
  defp escape_href(<<byte, rest::binary>>, url, start, length, acc) when byte in @href_safe do
    escape_href(rest, url, start, length + 1, acc)
  end

  defp escape_href(<<?%, high, low, rest::binary>>, url, start, length, acc)
       when (high in ?0..?9 or high in ?a..?f or high in ?A..?F) and (low in ?0..?9 or low in ?a..?f or low in ?A..?F) do
    escape_href(rest, url, start, length + 3, acc)
  end

  defp escape_href(<<byte, rest::binary>>, url, start, length, acc) do
    escaped =
      case byte do
        ?& -> "&amp;"
        ?' -> "&#x27;"
        0 -> "%EF%BF%BD"
        byte -> "%" <> Base.encode16(<<byte>>)
      end

    escape_href(rest, url, start + length + 1, 0, [acc, binary_part(url, start, length) | escaped])
  end

  defp escape_href(<<>>, url, start, length, acc), do: [acc | binary_part(url, start, length)]
end
