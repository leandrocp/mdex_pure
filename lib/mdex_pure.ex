defmodule MDExPure do
  @moduledoc """
  A port of [comrak](https://crates.io/crates/comrak) for [MDEx](https://hex.pm/packages/mdex) in pure Elixir.

  Ported so far: CommonMark, with the parse and render options that apply to it,
  the GFM extensions (`strikethrough`, `table`, `autolink`, `tasklist`, `footnotes` and `tagfilter`),
  the options `front_matter_delimiter`, `header_id_prefix` and `header_id_prefix_in_href`,
  the extensions `alerts`, `shortcodes`, `phoenix_heex`, `subscript`, `superscript`, `highlight`, `insert`, `spoiler`,
  `underline`, `cjk_friendly_emphasis`, `greentext`, `subtext`, `multiline_block_quotes`, `description_lists`, `grid_table`, `ofm_callouts`, `ofm_comments`, `inline_footnotes`, `ofm_block_ids`, `block_directive`, the two URL rewriters, the three wikilink options and the four math options,
  and the four attribute options, as `parse_document/2`, `to_html/2`, `to_xml/2` and `to_markdown/2`.
  `MDEx.Options` documents and validates every option; an unknown option or a value of the
  wrong type returns `{:error, %NimbleOptions.ValidationError{}}`. Every function takes the
  `%MDEx.Options{}` that `MDEx.Options.validate/1` returns without checking it again.
  Markdown that is not valid UTF-8 returns `{:error, %MDEx.InvalidInputError{}}`.
  `anchorize/1` and `dangerous_url?/1` work. `to_html/2` highlights code with Lumis or makeup,
  see [Syntax highlighting](#module-syntax-highlighting). `to_html/2` and `safe_html/2` sanitize with a port of
  ammonia to Elixir. `to_html/2` returns `{:error, %MDEx.UnsupportedOptionError{option: :sanitize}}` when
  `sanitize:` has one of the two `url_relative:` values that rewrite relative URLs, `{:rewrite_with_base, url}` and
  `{:rewrite_with_root, {root, path}}`, and `safe_html/2` raises it for those two values. `parse_document/2`,
  `to_html/2` and `to_xml/2` return that error with `option: :budget` for Markdown when `budget:` sets a limit to
  anything but `0` or `nil`.

  ## Syntax highlighting

  `to_html/2` highlights fenced code blocks, and inline code that names a language, with
  [Lumis](https://hex.pm/packages/lumis) or [makeup](https://hex.pm/packages/makeup).

  ### Lumis

  Lumis writes the same HTML as `mdex_native` for the same options. It is a precompiled NIF, so the application is no
  longer only Elixir. Add it and a parser package for every language you highlight:

      {:lumis, "~> 0.10"},
      {:lumis_wasm_elixir, "~> 0.26"}

  Then set `syntax_highlight:`, with the options of `Lumis.highlight/2` in `opts:`:

      MDExPure.to_html!(markdown, syntax_highlight: [engine: :lumis, opts: [formatter: {:html_inline, theme: "dracula"}]])

  A language without a parser renders as plain text. Invalid `opts:` return `{:error, %NimbleOptions.ValidationError{}}`.

  ### Makeup

  Add makeup and a lexer package for every language you highlight:

      {:makeup, "~> 1.2"},
      {:makeup_elixir, "~> 1.0"}

  [makeup_syntect](https://hex.pm/packages/makeup_syntect) adds over 200 languages in one package, such as Bash,
  Python, Rust, TOML and YAML:

      {:makeup_syntect, "~> 0.2"}

  It is a precompiled NIF of the Rust library syntect, so the application is no longer only Elixir. It leaves Elixir, Erlang and
  HTML with EEx to `makeup_elixir`, `makeup_erlang` and `makeup_eex`. When another language has its own lexer package
  too, such as `makeup_json`, the lexer that registers last highlights it. To always use the dedicated one, exclude
  the language:

      config :makeup_syntect, excluded_languages: ["elixir", "erlang", "html_eex", "json"]

  A two-line block takes 2 to 4 ms, against less than 0.2 ms for Elixir with `makeup_elixir`.

  Then set `syntax_highlight:`:

      MDExPure.to_html!(markdown, syntax_highlight: [engine: :makeup])

  `opts:` takes the two options of `Makeup.highlight/2`, and their defaults are makeup's:

    * `formatter_options: [css_class: "highlight", highlight_tag: "span"]` - the class of `<pre>`, or of `<code>` for
      inline code, and the tag around each token.
    * `lexer_options: []` - the options of the lexer. Makeup marks matching brackets with `data-group-id` and a random
      prefix, so two renders of the same code differ. `lexer_options: [group_prefix: "group"]` makes them equal.

  Makeup writes CSS classes and no colors. Serve the CSS of one of its styles, from a file or in a `<style>` tag:

      File.write!("priv/static/assets/makeup.css", Makeup.stylesheet(:tango_style))

  28 of makeup's 32 styles set no text color, so a token that the style does not color takes the text color of the page.
  For a dark style on a light page, add a rule such as `.highlight {color: #abb2bf}`.

  A language without a lexer renders as it does without `syntax_highlight:`. `inline_code: false` leaves inline code plain. Without the
  engine installed, and with `engine: :syntect`, `to_html/2` returns `{:error, %MDEx.SyntaxHighlightError{}}`.
  """

  import MDEx.Fragment, only: [is_fragment: 1]

  @behaviour MDEx.Parser

  alias MDExPure.Html
  alias MDExPure.Lumis
  alias MDExPure.Makeup
  alias MDExPure.Parser.Blocks
  alias MDExPure.Sanitizer
  alias MDExPure.Xml

  @type markdown :: String.t()
  @type html :: String.t()
  @type xml :: String.t()

  @typedoc "Options as a `MDEx.Options` struct, a keyword list or a map."
  @type options :: MDEx.Options.input()

  @typedoc "A node of a document: one of the `MDEx` node structs."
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
  Validates the options and returns the `%MDEx.Options{}` struct, or a `NimbleOptions.ValidationError`
  for an unknown option or a wrong value. See `MDEx.Options`.
  """
  @impl true
  @spec validate_options(MDEx.Parser.options_input()) :: {:ok, MDEx.Options.t()} | {:error, NimbleOptions.ValidationError.t()}
  defdelegate validate_options(options), to: MDEx.Options, as: :validate

  @impl true
  @doc """
  Same as `validate_options/1` but returns the `%MDEx.Options{}` struct or raises the
  `NimbleOptions.ValidationError`.
  """
  @spec validate_options!(MDEx.Parser.options_input()) :: MDEx.Options.t()
  def validate_options!(options), do: options |> validate_options() |> unwrap!()

  @doc """
  Parses Markdown into a document of `MDEx` node structs, with `:nodes` and `:sourcepos`.

  ## Examples

      iex> {:ok, document} = MDExPure.parse_document("# Hello")
      iex> [%MDEx.Heading{level: 1, nodes: [%MDEx.Text{literal: "Hello"}]}] = document.nodes
  """
  @impl true
  @spec parse_document(markdown(), MDExPure.options()) ::
          {:ok, MDEx.Root.t()} | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error()}
  def parse_document(markdown, options \\ [])

  def parse_document(markdown, options) when is_binary(markdown) do
    with {:ok, options} <- options(options, [:budget], {:markdown, markdown}),
         do: {:ok, markdown |> Blocks.parse(options) |> MDExPure.Document.to_root()}
  end

  def parse_document(source, options), do: invalid_type(source, options)

  @impl true
  @doc """
  Same as `parse_document/2` but returns the document or raises the `NimbleOptions.ValidationError`, `MDEx.InvalidInputError` or `MDEx.UnsupportedOptionError`.
  """
  @spec parse_document!(markdown(), MDExPure.options()) :: MDEx.Root.t()
  def parse_document!(markdown, options \\ []), do: markdown |> parse_document(options) |> unwrap!()

  @doc ~S"""
  Converts Markdown, a document, such as one `parse_document/2` returns, a node or a non-empty list of nodes to HTML.
  A node or a list of nodes renders as a document that holds them.

  ## Examples

      iex> MDExPure.to_html("**bold**")
      {:ok, "<p><strong>bold</strong></p>"}

      iex> {:ok, document} = MDExPure.parse_document("# Hello")
      iex> MDExPure.to_html(document)
      {:ok, "<h1>Hello</h1>"}

      iex> MDExPure.to_html(~s|<b onclick="x()">a</b><script>s()</script>|, render: [unsafe: true], sanitize: [])
      {:ok, "<p><b>a</b></p>"}
  """
  @impl true
  @spec to_html(markdown() | MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) ::
          {:ok, html()} | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error() | MDEx.Parser.document_error()}
  def to_html(source, options \\ [])

  def to_html(markdown, options) when is_binary(markdown) do
    with {:ok, options, highlighter} <- html_options(options, [:sanitize, :syntax_highlight, :budget], {:markdown, markdown}),
         {:ok, html} <- markdown |> Blocks.parse(options) |> Html.format_document(options, highlighter),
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
  Same as `to_html/2` but returns the HTML or raises the `NimbleOptions.ValidationError`, `MDEx.InvalidInputError`, `MDEx.DecodeError` or `MDEx.UnsupportedOptionError`.
  """
  @spec to_html!(markdown() | MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) :: html()
  def to_html!(source, options \\ []), do: source |> to_html(options) |> unwrap!()

  @doc ~S"""
  Converts Markdown, a document, such as one `parse_document/2` returns, a node or a non-empty list of nodes to
  CommonMark XML. A node or a list of nodes renders as a document that holds them.
  """
  @impl true
  @spec to_xml(markdown() | MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) ::
          {:ok, xml()} | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error() | MDEx.Parser.document_error()}
  def to_xml(source, options \\ [])

  def to_xml(markdown, options) when is_binary(markdown) do
    with {:ok, options} <- options(options, [:budget], {:markdown, markdown}),
         do: {:ok, markdown |> Blocks.parse(options) |> Xml.format_document(options, :markdown) |> trim_line_ending()}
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
  Same as `to_xml/2` but returns the XML or raises the `NimbleOptions.ValidationError`, `MDEx.InvalidInputError`, `MDEx.DecodeError` or `MDEx.UnsupportedOptionError`.
  """
  @spec to_xml!(markdown() | MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) :: xml()
  def to_xml!(source, options \\ []), do: source |> to_xml(options) |> unwrap!()

  @doc ~S"""
  Converts a document, such as one `parse_document/2` returns, a node or a non-empty list of nodes to CommonMark.
  A node or a list of nodes renders as a document that holds them.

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
  Same as `to_markdown/2` but returns the CommonMark or raises the `NimbleOptions.ValidationError` or `MDEx.DecodeError`.
  """
  @spec to_markdown!(MDEx.Root.t() | MDEx.Fragment.t(), MDExPure.options()) :: markdown()
  def to_markdown!(root, options \\ []), do: root |> to_markdown(options) |> unwrap!()

  @doc ~S"""
  Converts text to a heading anchor.

  Returns an anchor for every binary, including one that is not valid UTF-8.

  ## Examples

      iex> MDExPure.anchorize("Hello World")
      "hello-world"
  """
  @impl true
  @spec anchorize(String.t()) :: String.t()
  def anchorize(text) when is_binary(text), do: MDExPure.Anchorizer.new() |> MDExPure.Anchorizer.anchorize(text) |> elem(0)

  @doc ~S"""
  Returns whether a URL is considered dangerous, as comrak's `dangerous_url` does.
  Returns a boolean for every binary, including one that is not valid UTF-8.

  ## Examples

      iex> MDExPure.dangerous_url?("javascript:alert(1)")
      true

      iex> MDExPure.dangerous_url?("https://elixir-lang.org")
      false
  """
  @impl true
  @spec dangerous_url?(String.t()) :: boolean()
  def dangerous_url?(url) when is_binary(url), do: Html.dangerous_url(url)

  @impl true
  @doc """
  Sanitizes and escapes HTML with the options and defaults of `MDEx.safe_html/2`, as `MDExNative.safe_html/2` does.

  `sanitize:` takes a keyword list or a map of the sanitize options of `MDEx.Options`, merged over
  `MDEx.Options.default_sanitize_options/0`, or `:clean` for ammonia's own allowlists. Without `sanitize:` it sanitizes
  with `MDEx.Options.default_sanitize_options/0`. The HTML is parsed as a browser parses the content of a `div`, the
  elements, attributes and URLs the options do not allow are removed, as ammonia removes them, and the tree is written
  back as HTML. `sanitize: false` and `sanitize: nil` do not sanitize. `url_relative: {:rewrite_with_base, url}` and
  `url_relative: {:rewrite_with_root, {root, path}}` raise `MDEx.UnsupportedOptionError`, because rewriting relative
  URLs is not ported yet.

  Then `{` and `}` in the text of every `code` element become `&lbrace;` and `&rbrace;`
  unless `escape: [curly_braces_in_code: false]`, and unless `escape: [content: false]` the whole string is then
  escaped as the v_htmlescape crate escapes it. An unknown option, at the top level or
  inside `:escape`, and options that are not a keyword list raise `NimbleOptions.ValidationError`, as in
  `MDEx.safe_html/2`. As there, `escape: nil` gives the defaults and an `escape:` value of `nil` means `true`.
  HTML that is not valid UTF-8 and any other `escape:` value that is not a boolean raise
  `ArgumentError`, as in mdex_native.

  ## Examples

      iex> MDExPure.safe_html(~s|<b onclick="x()">a</b><script>s()</script><code>{b}</code>|, escape: [content: false])
      "<b>a</b><code>&lbrace;b&rbrace;</code>"

      iex> MDExPure.safe_html(~s|<b onclick="x()">a</b>|)
      "&lt;b&gt;a&lt;&#x2f;b&gt;"

      iex> MDExPure.safe_html("<code>{a}</code>", sanitize: false)
      "&lt;code&gt;&lbrace;a&rbrace;&lt;&#x2f;code&gt;"

      iex> MDExPure.safe_html("<code>{a}</code>", sanitize: false, escape: [content: false])
      "<code>&lbrace;a&rbrace;</code>"
  """
  @spec safe_html(html(),
          sanitize: nil | false | atom() | keyword() | {:custom, map()},
          escape: [content: boolean(), curly_braces_in_code: boolean()]
        ) ::
          html()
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
          [:sanitize | :syntax_highlight | :budget],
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
          [:sanitize | :syntax_highlight | :budget],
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

  @spec set?(:sanitize | :syntax_highlight | :budget, MDEx.Options.t()) :: boolean()
  defp set?(:sanitize, %MDEx.Options{sanitize: sanitize}), do: not Sanitizer.ported?(sanitize)

  defp set?(:syntax_highlight, options) do
    case engine(options) do
      nil -> false
      :makeup -> not Makeup.available?()
      :lumis -> not Lumis.available?()
      _engine -> true
    end
  end

  defp set?(:budget, %MDEx.Options{budget: budget}), do: Enum.any?(budget, fn {_limit, value} -> value not in [nil, 0] end)
end
