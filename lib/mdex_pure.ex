defmodule MDExPure do
  @external_resource "README.md"
  @moduledoc "README.md"
             |> File.read!()
             |> String.replace("# MDExPure\n\n", "", global: false)
             |> String.replace("> [!WARNING]\n", "> #### Warning {: .warning}\n>\n")

  import MDEx.Fragment, only: [is_fragment: 1]

  @behaviour MDEx.Parser

  alias MDExPure.Html
  alias MDExPure.Lumis
  alias MDExPure.Makeup
  alias MDExPure.Parser.Blocks
  alias MDExPure.Sanitizer
  alias MDExPure.Xml

  @typedoc "Markdown source text."
  @type markdown :: String.t()

  @typedoc "Rendered HTML."
  @type html :: String.t()

  @typedoc "Rendered CommonMark XML."
  @type xml :: String.t()

  @typedoc "Options as a `MDEx.Options` struct, a keyword list or a map."
  @type options :: MDEx.Options.input()

  @typedoc false
  @type ast_node ::
          MDEx.FrontMatter.t()
          | MDEx.BlockQuote.t()
          | MDEx.List.t()
          | MDEx.ListItem.t()
          | MDEx.DescriptionList.t()
          | MDEx.DescriptionItem.t()
          | MDEx.DescriptionTerm.t()
          | MDEx.DescriptionDetails.t()
          | MDEx.CodeBlock.t()
          | MDEx.HtmlBlock.t()
          | MDEx.Paragraph.t()
          | MDEx.Heading.t()
          | MDEx.ThematicBreak.t()
          | MDEx.FootnoteDefinition.t()
          | MDEx.FootnoteReference.t()
          | MDEx.Table.t()
          | MDEx.TableRow.t()
          | MDEx.TableCell.t()
          | MDEx.GridTable.t()
          | MDEx.GridTableRow.t()
          | MDEx.GridTableCell.t()
          | MDEx.Text.t()
          | MDEx.TaskItem.t()
          | MDEx.SoftBreak.t()
          | MDEx.LineBreak.t()
          | MDEx.Code.t()
          | MDEx.HtmlInline.t()
          | MDEx.Raw.t()
          | MDEx.Emph.t()
          | MDEx.Strong.t()
          | MDEx.Strikethrough.t()
          | MDEx.Highlight.t()
          | MDEx.Insert.t()
          | MDEx.Superscript.t()
          | MDEx.Link.t()
          | MDEx.Image.t()
          | MDEx.ShortCode.t()
          | MDEx.Math.t()
          | MDEx.MathBlock.t()
          | MDEx.MultilineBlockQuote.t()
          | MDEx.Escaped.t()
          | MDEx.WikiLink.t()
          | MDEx.Underline.t()
          | MDEx.Subscript.t()
          | MDEx.SpoileredText.t()
          | MDEx.Subtext.t()
          | MDEx.EscapedTag.t()
          | MDEx.Alert.t()
          | MDEx.BlockId.t()
          | MDEx.LinkReferenceDefinition.t()
          | MDEx.CommentInline.t()
          | MDEx.MultilineComment.t()
          | MDEx.Callout.t()
          | MDEx.CalloutTitle.t()
          | MDEx.BlockDirective.t()
          | MDEx.HeexBlock.t()
          | MDEx.HeexInline.t()

  @doc """
  Validates the options and returns the `%MDEx.Options{}` struct. See `MDEx.Options`.

  Every function takes the struct without validating it again.

  ## Examples

      iex> {:ok, options} = MDExPure.validate_options(extension: [strikethrough: true])
      iex> MDExPure.to_html("Hello ~~world~~", options)
      {:ok, "<p>Hello <del>world</del></p>"}
  """
  @impl true
  @spec validate_options(MDEx.Parser.options_input()) :: {:ok, MDEx.Options.t()} | {:error, NimbleOptions.ValidationError.t()}
  defdelegate validate_options(options), to: MDEx.Options, as: :validate

  @impl true
  @doc """
  Same as `validate_options/1` but raises the error instead of returning it.
  """
  @spec validate_options!(MDEx.Parser.options_input()) :: MDEx.Options.t()
  def validate_options!(options), do: options |> validate_options() |> unwrap!()

  @doc """
  Parses Markdown into a document: a map with the `MDEx` nodes in `:nodes` and a `:sourcepos`.

  ## Examples

      iex> MDExPure.parse_document("# Hello")
      {:ok,
       %{
         nodes: [
           %MDEx.Heading{
             nodes: [
               %MDEx.Text{literal: "Hello", sourcepos: %MDEx.Sourcepos{start: {1, 3}, end: {1, 7}}}
             ],
             level: 1,
             setext: false,
             sourcepos: %MDEx.Sourcepos{start: {1, 1}, end: {1, 7}}
           }
         ],
         sourcepos: %MDEx.Sourcepos{start: {1, 1}, end: {1, 7}}
       }}
  """
  @impl true
  @spec parse_document(markdown(), MDExPure.options()) ::
          {:ok, MDEx.Root.t()} | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error()}
  def parse_document(markdown, options \\ [])

  def parse_document(markdown, options) when is_binary(markdown) do
    with {:ok, options} <- options(options, [], {:markdown, markdown}),
         {:ok, document} <- Blocks.parse(markdown, options),
         do: {:ok, MDExPure.Document.to_root(document)}
  end

  def parse_document(source, options), do: invalid_type(source, options)

  @impl true
  @doc """
  Same as `parse_document/2` but raises the error instead of returning it.
  """
  @spec parse_document!(markdown(), MDExPure.options()) :: MDEx.Root.t()
  def parse_document!(markdown, options \\ []), do: markdown |> parse_document(options) |> unwrap!()

  @doc ~S"""
  Converts Markdown, a document, a node or a non-empty list of nodes to HTML.

  ## Options

  - `:extension` - turns on syntax such as tables and task lists.
  - `:parse` - changes how Markdown is parsed.
  - `:render` - changes how HTML is written.
  - `:syntax_highlight` - highlights code. Off by default. See the [Syntax highlighting](syntax_highlighting.md) guide.
  - `:sanitize` - cleans the HTML. Off by default. See the [Sanitization](sanitization.md) guide.
  - `:budget` - limits the time and the memory of parsing. Off by default. A document is already parsed, so it has no effect on one.

  `MDEx.Options` lists the options in each group.

  ## Examples

      iex> MDExPure.to_html("**bold**")
      {:ok, "<p><strong>bold</strong></p>"}

      iex> MDExPure.to_html("- [x] done", extension: [tasklist: true])
      {:ok, "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> done</li>\n</ul>"}

      iex> MDExPure.to_html(
      ...>   "<h1>Title</h1><p>Content</p>",
      ...>   render: [unsafe: true],
      ...>   sanitize: [rm_tags: ["h1"]]
      ...> )
      {:ok, "Title<p>Content</p>"}

      iex> {:ok, document} = MDExPure.parse_document("# Hello")
      iex> MDExPure.to_html(document)
      {:ok, "<h1>Hello</h1>"}
  """
  @impl true
  @spec to_html(markdown() | MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) ::
          {:ok, html()} | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error() | MDEx.Parser.document_error()}
  def to_html(source, options \\ [])

  def to_html(markdown, options) when is_binary(markdown) do
    with {:ok, options, highlighter} <- html_options(options, [:sanitize, :syntax_highlight], {:markdown, markdown}),
         {:ok, document} <- Blocks.parse(markdown, options),
         {:ok, html} <- Html.format_document(document, options, highlighter),
         do: {:ok, trim_line_ending(html)}
  end

  def to_html(source, options) do
    case document_source(source) do
      {:ok, root} ->
        document = MDExPure.Document.from_root(root)

        with {:ok, options, highlighter} <- html_options(options, [:sanitize, :syntax_highlight], {:document, root, document, :html}),
             {:ok, html} <- Html.format_document(document, options, highlighter),
             do: {:ok, trim_line_ending(html)}

      :error ->
        invalid_type(source, options)
    end
  end

  @impl true
  @doc """
  Same as `to_html/2` but raises the error instead of returning it.
  """
  @spec to_html!(markdown() | MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) :: html()
  def to_html!(source, options \\ []), do: source |> to_html(options) |> unwrap!()

  @doc ~S"""
  Converts Markdown, a document, a node or a non-empty list of nodes to CommonMark XML.

  ## Examples

      iex> MDExPure.to_xml("# Hello")
      {:ok, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading level=\"1\">\n    <text xml:space=\"preserve\">Hello</text>\n  </heading>\n</document>"}
  """
  @impl true
  @spec to_xml(markdown() | MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) ::
          {:ok, xml()} | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error() | MDEx.Parser.document_error()}
  def to_xml(source, options \\ [])

  def to_xml(markdown, options) when is_binary(markdown) do
    with {:ok, options} <- options(options, [], {:markdown, markdown}),
         {:ok, document} <- Blocks.parse(markdown, options),
         do: {:ok, document |> Xml.format_document(options, :markdown) |> trim_line_ending()}
  end

  def to_xml(source, options) do
    case document_source(source) do
      {:ok, root} ->
        document = MDExPure.Document.from_root(root)

        with {:ok, options} <- options(options, [], {:document, root, document, :xml}),
             do: {:ok, document |> Xml.format_document(options, :document) |> trim_line_ending()}

      :error ->
        invalid_type(source, options)
    end
  end

  @impl true
  @doc """
  Same as `to_xml/2` but raises the error instead of returning it.
  """
  @spec to_xml!(markdown() | MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) :: xml()
  def to_xml!(source, options \\ []), do: source |> to_xml(options) |> unwrap!()

  @doc ~S"""
  Converts a document, a node or a non-empty list of nodes to CommonMark.

  ## Examples

      iex> {:ok, document} = MDExPure.parse_document("# Hello")
      iex> MDExPure.to_markdown(document)
      {:ok, "# Hello"}
  """
  @impl true
  @spec to_markdown(MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) ::
          {:ok, markdown()} | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.document_error()}
  def to_markdown(root, options \\ [])

  def to_markdown(source, options) do
    case document_source(source) do
      {:ok, root} ->
        document = MDExPure.Document.from_root(root)

        with {:ok, options} <- options(options, [], {:document, root, document, :commonmark}),
             do: {:ok, document |> MDExPure.CommonMark.format_document(options) |> trim_line_ending()}

      :error ->
        invalid_type(source, options)
    end
  end

  @impl true
  @doc """
  Same as `to_markdown/2` but raises the error instead of returning it.
  """
  @spec to_markdown!(MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) :: markdown()
  def to_markdown!(root, options \\ []), do: root |> to_markdown(options) |> unwrap!()

  @doc ~S"""
  Converts text to a heading anchor.

  ## Examples

      iex> MDExPure.anchorize("Hello World")
      "hello-world"
  """
  @impl true
  @spec anchorize(String.t()) :: String.t()
  def anchorize(text) when is_binary(text), do: MDExPure.Anchorizer.new() |> MDExPure.Anchorizer.anchorize(text) |> elem(0)

  @doc ~S"""
  Returns whether a URL is dangerous, such as one that runs JavaScript.

  ## Examples

      iex> MDExPure.dangerous_url?("javascript:alert(1)")
      true

      iex> MDExPure.dangerous_url?("https://elixir-lang.org")
      false

      iex> MDExPure.dangerous_url?("data:image/png;base64,AAAA")
      false
  """
  @impl true
  @spec dangerous_url?(String.t()) :: boolean()
  def dangerous_url?(url) when is_binary(url), do: Html.dangerous_url(url)

  @impl true
  @doc """
  Sanitizes and escapes an HTML string. See the [Sanitization](sanitization.md) guide.

  ## Options

  - `:sanitize` - the sanitize options of `MDEx.Options`, merged over `MDEx.Options.default_sanitize_options/0`,
    `:clean` for ammonia's own defaults, or `false` to turn it off.
    Defaults to `MDEx.Options.default_sanitize_options/0`.
  - `:escape` - a keyword list of booleans:
    - `:content` - escapes the whole string. Defaults to `true`.
    - `:curly_braces_in_code` - escapes `{` and `}` inside `<code>` tags. Defaults to `true`.

  It raises `NimbleOptions.ValidationError` for an invalid option.

  ## Examples

      iex> MDExPure.safe_html(~s|<b onclick="x()">Hi</b>|)
      "&lt;b&gt;Hi&lt;&#x2f;b&gt;"

      iex> MDExPure.safe_html(~s|<b onclick="x()">Hi</b>|, escape: [content: false])
      "<b>Hi</b>"

      iex> MDExPure.safe_html(
      ...>   "<h1>Title</h1><p>Content</p>",
      ...>   sanitize: [rm_tags: ["h1"]],
      ...>   escape: [content: false]
      ...> )
      "Title<p>Content</p>"

      iex> MDExPure.safe_html("<code>{a}</code>", escape: [content: false])
      "<code>&lbrace;a&rbrace;</code>"
  """
  @spec safe_html(html(), MDEx.Parser.safe_html_options()) :: html()
  def safe_html(html, options \\ []) when is_binary(html) do
    options = validate_safe_html_keys!(options, [:sanitize, escape: []])

    escape =
      if(options[:escape] == nil, do: [], else: options[:escape])
      |> validate_safe_html_keys!(content: true, curly_braces_in_code: true)
      |> Enum.map(fn {key, value} -> {key, if(value == nil, do: true, else: value)} end)

    sanitize =
      case MDEx.Options.validate_sanitize(Keyword.get(options, :sanitize, MDEx.Options.default_sanitize_options())) do
        {:ok, sanitize} -> sanitize
        {:error, error} -> raise error
      end

    cond do
      not String.valid?(html) -> raise ArgumentError, "argument error"
      not is_boolean(Keyword.fetch!(escape, :content)) -> raise ArgumentError, "argument error"
      not is_boolean(Keyword.fetch!(escape, :curly_braces_in_code)) -> raise ArgumentError, "argument error"
      not Sanitizer.ported?(sanitize) -> raise MDEx.UnsupportedOptionError, option: :sanitize, parser: __MODULE__
      sanitize in [nil, false] -> escape_html(html, Keyword.fetch!(escape, :curly_braces_in_code), Keyword.fetch!(escape, :content))
      true -> html |> Sanitizer.clean(sanitize) |> escape_html(Keyword.fetch!(escape, :curly_braces_in_code), Keyword.fetch!(escape, :content))
    end
  end

  @spec validate_safe_html_keys!(MDEx.InvalidInputError.input(), [atom() | {atom(), [] | boolean()}]) :: keyword()
  defp validate_safe_html_keys!(options, defaults) do
    unless Keyword.keyword?(options) do
      raise NimbleOptions.ValidationError, value: options, message: "expected options to be a keyword list, got: #{inspect(options)}"
    end

    case Keyword.validate(options, defaults) do
      {:ok, options} -> options
      {:error, [key | _keys]} -> raise NimbleOptions.ValidationError, key: key, message: "unknown option #{inspect(key)}"
    end
  end

  @spec unwrap!({:ok, value} | {:error, Exception.t()}) :: value when value: MDEx.Options.t() | MDEx.Root.t() | String.t()
  defp unwrap!({:ok, value}), do: value
  defp unwrap!({:error, error}), do: raise(error)

  @spec document_source(MDEx.Root.t() | MDEx.Fragment.t() | MDEx.InvalidInputError.input()) ::
          {:ok, MDEx.Root.t()} | :error
  defp document_source(source) when is_fragment(source), do: {:ok, %{nodes: List.wrap(source), sourcepos: %MDEx.Sourcepos{}}}
  defp document_source(%{__struct__: MDEx.Document} = source), do: {:ok, source}
  defp document_source(%MDExPure.Document{} = source), do: {:ok, source}
  defp document_source(%_{}), do: :error
  defp document_source(source) when is_map(source), do: {:ok, source}
  defp document_source(_source), do: :error

  @spec invalid_type(MDEx.InvalidInputError.input(), MDExPure.options()) ::
          {:error, NimbleOptions.ValidationError.t() | MDEx.InvalidInputError.t()}
  defp invalid_type(source, options) do
    with {:ok, _options} <- MDEx.Options.validate(options),
         do: {:error, MDEx.InvalidInputError.exception(reason: :invalid_type, found: source)}
  end

  @spec trim_line_ending(String.t()) :: String.t()
  defp trim_line_ending(result) do
    size = byte_size(result) - 2

    case result do
      <<_::binary-size(^size), ">\n">> -> binary_part(result, 0, size + 1)
      _ -> :string.trim(result, :trailing, [~c"\r\n" | ~c"\n\r"])
    end
  end

  @spec escape_html(html(), escape_curly_braces_in_code :: boolean(), escape_content :: boolean()) :: html()
  defp escape_html(html, escape_curly_braces_in_code, escape_content) do
    html = if escape_curly_braces_in_code, do: MDExPure.CodeBraces.escape(html), else: html
    html = if escape_content, do: html |> Html.escape_content() |> IO.iodata_to_binary(), else: html
    MDExPure.CodeBraces.unescape_entities(html)
  end

  @spec html_options(
          MDExPure.options(),
          [:sanitize | :syntax_highlight],
          {:markdown, markdown()} | {:document, MDEx.Root.t(), MDExPure.Document.t(), MDExPure.ShapeCheck.format()}
        ) ::
          {:ok, MDEx.Options.t(), Html.highlighter() | nil}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error() | MDEx.Parser.document_error()}
  defp html_options(options, unported, input) do
    with {:ok, options} <- MDEx.Options.validate(options),
         {:ok, highlighter} <- highlighter(options),
         {:ok, options} <- options(options, unported, input),
         do: {:ok, options, highlighter}
  end

  @spec highlighter(MDEx.Options.t()) :: {:ok, Html.highlighter() | nil} | {:error, NimbleOptions.ValidationError.t()}
  defp highlighter(%MDEx.Options{syntax_highlight: syntax_highlight} = options) do
    case engine(options) do
      nil when syntax_highlight not in [nil, false] ->
        {:error,
         %NimbleOptions.ValidationError{key: :syntax_highlight, message: "invalid value for :syntax_highlight option: unknown option :engine"}}

      :makeup ->
        syntax_highlight = Map.new(syntax_highlight)

        with {:ok, makeup} <- Makeup.validate(syntax_highlight[:opts]),
             do: {:ok, %{makeup: makeup, inline_code: syntax_highlight[:inline_code] != false}}

      :lumis ->
        syntax_highlight = Map.new(syntax_highlight)

        opts = Map.get_lazy(syntax_highlight, :opts, fn -> syntax_highlight |> Map.drop([:engine, :inline_code]) |> Map.to_list() end)

        if Lumis.available?() do
          with {:ok, lumis} <- Lumis.validate(opts),
               do: {:ok, %{lumis: lumis, inline_code: syntax_highlight[:inline_code] != false}}
        else
          {:ok, nil}
        end

      _engine ->
        {:ok, nil}
    end
  end

  @spec engine(MDEx.Options.t()) :: :lumis | :syntect | :makeup | nil
  defp engine(%MDEx.Options{syntax_highlight: syntax_highlight}) when syntax_highlight in [nil, false], do: nil
  defp engine(%MDEx.Options{syntax_highlight: syntax_highlight}), do: syntax_highlight |> Map.new() |> Map.get(:engine, :lumis)

  @spec options(
          MDExPure.options(),
          [:sanitize | :syntax_highlight],
          {:markdown, markdown()} | {:document, MDEx.Root.t(), MDExPure.Document.t(), MDExPure.ShapeCheck.format()}
        ) ::
          {:ok, MDEx.Options.t()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error() | MDEx.Parser.document_error()}
  defp options(options, unported, input) do
    with {:ok, options} <- MDEx.Options.validate(options),
         :ok <- check_input(input, options) do
      case Enum.find(unported, &set?(&1, options)) do
        nil -> {:ok, options}
        :syntax_highlight -> {:error, %MDEx.SyntaxHighlightError{message: syntax_highlight_message(engine(options))}}
        option -> {:error, %MDEx.UnsupportedOptionError{option: option, parser: __MODULE__}}
      end
    end
  end

  @spec check_input(
          {:markdown, markdown()} | {:document, MDEx.Root.t(), MDExPure.Document.t(), MDExPure.ShapeCheck.format()},
          MDEx.Options.t()
        ) ::
          :ok | {:error, MDEx.InvalidInputError.t() | MDEx.DecodeError.t()}
  defp check_input({:markdown, markdown}, _options),
    do: if(String.valid?(markdown), do: :ok, else: {:error, MDEx.InvalidInputError.exception(reason: :invalid_utf8, found: markdown)})

  defp check_input({:document, root, document, format}, options) do
    with :ok <- MDExPure.DocumentCheck.check(document),
         :ok <- MDExPure.ShapeCheck.check(document, format, options) do
      :ok
    else
      :invalid -> {:error, %MDEx.DecodeError{document: root}}
    end
  end

  @spec syntax_highlight_message(:lumis | :syntect | :makeup) :: String.t()
  defp syntax_highlight_message(:makeup) do
    """
    makeup is not installed.

    Add it to your deps, with a lexer package for every language you highlight:

        {:makeup, "~> 1.2"},
        {:makeup_elixir, "~> 1.0"}

    """
  end

  defp syntax_highlight_message(:lumis) do
    """
    lumis 0.10.14 or later is not installed.

    Add it to your deps, with a parser package for every language you highlight:

        {:lumis, "~> 0.10"},
        {:lumis_wasm_elixir, "~> 0.26"}

    """
  end

  defp syntax_highlight_message(engine) do
    """
    MDExPure does not highlight with #{inspect(engine)}.

    It highlights with Lumis or makeup:

        syntax_highlight: [engine: :lumis]
        syntax_highlight: [engine: :makeup]

    """
  end

  @spec set?(:sanitize | :syntax_highlight, MDEx.Options.t()) :: boolean()
  defp set?(:sanitize, %MDEx.Options{sanitize: sanitize}), do: not Sanitizer.ported?(sanitize)

  defp set?(:syntax_highlight, options) do
    case engine(options) do
      nil -> false
      :makeup -> not Makeup.available?()
      :lumis -> not Lumis.available?()
      _engine -> true
    end
  end
end
