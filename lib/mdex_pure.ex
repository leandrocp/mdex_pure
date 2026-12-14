defmodule MDExPure do
  @moduledoc """
  A port of the Rust [comrak](https://crates.io/crates/comrak) Markdown parser and
  renderers to Elixir, without NIFs.

  The functions, options and node structs are the ones `MDExNative.Comrak` has,
  so [MDEx](https://hex.pm/packages/mdex) can use either package.

  Ported so far: CommonMark, with the parse and render options that apply to it,
  the GFM extensions (`strikethrough`, `table`, `autolink`, `tasklist`, `footnotes` and `tagfilter`),
  the options `front_matter_delimiter`, `header_id_prefix` and `header_id_prefix_in_href`,
  the extensions `alerts`, `shortcodes`, `phoenix_heex`, `subscript`, `superscript`, `highlight`, `insert`, `spoiler`,
  `underline`, `cjk_friendly_emphasis`, `greentext`, `subtext`, `multiline_block_quotes`, `description_lists`, `grid_table`, the three wikilink options and the four math options,
  and the four attribute options, as `parse_document/2`, `markdown_to_html/2` and `document_to_html/2`. The README lists the options
  that are read; the others, which includes the other extensions, are ignored.
  `anchorize/1` and `dangerous_url?/1` work; the remaining functions report
  `MDExPure.NotImplementedError`, and so do `markdown_to_html/2` and
  `document_to_html/2` when `sanitize:` is set, because the sanitizer is not ported yet.
  """

  alias MDExPure.Html
  alias MDExPure.NotImplementedError
  alias MDExPure.Parser.Blocks

  @comrak_version "1.4.0"

  @type markdown :: String.t()
  @type html :: String.t()
  @type xml :: String.t()

  @typedoc "Comrak options as `[extension: _, parse: _, render: _]`, each a keyword list or a map."
  @type options :: keyword() | map()

  @doc """
  The comrak release this version of mdex_pure matches.
  """
  @spec comrak_version() :: String.t()
  def comrak_version, do: @comrak_version

  @spec parse_document(markdown(), options()) :: {:ok, MDExPure.Document.t()} | {:error, Exception.t()}
  def parse_document(markdown, options \\ []) when is_binary(markdown), do: {:ok, Blocks.parse(markdown, options(options))}

  @spec markdown_to_html(markdown(), options()) :: {:ok, html()} | {:error, Exception.t()}
  def markdown_to_html(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- html_options(options), do: {:ok, markdown |> Blocks.parse(options) |> Html.format_document(options)}
  end

  @spec document_to_html(MDExPure.Document.t(), options()) :: {:ok, html()} | {:error, Exception.t()}
  def document_to_html(%MDExPure.Document{} = document, options \\ []) do
    with {:ok, options} <- html_options(options), do: {:ok, Html.format_document(document, options)}
  end

  @spec markdown_to_xml(markdown(), options()) :: {:ok, xml()} | {:error, Exception.t()}
  def markdown_to_xml(markdown, options \\ []) when is_binary(markdown), do: not_implemented(:markdown_to_xml, options)

  @spec document_to_xml(MDExPure.Document.t(), options()) :: {:ok, xml()} | {:error, Exception.t()}
  def document_to_xml(%MDExPure.Document{}, options \\ []), do: not_implemented(:document_to_xml, options)

  @spec document_to_commonmark(MDExPure.Document.t(), options()) :: {:ok, markdown()} | {:error, Exception.t()}
  def document_to_commonmark(%MDExPure.Document{}, options \\ []), do: not_implemented(:document_to_commonmark, options)

  @spec anchorize(String.t()) :: String.t()
  def anchorize(text) when is_binary(text), do: MDExPure.Anchorizer.new() |> MDExPure.Anchorizer.anchorize(text) |> elem(0)

  @spec dangerous_url?(String.t()) :: boolean()
  def dangerous_url?(url) when is_binary(url), do: Html.dangerous_url(url)

  @spec safe_html(html(), keyword()) :: html()
  def safe_html(html, options \\ []) when is_binary(html) and is_list(options), do: raise(NotImplementedError, function: {:safe_html, 2})

  defp not_implemented(name, _options), do: {:error, %NotImplementedError{function: {name, 2}}}

  defp html_options(options) do
    if Map.new(options)[:sanitize] in [nil, false], do: {:ok, options(options)}, else: not_implemented(:safe_html, options)
  end

  # Callers pass keyword lists (as to `MDExNative.Comrak`) or the maps MDEx builds.
  defp options(options) do
    options = Map.new(options)
    %{extension: group(options[:extension]), parse: group(options[:parse]), render: group(options[:render])}
  end

  defp group(nil), do: %{}
  defp group(group), do: Map.new(group)
end
