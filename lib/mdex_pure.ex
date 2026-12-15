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
  `underline`, `cjk_friendly_emphasis`, `greentext`, `subtext`, `multiline_block_quotes`, `description_lists`, `grid_table`, `ofm_callouts`, `ofm_comments`, `inline_footnotes`, `ofm_block_ids`, `block_directive`, the two URL rewriters, the three wikilink options and the four math options,
  and the four attribute options, as `parse_document/2`, `markdown_to_html/2`, `document_to_html/2`, `markdown_to_xml/2`, `document_to_xml/2` and `document_to_commonmark/2`.
  `MDExPure.Options` documents and validates every option; an unknown option or a value of the
  wrong type returns `{:error, %NimbleOptions.ValidationError{}}`.
  `anchorize/1` and `dangerous_url?/1` work; `safe_html/2` reports
  `MDExPure.NotImplementedError`, and so do `markdown_to_html/2` and
  `document_to_html/2` when `sanitize:` is set, because the sanitizer is not ported yet.
  """

  alias MDExPure.Html
  alias MDExPure.NotImplementedError
  alias MDExPure.Parser.Blocks
  alias MDExPure.Xml

  @comrak_version "1.4.0"

  @type markdown :: String.t()
  @type html :: String.t()
  @type xml :: String.t()

  @typedoc "The options of `MDExPure.Options`, as a keyword list or a map, with each group a keyword list or a map."
  @type options :: MDExPure.Options.t() | map()

  @typedoc "One group of comrak options by name, with every option of the group set."
  @type option_group :: %{optional(atom()) => term()}

  @typedoc "The options as the parser and the renderer read them: every group as a map."
  @type normalized_options :: %{extension: option_group(), parse: option_group(), render: option_group()}

  @typedoc "A node of a document: the `MDExPure.Document` or one of the blocks and inlines under it."
  @type ast_node ::
          MDExPure.Document.t()
          | MDExPure.FrontMatter.t()
          | MDExPure.BlockQuote.t()
          | MDExPure.List.t()
          | MDExPure.ListItem.t()
          | MDExPure.DescriptionList.t()
          | MDExPure.DescriptionItem.t()
          | MDExPure.DescriptionTerm.t()
          | MDExPure.DescriptionDetails.t()
          | MDExPure.CodeBlock.t()
          | MDExPure.HtmlBlock.t()
          | MDExPure.Paragraph.t()
          | MDExPure.Heading.t()
          | MDExPure.ThematicBreak.t()
          | MDExPure.FootnoteDefinition.t()
          | MDExPure.FootnoteReference.t()
          | MDExPure.Table.t()
          | MDExPure.TableRow.t()
          | MDExPure.TableCell.t()
          | MDExPure.GridTable.t()
          | MDExPure.GridTableRow.t()
          | MDExPure.GridTableCell.t()
          | MDExPure.Text.t()
          | MDExPure.TaskItem.t()
          | MDExPure.SoftBreak.t()
          | MDExPure.LineBreak.t()
          | MDExPure.Code.t()
          | MDExPure.HtmlInline.t()
          | MDExPure.Raw.t()
          | MDExPure.Emph.t()
          | MDExPure.Strong.t()
          | MDExPure.Strikethrough.t()
          | MDExPure.Highlight.t()
          | MDExPure.Insert.t()
          | MDExPure.Superscript.t()
          | MDExPure.Link.t()
          | MDExPure.Image.t()
          | MDExPure.ShortCode.t()
          | MDExPure.Math.t()
          | MDExPure.MathBlock.t()
          | MDExPure.MultilineBlockQuote.t()
          | MDExPure.Escaped.t()
          | MDExPure.WikiLink.t()
          | MDExPure.Underline.t()
          | MDExPure.Subscript.t()
          | MDExPure.SpoileredText.t()
          | MDExPure.Subtext.t()
          | MDExPure.EscapedTag.t()
          | MDExPure.Alert.t()
          | MDExPure.BlockId.t()
          | MDExPure.LinkReferenceDefinition.t()
          | MDExPure.CommentInline.t()
          | MDExPure.MultilineComment.t()
          | MDExPure.Callout.t()
          | MDExPure.CalloutTitle.t()
          | MDExPure.BlockDirective.t()
          | MDExPure.HeexBlock.t()
          | MDExPure.HeexInline.t()

  @doc """
  The comrak release this version of mdex_pure matches.
  """
  @spec comrak_version() :: String.t()
  def comrak_version, do: @comrak_version

  @spec parse_document(markdown(), options()) :: {:ok, MDExPure.Document.t()} | {:error, Exception.t()}
  def parse_document(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- options(options, [:budget]), do: {:ok, Blocks.parse(markdown, options)}
  end

  @spec markdown_to_html(markdown(), options()) :: {:ok, html()} | {:error, Exception.t()}
  def markdown_to_html(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- options(options, [:sanitize, :budget]), do: {:ok, markdown |> Blocks.parse(options) |> Html.format_document(options)}
  end

  @spec document_to_html(MDExPure.Document.t(), options()) :: {:ok, html()} | {:error, Exception.t()}
  def document_to_html(%MDExPure.Document{} = document, options \\ []) do
    with {:ok, options} <- options(options, [:sanitize]), do: {:ok, Html.format_document(document, options)}
  end

  @spec markdown_to_xml(markdown(), options()) :: {:ok, xml()} | {:error, Exception.t()}
  def markdown_to_xml(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- options(options, [:budget]), do: {:ok, markdown |> Blocks.parse(options) |> Xml.format_document(options)}
  end

  @spec document_to_xml(MDExPure.Document.t(), options()) :: {:ok, xml()} | {:error, Exception.t()}
  def document_to_xml(%MDExPure.Document{} = document, options \\ []) do
    with {:ok, options} <- options(options, []), do: {:ok, Xml.format_document(document, options)}
  end

  @spec document_to_commonmark(MDExPure.Document.t(), options()) :: {:ok, markdown()} | {:error, Exception.t()}
  def document_to_commonmark(%MDExPure.Document{} = document, options \\ []) do
    with {:ok, options} <- options(options, []), do: {:ok, MDExPure.CommonMark.format_document(document, options)}
  end

  @spec anchorize(String.t()) :: String.t()
  def anchorize(text) when is_binary(text), do: MDExPure.Anchorizer.new() |> MDExPure.Anchorizer.anchorize(text) |> elem(0)

  @spec dangerous_url?(String.t()) :: boolean()
  def dangerous_url?(url) when is_binary(url), do: Html.dangerous_url(url)

  @spec safe_html(html(), keyword()) :: html()
  def safe_html(html, options \\ []) when is_binary(html) and is_list(options), do: raise(NotImplementedError, function: {:safe_html, 2})

  @spec not_implemented(atom()) :: {:error, NotImplementedError.t()}
  defp not_implemented(name), do: {:error, %NotImplementedError{function: {name, 2}}}

  @spec options(options(), [:sanitize | :budget]) ::
          {:ok, normalized_options()} | {:error, NimbleOptions.ValidationError.t() | NotImplementedError.t()}
  defp options(options, unported) do
    with {:ok, validated} <- MDExPure.Options.validate(options),
         nil <- Enum.find(unported, &set?(&1, validated)) do
      {:ok, normalize(validated)}
    else
      :sanitize -> not_implemented(:safe_html)
      :budget -> {:error, %NotImplementedError{option: :budget}}
      {:error, _error} = error -> error
    end
  end

  @spec set?(:sanitize | :budget, MDExPure.Options.t()) :: boolean()
  defp set?(:sanitize, validated), do: Keyword.fetch!(validated, :sanitize) not in [nil, false]
  defp set?(:budget, validated), do: validated |> Keyword.fetch!(:budget) |> Enum.any?(fn {_limit, value} -> value not in [nil, 0] end)

  @spec normalize(keyword()) :: normalized_options()
  defp normalize(validated) do
    %{
      extension: Map.new(Keyword.fetch!(validated, :extension)),
      parse: Map.new(Keyword.fetch!(validated, :parse)),
      render: Map.new(Keyword.fetch!(validated, :render))
    }
  end
end
