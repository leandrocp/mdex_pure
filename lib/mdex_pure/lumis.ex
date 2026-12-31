defmodule MDExPure.Lumis do
  @moduledoc false

  alias Lumis.Formatter.HTML

  @compile {:no_warn_undefined, [Lumis, HTML, Lumis.Languages, Lumis.Theme]}

  @formatters [:html_inline, :html_linked, :html_multi_themes, :terminal, :bbcode_scoped]
  @inline_settings [:structure, :theme, :pre_class, :pre_attrs, :code_attrs, :italic, :include_highlights, :highlight_lines, :line_numbers, :header]
  @linked_settings [:structure, :pre_class, :pre_attrs, :code_attrs, :highlight_lines, :line_numbers, :header]
  @generated_pre_attributes ~w(lang data-meta data-sourcepos data-math-style)
  @default_theme "onedark"
  @dark_line_color "#3b4252"
  @light_line_color "#e7eaf0"

  @typedoc "The options of `Lumis.highlight/2` as `mdex_native` reads them: keyword lists, the deprecated top-level options applied to the formatter, and theme names resolved."
  @type t :: keyword()

  @typedoc "An HTML attribute, named by a string."
  @type attribute :: {name :: String.t(), value :: String.t()}

  @typedoc "A built-in `Lumis.highlight/2` formatter and its options."
  @type formatter :: {:html_inline | :html_linked | :html_multi_themes | :terminal | :bbcode_scoped, keyword()}

  @typedoc "The HTML of a fence up to and including its `</code></pre>`, and the close tag of its `header:`, if it has one."
  @type block :: {html :: String.t(), close_tag :: String.t() | nil}

  @doc """
  Whether lumis 0.10.14 or later is installed.
  """
  @spec available?() :: boolean()
  def available?, do: Code.ensure_loaded?(Lumis) and function_exported?(Lumis, :parse_code_fence_meta, 1)

  @doc """
  Reads the `opts:` of `syntax_highlight: [engine: :lumis, opts: opts]` as `mdex_native` does, and validates them with
  `Lumis.validate_options!/1`.
  """
  @spec validate(keyword() | map() | term()) :: {:ok, t()} | {:error, NimbleOptions.ValidationError.t()}
  def validate(opts) do
    with :ok <- proper(opts),
         {:ok, opts} <- keyword(opts, "expected a keyword list or a map"),
         {:ok, formatter} <- formatter(Keyword.get(opts, :formatter)),
         {:ok, inline_style} <- inline_style(opts[:inline_style]) do
      formatter = with_deprecated(formatter, inline_style, theme(opts[:theme]), opts[:pre_class])
      opts = opts |> Keyword.drop([:theme, :pre_class, :inline_style, :language, :annotations]) |> Keyword.put(:formatter, formatter)
      opts = Keyword.replace_lazy(opts, :budget, &(&1 |> keyword("") |> elem(1)))
      Lumis.validate_options!(opts)
      {:ok, Keyword.update!(opts, :formatter, &upright_terminal/1)}
    end
  rescue
    error in NimbleOptions.ValidationError -> invalid(Exception.message(error))
  end

  @spec proper(term()) :: :ok | {:error, NimbleOptions.ValidationError.t()}
  defp proper(opts) do
    if proper?(opts), do: :ok, else: invalid("expected no improper list, got: #{inspect(opts)}")
  end

  @spec proper?(term()) :: boolean()
  defp proper?([head | tail]) when is_list(tail), do: proper?(head) and proper?(tail)
  defp proper?([_head | _tail]), do: false
  defp proper?(tuple) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> Enum.all?(&proper?/1)
  defp proper?(map) when is_map(map) and not is_struct(map), do: Enum.all?(map, fn {key, value} -> proper?(key) and proper?(value) end)
  defp proper?(_term), do: true

  @spec keyword(term(), String.t()) :: {:ok, keyword()} | {:error, NimbleOptions.ValidationError.t()}
  defp keyword(nil, _message), do: {:ok, []}
  defp keyword(map, message) when is_map(map) and not is_struct(map), do: map |> Map.to_list() |> keyword(message)

  defp keyword(list, message) when is_list(list) do
    if Keyword.keyword?(list), do: {:ok, list}, else: invalid("#{message}, got: #{inspect(list)}")
  end

  defp keyword(value, message), do: invalid("#{message}, got: #{inspect(value)}")

  @spec formatter(term()) :: {:ok, formatter()} | {:error, NimbleOptions.ValidationError.t()}
  defp formatter(nil), do: {:ok, {:html_inline, []}}
  defp formatter(name) when is_atom(name), do: formatter({name, []})

  defp formatter({name, options}) when name in @formatters do
    with {:ok, options} <- keyword(options, "invalid value for :formatter option: invalid options given to #{name}") do
      {:ok, {name, Enum.map(options, &formatter_option/1)}}
    end
  end

  defp formatter({name, _options}) when is_atom(name),
    do: invalid("invalid value for :formatter option: unknown formatter #{inspect(name)}, expected one of #{inspect(@formatters)}")

  defp formatter(other),
    do: invalid("invalid value for :formatter option: expected a formatter such as :html_inline or {:html_inline, options}, got: #{inspect(other)}")

  @spec inline_style(term()) :: {:ok, boolean() | nil} | {:error, NimbleOptions.ValidationError.t()}
  defp inline_style(inline_style) when is_boolean(inline_style) or is_nil(inline_style), do: {:ok, inline_style}
  defp inline_style(other), do: invalid("invalid value for :inline_style option: expected a boolean, got: #{inspect(other)}")

  @spec formatter_option({atom(), term()}) :: {atom(), term()}
  defp formatter_option({:theme, theme}), do: {:theme, theme(theme)}

  defp formatter_option({:themes, themes}) when not is_nil(themes) do
    case keyword(themes, "") do
      {:ok, themes} -> {:themes, Enum.map(themes, fn {name, theme} -> {name, named_theme(theme)} end)}
      {:error, _error} -> {:themes, themes}
    end
  end

  defp formatter_option({key, value}) when key in [:header, :highlight_lines] and is_list(value) do
    if Keyword.keyword?(value), do: {key, Map.new(value)}, else: {key, value}
  end

  defp formatter_option(option), do: option

  @spec theme(term()) :: term()
  defp theme({:string, name}), do: theme(name)
  defp theme({:theme, theme}), do: theme
  defp theme(name) when is_binary(name), do: Lumis.Theme.get(name |> String.downcase() |> String.replace(" ", "")) || name
  defp theme(theme), do: theme

  @spec named_theme(term()) :: term()
  defp named_theme(name) when is_binary(name), do: Lumis.Theme.get(name) || name
  defp named_theme(theme), do: theme(theme)

  @spec with_deprecated(formatter(), boolean() | nil, term(), String.t() | nil) :: formatter()
  defp with_deprecated({name, options}, inline_style, theme, pre_class) do
    {name, options} =
      case {inline_style, name} do
        {true, :html_inline} -> {name, options}
        {false, :html_linked} -> {name, options}
        {nil, _name} -> {name, options}
        {true, _name} -> {:html_inline, settings(name, options, @inline_settings)}
        {false, _name} -> {:html_linked, linked_settings(settings(name, options, @linked_settings))}
      end

    options = if theme && name in [:html_inline, :terminal], do: Keyword.put(options, :theme, theme), else: options
    options = if pre_class && name in [:html_inline, :html_linked, :html_multi_themes], do: Keyword.put(options, :pre_class, pre_class), else: options
    {name, options}
  end

  @spec settings(atom(), keyword(), [atom()]) :: keyword()
  defp settings(name, options, keys) do
    case options[:highlight_lines] do
      %{lines: lines} = highlight_lines ->
        Keyword.put(options, :highlight_lines, %{
          lines: lines,
          style: line_style(name, highlight_lines),
          class: line_class(name, highlight_lines[:class])
        })

      _highlight_lines ->
        options
    end
    |> Keyword.take(keys)
  end

  @spec line_style(atom(), map()) :: :theme | String.t() | nil
  defp line_style(:html_multi_themes, highlight_lines), do: Map.get(highlight_lines, :style, :theme)
  defp line_style(_name, _highlight_lines), do: :theme

  @spec line_class(atom(), String.t() | nil) :: String.t() | nil
  defp line_class(:html_linked, nil), do: "l-highlighted"
  defp line_class(_name, class), do: class

  @spec linked_settings(keyword()) :: keyword()
  defp linked_settings(options) do
    case options[:highlight_lines] do
      %{lines: lines, class: class} -> Keyword.put(options, :highlight_lines, %{lines: lines, class: class || "l-highlighted"})
      _highlight_lines -> options
    end
  end

  @spec invalid(String.t()) :: {:error, NimbleOptions.ValidationError.t()}
  defp invalid(message),
    do:
      {:error,
       %NimbleOptions.ValidationError{
         key: :syntax_highlight,
         message: "invalid value for :syntax_highlight option: invalid value for :opts option: " <> message
       }}

  @doc """
  The HTML Lumis writes for a fence of `lang` with the decorators in `meta`, its `<pre>` carrying `pre_attributes`.
  """
  @spec highlight_block(code :: String.t(), lang :: String.t(), meta :: String.t(), [attribute()], t()) ::
          {:ok, block()} | {:error, String.t()}
  def highlight_block(code, lang, meta, pre_attributes, options) do
    source = String.replace_suffix(code, "\n", "")
    meta = Lumis.parse_code_fence_meta(meta)
    authored = Enum.reject(pre_attributes, fn {name, _value} -> name in @generated_pre_attributes end)
    {name, formatter_options} = block_formatter(options[:formatter], meta)
    formatter_options = Keyword.update(formatter_options, :pre_attrs, authored, &(&1 ++ authored))
    close_tag = with %{close_tag: close_tag} <- formatter_options[:header], do: close_tag
    language = Lumis.Languages.guess(lang, source)

    with {:ok, html} <- render(source, name, formatter_options, language, options),
         do: {:ok, {String.replace_suffix(html, close_tag || "", ""), close_tag}}
  end

  @doc """
  The `<code>` element Lumis writes for inline code of `lang`, carrying `attributes`.
  """
  @spec highlight_inline(code :: String.t(), lang :: String.t(), [attribute()], t()) :: {:ok, String.t()} | {:error, String.t()}
  def highlight_inline(code, lang, attributes, options) do
    {name, formatter_options} = block_formatter(options[:formatter], Lumis.parse_code_fence_meta(""))
    formatter_options = Keyword.merge(formatter_options, structure: :inline, header: nil)
    code_attributes = code_attributes(name, formatter_options, attributes)
    language = if Lumis.Languages.get(lang), do: lang, else: "plaintext"

    with {:ok, html} <- render(code, name, formatter_options, language, options),
         do: {:ok, HTML.open_tag("code", code_attributes) <> html <> "</code>"}
  end

  @doc """
  Adds the CSS variables `:html_multi_themes` writes to the `filter_style_properties:` of `sanitize`, when it lists them.
  """
  @spec sanitize_options(:clean | map(), t()) :: :clean | map()
  def sanitize_options(%{filter_style_properties: properties} = sanitize, options) when is_list(properties) do
    case options[:formatter] do
      {:html_multi_themes, formatter_options} ->
        prefix = formatter_options[:css_variable_prefix] || "--lumis"
        names = for {theme, _value} <- formatter_options[:themes], name <- HTML.css_variable_names(prefix, to_string(theme)), do: name
        %{sanitize | filter_style_properties: properties ++ names}

      _formatter ->
        sanitize
    end
  end

  def sanitize_options(sanitize, _options), do: sanitize

  @spec render(String.t(), atom(), keyword(), String.t(), t()) :: {:ok, String.t()} | {:error, String.t()}
  defp render(source, name, formatter_options, language, options) do
    options = Keyword.merge(options, formatter: {name, Keyword.put(formatter_options, :language, language)}, annotations: [])

    case Lumis.highlight(source, options) do
      {:ok, html} -> {:ok, html}
      {:error, error} -> {:error, Exception.message(error)}
    end
  end

  @spec code_attributes(atom(), keyword(), [attribute()]) :: [{atom() | String.t(), String.t()}]
  defp code_attributes(:html_inline, options, attributes), do: HTML.pre_attrs(theme: options[:theme], attrs: attributes)

  defp code_attributes(:html_multi_themes, options, attributes) do
    HTML.multi_themes_pre_attrs(
      themes: options[:themes],
      default_theme: options[:default_theme],
      css_variable_prefix: options[:css_variable_prefix],
      attrs: attributes
    )
  end

  defp code_attributes(:html_linked, _options, attributes), do: HTML.pre_attrs(attrs: attributes)

  @spec block_formatter(formatter(), Lumis.CodeFenceMeta.t()) :: {:html_inline | :html_linked | :html_multi_themes, keyword()}
  defp block_formatter({:html_inline, options}, meta), do: {:html_inline, html_inline(options, meta)}

  defp block_formatter({:html_linked, options}, meta) do
    {:html_linked,
     Keyword.merge(options,
       structure: :block,
       pre_class: meta.pre_class || options[:pre_class],
       highlight_lines: linked_highlight_lines(meta) || options[:highlight_lines]
     )}
  end

  defp block_formatter({:html_multi_themes, options}, %{theme: theme} = meta) when is_binary(theme),
    do: {:html_inline, options |> Keyword.take(@inline_settings) |> html_inline(meta)}

  defp block_formatter({:html_multi_themes, options}, meta) do
    {:html_multi_themes,
     Keyword.merge(options,
       structure: :block,
       pre_class: meta.pre_class || options[:pre_class],
       include_highlights: include_highlights(meta, options),
       highlight_lines: multi_themes_highlight_lines(options, meta)
     )}
  end

  defp block_formatter({:terminal, options}, meta) do
    meta = %{meta | theme: meta.theme && upright(theme(meta.theme))}
    {:html_inline, html_inline([theme: options[:theme], line_numbers: options[:line_numbers] || false], meta)}
  end

  defp block_formatter({:bbcode_scoped, _options}, meta) do
    {:html_inline,
     [
       structure: :block,
       theme: nil,
       pre_class: meta.pre_class,
       include_highlights: meta.include_highlights || false,
       highlight_lines: inline_highlight_lines(meta, nil)
     ]}
  end

  @spec html_inline(keyword(), Lumis.CodeFenceMeta.t()) :: keyword()
  defp html_inline(options, meta) do
    theme = theme(meta.theme) || options[:theme] || @default_theme

    Keyword.merge(options,
      structure: :block,
      theme: theme,
      pre_class: meta.pre_class || options[:pre_class],
      include_highlights: include_highlights(meta, options),
      highlight_lines: (meta.highlight_lines && inline_highlight_lines(meta, line_background(theme))) || options[:highlight_lines]
    )
  end

  @spec upright_terminal(formatter()) :: formatter()
  defp upright_terminal({:terminal, options}), do: {:terminal, Keyword.put(options, :theme, upright(options[:theme] || @default_theme))}
  defp upright_terminal(formatter), do: formatter

  @spec upright(String.t() | struct()) :: struct() | String.t()
  defp upright(name) when is_binary(name), do: if(theme = Lumis.Theme.get(name), do: upright(theme), else: name)
  defp upright(theme), do: Lumis.Theme.map_styles(theme, fn _scope, style -> %{style | italic: false} end)

  @spec include_highlights(Lumis.CodeFenceMeta.t(), keyword()) :: boolean()
  defp include_highlights(%{include_highlights: nil}, options), do: options[:include_highlights] || false
  defp include_highlights(%{include_highlights: include_highlights}, _options), do: include_highlights

  @spec inline_highlight_lines(Lumis.CodeFenceMeta.t(), String.t() | nil) ::
          %{lines: [Range.t()], style: :theme | String.t() | nil, class: String.t() | nil} | nil
  defp inline_highlight_lines(%{highlight_lines: nil}, _default_style), do: nil

  defp inline_highlight_lines(meta, default_style),
    do: %{lines: meta.highlight_lines, style: meta.highlight_lines_style || default_style, class: meta.highlight_lines_class}

  @spec linked_highlight_lines(Lumis.CodeFenceMeta.t()) :: %{lines: [Range.t()], class: String.t()} | nil
  defp linked_highlight_lines(%{highlight_lines: nil}), do: nil
  defp linked_highlight_lines(meta), do: %{lines: meta.highlight_lines, class: meta.highlight_lines_class || "highlighted"}

  @spec multi_themes_highlight_lines(keyword(), Lumis.CodeFenceMeta.t()) :: map() | nil
  defp multi_themes_highlight_lines(options, meta) do
    background = multi_themes_line_background(options)

    case inline_highlight_lines(meta, background) || options[:highlight_lines] do
      nil -> nil
      lines -> if Map.get(lines, :style, :theme) == :theme, do: Map.put(lines, :style, background), else: lines
    end
  end

  @spec multi_themes_line_background(keyword()) :: String.t()
  defp multi_themes_line_background(options) do
    prefix = options[:css_variable_prefix] || "--lumis"

    case options[:default_theme] do
      "light-dark()" ->
        "background-color: #{@light_line_color}; background-color: light-dark(#{@light_line_color}, #{@dark_line_color});"

      default_theme ->
        options[:themes]
        |> Map.new(fn {name, theme} -> {to_string(name), theme} end)
        |> Enum.sort_by(fn {name, _theme} -> {name != default_theme, name} end)
        |> Enum.map_join(" ", fn
          {^default_theme, theme} -> line_background(theme)
          {name, theme} -> "#{prefix}-#{HTML.sanitize_theme_name(name)}-bg:#{line_color(theme)};"
        end)
    end
  end

  @spec line_background(String.t() | struct()) :: String.t()
  defp line_background(theme), do: "background-color: #{line_color(theme)};"

  @spec line_color(String.t() | struct()) :: String.t()
  defp line_color(%{appearance: :light}), do: @light_line_color
  defp line_color(%{appearance: _appearance}), do: @dark_line_color

  defp line_color(name) when is_binary(name) do
    case Lumis.Theme.get(name) do
      nil -> if String.contains?(String.downcase(name), "light"), do: @light_line_color, else: @dark_line_color
      theme -> line_color(theme)
    end
  end
end
