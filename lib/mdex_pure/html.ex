defmodule MDExPure.Html do
  @moduledoc false

  # comrak's HTML renderer (src/html.rs), with its function names. Output is
  # iodata; `lf` says whether the last byte written was a line feed, which is
  # what comrak's `cr` reads before it starts a block on a new line.

  alias MDExPure.Scanners

  @href_safe ~c"-_.+!*(),#@?=;:/,+$~abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

  @doc """
  Renders an `MDExPure.Document` to HTML.
  """
  def format_document(%MDExPure.Document{nodes: nodes}, options) do
    render = options.render

    context = %{
      unsafe: Map.get(render, :unsafe, false),
      escape: Map.get(render, :escape, false),
      hardbreaks: Map.get(render, :hardbreaks, false),
      sourcepos: Map.get(render, :sourcepos, false),
      github_pre_lang: Map.get(render, :github_pre_lang, false),
      full_info_string: Map.get(render, :full_info_string, false),
      gfm_quirks: Map.get(render, :gfm_quirks, false),
      relaxed_autolinks: Map.get(options.parse, :relaxed_autolinks, false)
    }

    {html, _lf} = render_nodes(nodes, {[], true}, context, false, nil)
    IO.iodata_to_binary(html)
  end

  # `tight` says whether a paragraph among `nodes` is written without its tags,
  # which is the case for the children of an item of a tight list.
  defp render_nodes(nodes, out, context, tight, parent) do
    {out, _previous} =
      Enum.reduce(nodes, {out, nil}, fn %module{} = node, {out, previous} ->
        {format_node(node, out, context, %{tight: tight, parent: parent, previous: previous}), module}
      end)

    out
  end

  defp format_node(%MDExPure.BlockQuote{} = node, out, context, _env) do
    out = out |> cr() |> write("<blockquote") |> render_sourcepos(node, context) |> write(">\n")
    node.nodes |> render_nodes(out, context, false, MDExPure.BlockQuote) |> cr() |> write("</blockquote>\n")
  end

  defp format_node(%MDExPure.List{} = node, out, context, _env) do
    {tag, start} =
      case node do
        %{list_type: :bullet} -> {"ul", []}
        %{start: 1} -> {"ol", []}
        %{start: start} -> {"ol", [" start=\"", Integer.to_string(start), "\""]}
      end

    out = out |> cr() |> write(["<", tag]) |> render_sourcepos(node, context) |> write([start, ">\n"])
    # Each item hands the list's tightness to its own children.
    node.nodes |> render_nodes(out, context, node.tight, MDExPure.List) |> write(["</", tag, ">\n"])
  end

  defp format_node(%MDExPure.ListItem{} = node, out, context, env) do
    out = out |> cr() |> write("<li") |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, env.tight, MDExPure.ListItem) |> write("</li>\n")
  end

  defp format_node(%MDExPure.Paragraph{} = node, out, context, %{tight: true, parent: MDExPure.ListItem} = env) do
    out = if env.previous == MDExPure.Paragraph, do: write(out, "\n"), else: out
    render_nodes(node.nodes, out, context, false, MDExPure.Paragraph)
  end

  defp format_node(%MDExPure.Paragraph{} = node, out, context, _env) do
    out = out |> cr() |> write("<p") |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDExPure.Paragraph) |> write("</p>\n")
  end

  defp format_node(%MDExPure.Heading{level: level} = node, out, context, _env) do
    level = Integer.to_string(level)
    out = out |> cr() |> write(["<h", level]) |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDExPure.Heading) |> write(["</h", level, ">\n"])
  end

  defp format_node(%MDExPure.CodeBlock{} = node, out, context, _env) do
    {pre_attributes, code_attributes} = code_block_attributes(node, context)

    out
    |> cr()
    |> write_opening_tag("pre", pre_attributes)
    |> write_opening_tag("code", code_attributes)
    |> escape(node.literal)
    |> write("</code></pre>\n")
  end

  defp format_node(%MDExPure.HtmlBlock{literal: literal}, out, context, _env) do
    out |> cr() |> raw_html(literal, context) |> cr()
  end

  defp format_node(%MDExPure.ThematicBreak{} = node, out, context, _env) do
    out |> cr() |> write("<hr") |> render_sourcepos(node, context) |> write(" />\n")
  end

  defp format_node(%MDExPure.Text{literal: literal}, out, _context, _env), do: escape(out, literal)

  defp format_node(%MDExPure.Code{literal: literal} = node, out, context, _env) do
    out |> write("<code") |> render_sourcepos(node, context) |> write(">") |> escape(literal) |> write("</code>")
  end

  defp format_node(%MDExPure.HtmlInline{literal: literal}, out, context, _env), do: raw_html(out, literal, context)

  defp format_node(%MDExPure.SoftBreak{} = node, out, %{hardbreaks: true} = context, _env) do
    out |> write("<br") |> render_sourcepos(node, context) |> write(" />\n")
  end

  defp format_node(%MDExPure.SoftBreak{}, out, _context, _env), do: write(out, "\n")

  defp format_node(%MDExPure.LineBreak{} = node, out, context, _env) do
    out |> write("<br") |> render_sourcepos(node, context) |> write(" />\n")
  end

  defp format_node(%MDExPure.Emph{} = node, out, context, _env) do
    out = out |> write("<em") |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDExPure.Emph) |> write("</em>")
  end

  # With `gfm_quirks`, a strong directly inside a strong writes no tags.
  defp format_node(%MDExPure.Strong{} = node, out, %{gfm_quirks: true} = context, %{parent: MDExPure.Strong}) do
    render_nodes(node.nodes, out, context, false, MDExPure.Strong)
  end

  defp format_node(%MDExPure.Strong{} = node, out, context, _env) do
    out = out |> write("<strong") |> render_sourcepos(node, context) |> write(">")
    node.nodes |> render_nodes(out, context, false, MDExPure.Strong) |> write("</strong>")
  end

  # With `relaxed_autolinks`, a link directly inside a link writes no tags.
  defp format_node(%MDExPure.Link{} = node, out, %{relaxed_autolinks: true} = context, %{parent: MDExPure.Link}) do
    render_nodes(node.nodes, out, context, false, MDExPure.Link)
  end

  defp format_node(%MDExPure.Link{} = node, out, context, _env) do
    out = out |> write("<a") |> render_sourcepos(node, context) |> write(" href=\"") |> url(node.url, context)
    out = if node.title == "", do: out, else: out |> write("\" title=\"") |> escape(node.title)
    out = write(out, "\">")
    node.nodes |> render_nodes(out, context, false, MDExPure.Link) |> write("</a>")
  end

  defp format_node(%MDExPure.Image{} = node, out, context, _env) do
    out = out |> write("<img") |> render_sourcepos(node, context) |> write(" src=\"") |> url(node.url, context) |> write("\" alt=\"")
    out = plain(node.nodes, out)
    out = if node.title == "", do: out, else: out |> write("\" title=\"") |> escape(node.title)
    write(out, "\" />")
  end

  defp format_node(%module{}, _out, _context, _env) do
    raise ArgumentError, "MDExPure cannot render #{inspect(module)} to HTML yet"
  end

  # The text of an image's description, which becomes its `alt`.
  defp plain(nodes, out) do
    Enum.reduce(nodes, out, fn
      %module{literal: literal}, out when module in [MDExPure.Text, MDExPure.Code, MDExPure.HtmlInline] -> escape(out, literal)
      %module{}, out when module in [MDExPure.LineBreak, MDExPure.SoftBreak] -> write(out, " ")
      %{nodes: nodes}, out -> plain(nodes, out)
      _node, out -> out
    end)
  end

  defp raw_html(out, literal, %{escape: true}), do: escape(out, literal)
  defp raw_html(out, literal, %{unsafe: true}), do: write(out, literal)
  defp raw_html(out, _literal, _context), do: write(out, "<!-- raw HTML omitted -->")

  defp url(out, url, context) do
    if context.unsafe or not dangerous_url(url), do: escape_href(out, url, context.relaxed_autolinks), else: out
  end

  @doc """
  Whether comrak leaves the URL out of `href` and `src` unless `render: [unsafe: true]` is set.
  """
  def dangerous_url(url), do: Scanners.dangerous_url(url) != nil

  # comrak keeps the attributes in a BTreeMap, so they are written sorted by name.
  defp code_block_attributes(%{info: info} = node, context) do
    {lang, meta} = split_info_string(info)

    lang_attributes =
      if(info == "", do: [], else: [if(context.github_pre_lang, do: {"lang", lang}, else: {"class", "language-" <> lang})]) ++
        if(info != "" and context.full_info_string and meta != "", do: [{"data-meta", meta}], else: [])

    sourcepos = if context.sourcepos, do: [{"data-sourcepos", sourcepos(node)}], else: []

    if context.github_pre_lang,
      do: {Enum.sort(lang_attributes ++ sourcepos), []},
      else: {sourcepos, Enum.sort(lang_attributes)}
  end

  defp split_info_string(info) do
    case :binary.match(info, [" ", "\t", "\n", "\v", "\f", "\r"]) do
      {pos, 1} -> {binary_part(info, 0, pos), info |> binary_part(pos, byte_size(info) - pos) |> ltrim()}
      :nomatch -> {info, ""}
    end
  end

  defp ltrim(<<byte, rest::binary>>) when byte in [?\s, ?\t, ?\n, ?\v, ?\f, ?\r], do: ltrim(rest)
  defp ltrim(binary), do: binary

  defp write_opening_tag(out, tag, attributes) do
    out = write(out, ["<", tag])
    out = Enum.reduce(attributes, out, fn {name, value}, out -> out |> write([" ", name, "=\""]) |> escape(value) |> write("\"") end)
    write(out, ">")
  end

  defp render_sourcepos(out, %{sourcepos: %{start: {line, _column}}} = node, %{sourcepos: true}) when line > 0 do
    write(out, [" data-sourcepos=\"", sourcepos(node), "\""])
  end

  defp render_sourcepos(out, _node, _context), do: out

  defp sourcepos(%{sourcepos: %{start: {start_line, start_column}, end: {end_line, end_column}}}) do
    "#{start_line}:#{start_column}-#{end_line}:#{end_column}"
  end

  ## Output

  defp cr({_html, true} = out), do: out
  defp cr({html, false}), do: {[html | "\n"], true}

  defp write({html, lf}, iodata) do
    case IO.iodata_length(iodata) do
      0 -> {html, lf}
      _ -> {[html | iodata], last_byte(iodata) == ?\n}
    end
  end

  defp last_byte(binary) when is_binary(binary), do: :binary.last(binary)
  defp last_byte(iodata), do: iodata |> IO.iodata_to_binary() |> :binary.last()

  @doc """
  Escapes text for HTML, as iodata.
  """
  def escape({html, lf}, ""), do: {html, lf}
  def escape({html, _lf}, text), do: {[html | escape(text)], :binary.last(text) == ?\n}

  def escape(text) do
    case :binary.match(text, ["\"", "&", "<", ">", <<0>>]) do
      :nomatch -> text
      _found -> escape(text, text, 0, 0, [])
    end
  end

  for {byte, escaped} <- [{?", "&quot;"}, {?&, "&amp;"}, {?<, "&lt;"}, {?>, "&gt;"}, {0, "\u{FFFD}"}] do
    defp escape(<<unquote(byte), rest::binary>>, text, start, length, acc) do
      escape(rest, text, start + length + 1, 0, [acc, binary_part(text, start, length) | unquote(escaped)])
    end
  end

  defp escape(<<_byte, rest::binary>>, text, start, length, acc), do: escape(rest, text, start, length + 1, acc)
  defp escape(<<>>, text, start, length, acc), do: [acc | binary_part(text, start, length)]

  # An IPv6 host is written as it is, then every byte outside comrak's
  # HREF_SAFE set is percent-encoded, apart from `&` and `'`.
  defp escape_href(out, url, relaxed_ipv6) do
    prefix = if(relaxed_ipv6, do: Scanners.ipv6_relaxed_url_start(url), else: Scanners.ipv6_url_start(url)) || 0
    rest = binary_part(url, prefix, byte_size(url) - prefix)
    out |> write(binary_part(url, 0, prefix)) |> write(escape_href(rest, rest, 0, 0, []))
  end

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
