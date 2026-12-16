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
  wrong type returns `{:error, %NimbleOptions.ValidationError{}}`. Every function takes the
  `%MDExPure.Options{}` that `MDExPure.Options.validate/1` returns without checking it again.
  Markdown that is not valid UTF-8 returns `{:error, %MDExPure.InvalidInputError{reason: :invalid_utf8}}`.
  `anchorize/1` and `dangerous_url?/1` work. `markdown_to_html/2` and `document_to_html/2`
  return `{:error, %MDExPure.NotImplementedError{option: option}}` when `sanitize:` or
  `syntax_highlight:` is set, because neither is ported yet. `safe_html/2` escapes without a sanitizer
  and raises it for any `sanitize:` but `nil` or `false`.
  """

  alias MDExPure.Html
  alias MDExPure.InvalidInputError
  alias MDExPure.NotImplementedError
  alias MDExPure.Parser.Blocks
  alias MDExPure.Xml

  @comrak_version "1.4.0"

  @type markdown :: String.t()
  @type html :: String.t()
  @type xml :: String.t()

  @typedoc "Options as a `MDExPure.Options` struct, a keyword list or a map."
  @type options :: MDExPure.Options.t() | [MDExPure.Options.option()] | map()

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

  @spec parse_document(markdown(), MDExPure.options()) :: {:ok, MDExPure.Document.t()} | {:error, Exception.t()}
  def parse_document(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- options(options, [:budget], {:markdown, markdown}), do: {:ok, Blocks.parse(markdown, options)}
  end

  @spec markdown_to_html(markdown(), MDExPure.options()) :: {:ok, html()} | {:error, Exception.t()}
  def markdown_to_html(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- options(options, [:sanitize, :syntax_highlight, :budget], {:markdown, markdown}),
         do: {:ok, markdown |> Blocks.parse(options) |> Html.format_document(options)}
  end

  @spec document_to_html(MDExPure.Document.t(), MDExPure.options()) :: {:ok, html()} | {:error, Exception.t()}
  def document_to_html(%MDExPure.Document{} = document, options \\ []) do
    with {:ok, options} <- options(options, [:sanitize, :syntax_highlight], {:document, document}), do: {:ok, Html.format_document(document, options)}
  end

  @spec markdown_to_xml(markdown(), MDExPure.options()) :: {:ok, xml()} | {:error, Exception.t()}
  def markdown_to_xml(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- options(options, [:budget], {:markdown, markdown}),
         do: {:ok, markdown |> Blocks.parse(options) |> Xml.format_document(options)}
  end

  @spec document_to_xml(MDExPure.Document.t(), MDExPure.options()) :: {:ok, xml()} | {:error, Exception.t()}
  def document_to_xml(%MDExPure.Document{} = document, options \\ []) do
    with {:ok, options} <- options(options, [], {:document, document}), do: {:ok, Xml.format_document(document, options)}
  end

  @spec document_to_commonmark(MDExPure.Document.t(), MDExPure.options()) :: {:ok, markdown()} | {:error, Exception.t()}
  def document_to_commonmark(%MDExPure.Document{} = document, options \\ []) do
    with {:ok, options} <- options(options, [], {:document, document}), do: {:ok, MDExPure.CommonMark.format_document(document, options)}
  end

  @spec anchorize(String.t()) :: String.t()
  def anchorize(text) when is_binary(text), do: MDExPure.Anchorizer.new() |> MDExPure.Anchorizer.anchorize(text) |> elem(0)

  @spec dangerous_url?(String.t()) :: boolean()
  def dangerous_url?(url) when is_binary(url), do: Html.dangerous_url(url)

  @doc """
  Escapes the HTML a caller already has, as `MDExNative.Ammonia.safe_html/2` does without a sanitizer.

  With `sanitize: nil` or `sanitize: false`, `{` and `}` in the text of every `code` element become `&lbrace;` and `&rbrace;`
  unless `escape_curly_braces_in_code: false`, and with `escape_content: true` the whole string is then
  escaped as the v_htmlescape crate escapes it. Every other `sanitize:`, `:clean` by default, raises
  `MDExPure.NotImplementedError`, because the sanitizer is not ported yet. An unknown option and HTML that
  is not valid UTF-8 raise `ArgumentError`, as in mdex_native, and so does an `escape_content:` or
  `escape_curly_braces_in_code:` that is not a boolean.
  """
  @spec safe_html(html(),
          sanitize: nil | false | atom() | keyword() | {:custom, map()},
          escape_content: boolean(),
          escape_curly_braces_in_code: boolean()
        ) ::
          html()
  def safe_html(html, options \\ []) when is_binary(html) and is_list(options) do
    options = Keyword.validate!(options, sanitize: :clean, escape_content: false, escape_curly_braces_in_code: true)

    cond do
      not String.valid?(html) -> raise ArgumentError, "argument error"
      not is_boolean(Keyword.fetch!(options, :escape_content)) -> raise ArgumentError, "argument error"
      not is_boolean(Keyword.fetch!(options, :escape_curly_braces_in_code)) -> raise ArgumentError, "argument error"
      Keyword.fetch!(options, :sanitize) not in [nil, false] -> raise NotImplementedError, option: :sanitize
      true -> escape_html(html, Keyword.fetch!(options, :escape_curly_braces_in_code), Keyword.fetch!(options, :escape_content))
    end
  end

  @spec escape_html(html(), escape_curly_braces_in_code :: boolean(), escape_content :: boolean()) :: html()
  defp escape_html(html, escape_curly_braces_in_code, escape_content) do
    html = if escape_curly_braces_in_code, do: MDExPure.CodeBraces.escape(html), else: html
    html = if escape_content, do: html |> Html.escape_content() |> IO.iodata_to_binary(), else: html
    MDExPure.CodeBraces.unescape_entities(html)
  end

  @spec options(MDExPure.options(), [:sanitize | :syntax_highlight | :budget], {:markdown, markdown()} | {:document, MDExPure.Document.t()}) ::
          {:ok, MDExPure.Options.t()}
          | {:error, NimbleOptions.ValidationError.t() | InvalidInputError.t() | NotImplementedError.t()}
  defp options(options, unported, input) do
    with {:ok, validated} <- MDExPure.Options.validate(options),
         :ok <- check_input(input),
         nil <- Enum.find(unported, &set?(&1, validated)) do
      {:ok, validated}
    else
      option when option in [:sanitize, :syntax_highlight, :budget] -> {:error, %NotImplementedError{option: option}}
      {:error, _error} = error -> error
    end
  end

  @spec check_input({:markdown, markdown()} | {:document, MDExPure.Document.t()}) :: :ok | {:error, InvalidInputError.t()}
  defp check_input({:markdown, markdown}), do: if(String.valid?(markdown), do: :ok, else: {:error, %InvalidInputError{reason: :invalid_utf8}})
  defp check_input({:document, document}), do: MDExPure.DocumentCheck.check(document)

  @spec set?(:sanitize | :syntax_highlight | :budget, MDExPure.Options.t()) :: boolean()
  defp set?(:sanitize, %MDExPure.Options{sanitize: sanitize}), do: sanitize not in [nil, false]
  defp set?(:syntax_highlight, %MDExPure.Options{syntax_highlight: syntax_highlight}), do: syntax_highlight not in [nil, false]
  defp set?(:budget, %MDExPure.Options{budget: budget}), do: Enum.any?(budget, fn {_limit, value} -> value not in [nil, 0] end)
end
