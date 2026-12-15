defmodule MDExPure.Options do
  @uint64 0..18_446_744_073_709_551_615
  @groups [:extension, :parse, :render, :budget]

  @extension_schema [
    strikethrough: [
      type: :boolean,
      default: false,
      doc: "Enables the [strikethrough extension](https://github.github.com/gfm/#strikethrough-extension-) from the GFM spec."
    ],
    tagfilter: [
      type: :boolean,
      default: false,
      doc: "Enables the [tagfilter extension](https://github.github.com/gfm/#disallowed-raw-html-extension-) from the GFM spec."
    ],
    table: [
      type: :boolean,
      default: false,
      doc: "Enables the [table extension](https://github.github.com/gfm/#tables-extension-) from the GFM spec."
    ],
    grid_table: [
      type: :boolean,
      default: false,
      doc:
        "Enables [Pandoc-style grid tables](https://comrak.ee/extensions/grid-table.html), whose cells hold blocks and can span columns and rows. See `MDExPure.GridTable`."
    ],
    autolink: [
      type: :boolean,
      default: false,
      doc: "Enables the [autolink extension](https://github.github.com/gfm/#autolinks-extension-) from the GFM spec."
    ],
    tasklist: [
      type: :boolean,
      default: false,
      doc: "Enables the [task list extension](https://github.github.com/gfm/#task-list-items-extension-) from the GFM spec."
    ],
    superscript: [
      type: :boolean,
      default: false,
      doc: "Enables superscript text using single carets: `^a^`."
    ],
    header_id_prefix: [
      type: {:or, [{:custom, __MODULE__, :utf8, []}, nil]},
      default: nil,
      doc: "Enables the header IDs extension, with the given ID prefix."
    ],
    header_id_prefix_in_href: [
      type: :boolean,
      default: false,
      doc: "When enabled alongside `header_id_prefix`, the prefix is also applied to the `href` anchor in the generated link."
    ],
    footnotes: [
      type: :boolean,
      default: false,
      doc: "Enables the footnotes extension per cmark-gfm."
    ],
    inline_footnotes: [
      type: :boolean,
      default: false,
      doc: "With `:footnotes`, enables inline footnotes with `^[footnote content]` syntax."
    ],
    description_lists: [
      type: :boolean,
      default: false,
      doc: "Enables the description lists extension."
    ],
    front_matter_delimiter: [
      type: {:or, [{:custom, __MODULE__, :utf8, []}, nil]},
      default: nil,
      doc: "Enables the front matter extension, with the given delimiter, such as `\"---\"`."
    ],
    multiline_block_quotes: [
      type: :boolean,
      default: false,
      doc: "Enables the multiline block quotes extension: lines between `>>>` fences."
    ],
    alerts: [
      type: :boolean,
      default: false,
      doc: "Enables GitHub style alerts."
    ],
    ofm_callouts: [
      type: :boolean,
      default: false,
      doc:
        "Enables Obsidian callouts with arbitrary types, metadata, Markdown titles, and fold markers. Takes precedence over alerts; folding behavior requires application CSS/JavaScript."
    ],
    ofm_comments: [
      type: :boolean,
      default: false,
      doc: "Enables Obsidian `%%` comments. As in Obsidian, the HTML leaves them out; the document and the XML keep them."
    ],
    ofm_block_ids: [
      type: :boolean,
      default: false,
      doc:
        "Enables [Obsidian block identifiers](https://comrak.ee/extensions/ofm-block-ids.html): a trailing `^name` becomes a `MDExPure.BlockId`, and HTML renders it as `id=\"^name\"` on the block it ends."
    ],
    math_dollars: [
      type: :boolean,
      default: false,
      doc: "Enables math using dollar syntax."
    ],
    math_dollars_block: [
      type: :boolean,
      default: false,
      doc:
        "With `:math_dollars`, parses lines between `$$` fences as a [display math block](https://comrak.ee/extensions/math-dollars-block.html), `MDExPure.MathBlock`, instead of a paragraph of inline math."
    ],
    math_latex: [
      type: :boolean,
      default: false,
      doc: "Enables math using LaTeX-style `\\(...\\)` and `\\[...\\]` delimiters."
    ],
    math_code: [
      type: :boolean,
      default: false,
      doc: "Enables the [math code extension](https://github.github.com/gfm/#math-code) from the GFM spec."
    ],
    shortcodes: [
      type: :boolean,
      default: false,
      doc: "Phrases wrapped inside of `:` blocks, such as `:rocket:`, are replaced with emojis."
    ],
    wikilinks_title_after_pipe: [
      type: :boolean,
      default: false,
      doc: "Enables wikilinks using title after pipe syntax: `[[url|title]]`."
    ],
    wikilinks_title_before_pipe: [
      type: :boolean,
      default: false,
      doc: "Enables wikilinks using title before pipe syntax: `[[title|url]]`."
    ],
    wikilinks_ignore_embeds: [
      type: :boolean,
      default: false,
      doc: "Leaves `![[url]]` embeds as literal text while still parsing ordinary wikilinks. Requires one of the wikilink title options."
    ],
    underline: [
      type: :boolean,
      default: false,
      doc: "Enables underlines using double underscores."
    ],
    subscript: [
      type: :boolean,
      default: false,
      doc: "Enables subscript text using single tildes."
    ],
    spoiler: [
      type: :boolean,
      default: false,
      doc: "Enables spoilers using double vertical bars."
    ],
    greentext: [
      type: :boolean,
      default: false,
      doc: "Requires at least one space after a `>` character to generate a blockquote, and restarts blockquote nesting across unique lines of input."
    ],
    subtext: [
      type: :boolean,
      default: false,
      doc: "Enables Discord-style subtext: a line that starts with `-# `."
    ],
    highlight: [
      type: :boolean,
      default: false,
      doc: "Enables the highlight extension using double equals `==highlighted text==`, which renders a `<mark>`."
    ],
    insert: [
      type: :boolean,
      default: false,
      doc: "Enables the insert extension using double plus `++inserted text++`, which renders an `<ins>`."
    ],
    image_url_rewriter: [
      type: {:or, [{:custom, __MODULE__, :utf8, []}, nil]},
      default: nil,
      doc: """
      Rewrites image URLs with a string template, in which every `{@url}` is replaced by the URL.

      Given the image `![alt text](http://unsafe.com/image.png)` and `image_url_rewriter: "https://example.com?url={@url}"`,
      renders `<p><img src="https://example.com?url=http://unsafe.com/image.png" alt="alt text" /></p>`.
      """
    ],
    link_url_rewriter: [
      type: {:or, [{:custom, __MODULE__, :utf8, []}, nil]},
      default: nil,
      doc: """
      Rewrites link URLs with a string template, in which every `{@url}` is replaced by the URL.

      Given the link `[my link](http://unsafe.example.com/bad)` and `link_url_rewriter: "https://safe.example.com/norefer?url={@url}"`,
      renders `<p><a href="https://safe.example.com/norefer?url=http://unsafe.example.com/bad">my link</a></p>`.
      """
    ],
    cjk_friendly_emphasis: [
      type: :boolean,
      default: false,
      doc: "Recognizes many emphasis that appear in CJK contexts but are not recognized by plain CommonMark."
    ],
    header_attributes: [
      type: :boolean,
      default: false,
      doc: "Enables attributes on headings: `# Title {#id .class key=value}`."
    ],
    fenced_code_attributes: [
      type: :boolean,
      default: false,
      doc: "Enables attributes on fenced code blocks."
    ],
    inline_code_attributes: [
      type: :boolean,
      default: false,
      doc: "Enables attributes on inline code spans."
    ],
    link_attributes: [
      type: :boolean,
      default: false,
      doc: "Enables attributes on links and images."
    ],
    phoenix_heex: [
      type: :boolean,
      default: false,
      doc: "Enables Phoenix HEEx components and expressions."
    ],
    block_directive: [
      type: :boolean,
      default: false,
      doc: "Enables the container block directive extension. Uses `:::info` syntax to create `<div class=\"info\">` blocks."
    ]
  ]

  @parse_schema [
    smart: [
      type: :boolean,
      default: false,
      doc: "Punctuation (quotes, full-stops and hyphens) are converted into 'smart' punctuation."
    ],
    default_info_string: [
      type: {:or, [{:custom, __MODULE__, :utf8, []}, nil]},
      default: nil,
      doc: "The default info string for fenced code blocks."
    ],
    relaxed_tasklist_matching: [
      type: :boolean,
      default: false,
      doc: "Accepts any symbol in a task list item's brackets, not only a space, `x` or `X`."
    ],
    relaxed_autolinks: [
      type: :boolean,
      default: false,
      doc:
        "Relax parsing of autolinks, allow links to be detected inside brackets and allow all url schemes. It is intended to allow a very specific type of autolink detection, such as `[this http://and.com that]` or `{http://foo.com}`, on a best can basis."
    ],
    ignore_setext: [
      type: :boolean,
      default: false,
      doc: "Ignore setext headings in input."
    ],
    tasklist_in_table: [
      type: :boolean,
      default: false,
      doc: "Parse a tasklist item if it's the only content of a table cell."
    ],
    leave_footnote_definitions: [
      type: :boolean,
      default: false,
      doc: "Leave footnote definitions inline instead of moving them to the end of the document."
    ],
    leave_link_reference_definitions: [
      type: :boolean,
      default: false,
      doc:
        "Keep link reference definitions in the document as `MDExPure.LinkReferenceDefinition` nodes instead of removing them while parsing. Links that use them still hold their own url and title."
    ],
    escaped_char_spans: [
      type: :boolean,
      default: false,
      doc: "Keep escaped characters as `MDExPure.Escaped` nodes, so the renderers can tell them apart."
    ],
    sourcepos_chars: [
      type: :boolean,
      default: false,
      doc:
        "Convert byte-based columns in source positions to character-based columns, so that multi-byte UTF-8 characters occupy one column instead of multiple."
    ]
  ]

  @render_schema [
    hardbreaks: [
      type: :boolean,
      default: false,
      doc: "[Soft line breaks](http://spec.commonmark.org/0.27/#soft-line-breaks) in the input translate into hard line breaks in the output."
    ],
    github_pre_lang: [
      type: :boolean,
      default: false,
      doc: "GitHub-style `<pre lang=\"xyz\">` is used for fenced code blocks with info tags."
    ],
    full_info_string: [
      type: :boolean,
      default: false,
      doc: "Enable full info strings for code blocks."
    ],
    width: [
      type: {:in, @uint64},
      default: 0,
      doc: "The wrap column when outputting CommonMark."
    ],
    unsafe: [
      type: :boolean,
      default: false,
      doc: "Allow rendering of raw HTML and potentially dangerous links."
    ],
    escape: [
      type: :boolean,
      default: false,
      doc: "Escape raw HTML instead of clobbering it."
    ],
    list_style: [
      type: {:in, [:dash, :plus, :star]},
      default: :dash,
      doc: "The [bullet list marker](https://spec.commonmark.org/0.30/#bullet-list-marker) to use when outputting CommonMark."
    ],
    sourcepos: [
      type: :boolean,
      default: false,
      doc: "Include source position attributes in HTML and XML output."
    ],
    attributes: [
      type: :boolean,
      default: false,
      doc: """
      With `:unsafe`, render the attributes parsed by `:header_attributes`, `:fenced_code_attributes`,
      `:inline_code_attributes`, and `:link_attributes` on headings, code blocks (on the `<pre>`), code spans,
      links, and images. Without it, `:unsafe` renders them on links and images only.
      Attributes can run script like raw HTML can, so sanitize the output of untrusted input.
      """
    ],
    escaped_char_spans: [
      type: :boolean,
      default: false,
      doc: "Wrap escaped characters in a `<span data-escaped-char>` to allow any post-processing to recognize them."
    ],
    ignore_empty_links: [
      type: :boolean,
      default: false,
      doc: "Ignore empty links in input."
    ],
    gfm_quirks: [
      type: :boolean,
      default: false,
      doc: "Enables GFM quirks in HTML output which break CommonMark compatibility."
    ],
    prefer_fenced: [
      type: :boolean,
      default: false,
      doc: "Prefer fenced code blocks when outputting CommonMark."
    ],
    figure_with_caption: [
      type: :boolean,
      default: false,
      doc: "Render the image as a figure element with the title as its caption."
    ],
    tasklist_classes: [
      type: :boolean,
      default: false,
      doc: "Add classes to the output of the tasklist extension. This allows tasklists to be styled."
    ],
    ol_width: [
      type: {:in, @uint64},
      default: 0,
      doc: "The minimum marker width of an ordered list when outputting CommonMark. A width lower than 3 does nothing."
    ],
    experimental_minimize_commonmark: [
      type: :boolean,
      default: false,
      doc: """
      Minimise escapes used in CommonMark output by removing each individually and seeing if the resulting document roundtrips.
      Brute-force and expensive, but produces nicer output. The result may not in fact be minimal.
      """
    ],
    compact_html: [
      type: :boolean,
      default: false,
      doc: "Suppress newlines in pretty-printing."
    ],
    alert_style: [
      type: {:in, [:specific, :semantic]},
      default: :specific,
      doc: "Controls whether alerts render using specific or semantic HTML elements."
    ],
    grid_table_widths: [
      type: :boolean,
      default: false,
      doc: "Render a `<colgroup>` in grid tables with each column's share of the total width."
    ],
    grid_table_width_unit: [
      type: {:in, [:percent, :ch]},
      default: :percent,
      doc: """
      The unit of the widths written by `grid_table_widths`: `:percent` writes each column's share of the total width,
      and `:ch` writes each column's width in the source, in `ch`.
      """
    ]
  ]

  @budget_schema [
    parse_time: [type: {:or, [{:in, @uint64}, nil]}, doc: "Milliseconds the parse may take. `0` or `nil` means no limit."],
    parse_memory: [type: {:or, [{:in, @uint64}, nil]}, doc: "Bytes of heap the parse may hold. `0` or `nil` means no limit."]
  ]

  @schema NimbleOptions.new!(
            extension: [
              type: :keyword_list,
              keys: @extension_schema,
              default: [],
              doc: "Extensions. See comrak's [Extension](https://docs.rs/comrak/1.4.0/comrak/options/struct.Extension.html)."
            ],
            parse: [
              type: :keyword_list,
              keys: @parse_schema,
              default: [],
              doc: "Parsing behavior. See comrak's [Parse](https://docs.rs/comrak/1.4.0/comrak/options/struct.Parse.html)."
            ],
            render: [
              type: :keyword_list,
              keys: @render_schema,
              default: [],
              doc: "Rendering behavior. See comrak's [Render](https://docs.rs/comrak/1.4.0/comrak/options/struct.Render.html)."
            ],
            syntax_highlight: [
              type: {:or, [{:custom, __MODULE__, :syntax_highlight, []}, nil, {:in, [false]}]},
              default: nil,
              doc:
                "Syntax highlighting of code blocks, as a keyword list or a map with `:engine` (`:lumis` or `:syntect`), `:opts` and `:inline_code`. Not ported yet: checked for that shape and ignored, so a code block renders without highlighting."
            ],
            sanitize: [
              type: {:or, [nil, {:in, [false, :default, :clean]}, {:tuple, [{:in, [:custom]}, :map]}, :keyword_list]},
              default: nil,
              doc:
                "Sanitizes the HTML: `:default` or `:clean` with the default allowlists, a keyword list of allowlist changes, or `{:custom, map}` as MDEx builds it. `nil` and `false` turn it off. Not ported yet: `markdown_to_html/2` and `document_to_html/2` return `MDExPure.NotImplementedError` for any other value."
            ],
            budget: [
              type: :keyword_list,
              keys: @budget_schema,
              default: [],
              doc:
                "Limits on the parse, as a keyword list, a map or `nil`. Not ported yet: `parse_document/2`, `markdown_to_html/2` and `markdown_to_xml/2` return `MDExPure.NotImplementedError` when a limit is set to anything but `0` or `nil`."
            ]
          )

  @moduledoc """
  The options every function of `MDExPure` takes, validated with `NimbleOptions`.

  Options are a keyword list or a map, and so is each group in them; `nil` for a
  group is the same as leaving it out, and when a key is given twice the last one
  wins, as in `MDExNative.Comrak`. An option left out takes comrak's default, so `MDExPure.markdown_to_html(markdown, [])`
  renders what `MDExNative.Comrak.markdown_to_html(markdown, [])` does. MDEx
  passes its own defaults, which turn `relaxed_autolinks` and `inline_code_attributes` on.

  An unknown option, a value of the wrong type, or options that are not a keyword
  list or a map with atom keys make the function return `{:error, %NimbleOptions.ValidationError{}}`.

  ## Options

  #{NimbleOptions.docs(@schema)}
  """

  @type t :: unquote(NimbleOptions.option_typespec(@schema))

  @doc """
  Validates `options` and fills in comrak's default for every option left out.
  """
  @spec validate(keyword() | map()) :: {:ok, t()} | {:error, NimbleOptions.ValidationError.t()}
  def validate(options) when is_list(options) or is_map(options) do
    case to_keyword(options) do
      {:ok, options} ->
        grouped = Enum.map(options, &group/1)

        case Enum.find(grouped, fn {_key, value} -> is_list(value) and List.improper?(value) end) do
          nil ->
            NimbleOptions.validate(grouped, @schema)

          {key, value} ->
            {:error,
             %NimbleOptions.ValidationError{
               key: key,
               keys_path: [],
               value: value,
               message: "expected a keyword list for #{inspect(key)}, got: #{inspect(value)}"
             }}
        end

      :error ->
        {:error,
         %NimbleOptions.ValidationError{
           keys_path: [],
           value: options,
           message: "expected a keyword list or a map with atom keys, got: #{inspect(options)}"
         }}
    end
  end

  @spec group({atom(), term()}) :: {atom(), term()}
  defp group({key, value}) when key in @groups and (is_list(value) or is_map(value) or is_nil(value)) do
    case to_keyword(value) do
      {:ok, keyword} -> {key, keyword}
      :error -> {key, value}
    end
  end

  defp group(pair), do: pair

  @spec to_keyword(keyword() | map() | nil) :: {:ok, keyword()} | :error
  defp to_keyword(nil), do: {:ok, []}
  defp to_keyword(map) when is_map(map), do: if(Enum.all?(Map.keys(map), &is_atom/1), do: {:ok, Map.to_list(map)}, else: :error)
  defp to_keyword(list), do: if(Keyword.keyword?(list), do: {:ok, list |> Map.new() |> Map.to_list()}, else: :error)

  @doc false
  @spec syntax_highlight(term()) :: {:ok, keyword() | map()} | {:error, String.t()}
  def syntax_highlight(value) when is_list(value) or is_map(value) do
    with {:ok, keyword} <- to_keyword(value),
         true <- Keyword.get(keyword, :engine) in [nil, :lumis, :syntect],
         true <- Keyword.get(keyword, :inline_code) in [nil, true, false] do
      {:ok, value}
    else
      _ -> {:error, "expected a keyword list or a map with :engine as :lumis or :syntect and :inline_code as a boolean, got: #{inspect(value)}"}
    end
  end

  def syntax_highlight(value), do: {:error, "expected a keyword list or a map, got: #{inspect(value)}"}

  @doc false
  @spec utf8(term()) :: {:ok, String.t()} | {:error, String.t()}
  def utf8(value) when is_binary(value) do
    if String.valid?(value), do: {:ok, value}, else: {:error, "expected a UTF-8 string, got: #{inspect(value)}"}
  end

  def utf8(value), do: {:error, "expected a string, got: #{inspect(value)}"}
end
