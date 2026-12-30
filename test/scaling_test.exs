defmodule MDExPure.ScalingTest do
  use ExUnit.Case, async: true

  @size 2_000
  @max_growth 2.6

  @inputs [
    :nested_block_quotes,
    :block_quote_lines,
    :paragraphs,
    :one_long_paragraph,
    :list_items,
    :loose_list_items,
    :nested_lists,
    :empty_lines_in_nested_lists,
    :thematic_break_prefix,
    :fenced_code_lines,
    :indented_code_with_blank_lines,
    :html_block_lines,
    :reference_definitions,
    :nested_strong_emph,
    :emph_closers_without_openers,
    :emph_openers_without_closers,
    :link_closers_without_openers,
    :link_openers_without_closers,
    :mismatched_openers_and_closers,
    :openers_and_closers_multiple_of_3,
    :link_openers_and_emph_closers,
    :bracket_paren_pattern,
    :image_bracket_pattern,
    :nested_brackets,
    :backticks,
    :unclosed_inline_links,
    :unclosed_comments,
    :entities,
    :backslashes,
    :smart_quotes_in_emphasis,
    :kept_definitions,
    :kept_definitions_in_items,
    :front_matter_lines,
    :front_matter_unclosed,
    :heading_ids_equal,
    :heading_ids_taken_suffixes,
    :heading_ids_reserved_by_footnotes,
    :heading_ids_final_sigmas,
    :alert_marker_run,
    :alert_lines,
    :alert_spaces_before_type,
    :shortcode_colons,
    :shortcode_unclosed_names,
    :shortcode_unknown_names,
    :shortcodes,
    :attribute_bare_brace_openers,
    :attribute_bare_brace_openers_to_the_end,
    :attribute_heading_openers,
    :attribute_heading_quotes,
    :attribute_chain,
    :attribute_unclosed_quotes,
    :attribute_code_spans,
    :attribute_fence_lines,
    :delimiter_spoiler_openers,
    :delimiter_spoiler_runs,
    :delimiter_superscript_openers,
    :delimiter_subscript_mismatches,
    :delimiter_highlight_and_insert_openers,
    :delimiter_mixed_closers_without_openers,
    :delimiter_skipped_run,
    :delimiter_spoiler_table_cells,
    :delimiter_cjk_variation_selectors,
    :multiline_quote_pairs,
    :multiline_quote_long_fence,
    :multiline_quote_alerts,
    :multiline_quote_closing_over_open_blocks,
    :multiline_quote_unclosed_in_items,
    :greentext_lines,
    :greentext_marker_run,
    :subtext_lines,
    :description_list_terms,
    :description_list_loose_terms,
    :description_list_details,
    :description_list_loose_details,
    :description_list_loosened_group,
    :description_list_markers_without_term,
    :description_list_kept_definitions,
    :math_spans,
    :math_dollar_openers,
    :math_dollar_runs,
    :math_double_dollar_before_single_dollars,
    :math_escaped_dollars,
    :math_backslashes_before_dollars,
    :math_latex_openers,
    :math_latex_escaped_closers,
    :math_code_openers,
    :math_code_spans_without_closing_dollar,
    :math_blocks,
    :math_latex_blocks,
    :math_block_lines,
    :math_block_fences_in_items,
    :grid_table_rows,
    :grid_table_columns,
    :grid_table_square,
    :grid_table_cell_lines,
    :grid_table_line_breaks,
    :grid_table_row_span,
    :grid_table_column_span,
    :grid_table_top_corners_over_one_cell,
    :grid_table_plus_lines_in_a_cell,
    :grid_tables,
    :grid_tables_nested,
    :grid_table_without_bottom,
    :grid_tables_without_bottom,
    :grid_table_wide_characters,
    :grid_table_zero_width_border,
    :wikilinks,
    :wikilink_embeds,
    :wikilink_openers,
    :wikilink_open_bracket_run,
    :wikilink_pipes,
    :wikilink_escapes,
    :wikilink_multiline_labels,
    :wikilink_parts_over_the_limit,
    :wikilink_unclosed_long_parts,
    :wikilinks_in_table_cells,
    :callouts,
    :callouts_with_titles,
    :callout_nested_in_titles,
    :callout_nested_in_quotes,
    :callout_lazy_lines,
    :callout_long_type,
    :callout_long_metadata,
    :callout_type_words,
    :callout_title_separator_run,
    :callout_unclosed_markers,
    :callout_footnote_titles,
    :callout_reference_titles,
    :comment_inline,
    :comment_inline_unclosed_lines,
    :comment_inline_long,
    :comment_percent_run,
    :comment_single_percents,
    :comment_blocks,
    :comment_block_long,
    :comment_block_unclosed,
    :comment_block_reopened,
    :comment_block_closer_line,
    :comment_block_in_quotes,
    :comment_blocks_in_item,
    :inline_footnotes,
    :inline_footnote_paragraphs,
    :inline_footnote_openers,
    :inline_footnote_nested,
    :inline_footnote_empty,
    :inline_footnote_blank,
    :inline_footnote_long,
    :inline_footnote_lines,
    :inline_footnote_unclosed_lines,
    :inline_footnote_closers,
    :inline_footnote_escapes,
    :inline_footnote_cells,
    :block_id_paragraphs,
    :block_id_lines,
    :block_id_long_name,
    :block_id_long_line,
    :block_id_carets,
    :block_id_nested_quotes,
    :block_id_nested_lists,
    :block_id_quote_paragraphs,
    :block_id_items,
    :block_id_cells,
    :block_id_headings,
    :block_id_same_name,
    :block_id_nested_emphasis,
    :directive_nested,
    :directive_closed,
    :directive_unclosed_paragraphs,
    :directive_long_info,
    :directive_long_fence,
    :directive_short_closers,
    :directive_entity_info,
    :directive_escaped_info,
    :directive_in_quotes,
    :directive_in_items,
    :directive_indented_lines,
    :directive_colon_lines,
    :url_rewriter_links,
    :url_rewriter_long_url,
    :heex_open_braces,
    :heex_unclosed_expressions,
    :heex_unclosed_expressions_in_strings,
    :heex_unclosed_directives,
    :heex_unclosed_comments,
    :heex_tag_openers,
    :heex_tag_quotes,
    :heex_nested_tags,
    :heex_tag_lines,
    :heex_blocks,
    :heex_inlines,
    :heex_code_braces,
    :heex_code_unclosed_tags,
    :heex_code_unmatched_end_tags,
    :heex_code_script,
    :heex_code_declarations,
    :heex_code_raw_text_end_tags,
    :long_line_in_characters,
    :table_rows,
    :table_columns,
    :table_short_rows,
    :tables,
    :table_delimiter_rows_in_paragraph,
    :table_after_long_paragraph,
    :table_escaped_pipes_cell,
    :table_escaped_pipes_inlines,
    :table_escaped_pipes_paragraph,
    :autolink_urls,
    :autolink_url_failing_domains,
    :autolink_www_failing_domains,
    :autolink_www_trailing_punctuation_unreached,
    :autolink_emails,
    :autolink_email_non_literal,
    :autolink_email_after_escapes,
    :autolink_email_revisits,
    :autolink_emails_in_table_cell,
    :relaxed_autolink_url_dead_zone,
    :relaxed_autolink_www_dead_zone,
    :relaxed_autolink_failing_domains,
    :task_items,
    :task_nested_items,
    :task_table_cells,
    :footnote_definitions,
    :footnote_references,
    :footnote_references_to_one_definition,
    :footnote_nested_definitions,
    :footnote_duplicate_definitions,
    :footnote_definitions_left
  ]

  @table_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "table_"))
  @autolink_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "autolink_"))
  @relaxed_autolink_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "relaxed_autolink_"))
  @footnote_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "footnote_"))
  @heading_id_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "heading_ids_"))
  @attribute_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "attribute_"))
  @heex_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "heex_"))
  @delimiter_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "delimiter_"))

  for input <- @inputs, render <- [:to_html, :to_xml, :to_markdown] do
    test "#{input} takes linear work in #{render}" do
      work = work(input(unquote(input), @size), options(unquote(input)), unquote(render))
      doubled = work(input(unquote(input), 2 * @size), options(unquote(input)), unquote(render))

      assert doubled / work < @max_growth, "#{unquote(input)}: #{work} reductions at #{@size}, #{doubled} at #{2 * @size}"
    end
  end

  for {name, markdown, options} <- [
        {"NUL characters in a link reference definition", {"[a]: /u \"", <<0>>, "\"\n"}, []},
        {"lines of front matter", {"---\n", "\n", "---\n"}, [extension: [front_matter_delimiter: "---"]]}
      ] do
    test "a list of the #{name} is not built in memory" do
      {before, repeated, after_} = unquote(Macro.escape(markdown))
      markdown = before <> String.duplicate(repeated, 1_000_000) <> after_

      {pid, ref} =
        spawn_monitor(fn ->
          Process.flag(:max_heap_size, %{size: 2_000_000, kill: true, error_logger: false})
          {:ok, _document} = MDExPure.parse_document(markdown, unquote(options))
        end)

      assert_receive {:DOWN, ^ref, :process, ^pid, reason}, 30_000
      assert reason == :normal
    end
  end

  defp work(markdown, options, render) do
    input = if render == :to_markdown, do: elem(MDExPure.parse_document(markdown, options), 1), else: markdown

    task =
      Task.async(fn ->
        {:reductions, before} = Process.info(self(), :reductions)
        {:ok, _output} = apply(MDExPure, render, [input, options])
        {:reductions, after_} = Process.info(self(), :reductions)
        after_ - before
      end)

    Task.await(task, 60_000)
  end

  defp options(:smart_quotes_in_emphasis), do: [parse: [smart: true]]
  defp options(:long_line_in_characters), do: [parse: [sourcepos_chars: true], render: [sourcepos: true]]
  defp options(input) when input in [:kept_definitions, :kept_definitions_in_items], do: [parse: [leave_link_reference_definitions: true]]
  defp options(input) when input in [:tables | @table_inputs], do: [extension: [table: true], render: [sourcepos: true]]
  defp options(input) when input in @autolink_inputs, do: [extension: [autolink: true, table: true], parse: [smart: true], render: [sourcepos: true]]
  defp options(input) when input in @relaxed_autolink_inputs, do: [extension: [autolink: true], parse: [relaxed_autolinks: true]]

  defp options(input) when input in [:task_items, :task_nested_items, :task_table_cells],
    do: [extension: [tasklist: true, table: true, autolink: true], parse: [tasklist_in_table: true], render: [sourcepos: true]]

  defp options(input) when input in [:front_matter_lines, :front_matter_unclosed],
    do: [extension: [front_matter_delimiter: "---"], render: [sourcepos: true]]

  defp options(input) when input in [:alert_marker_run, :alert_lines, :alert_spaces_before_type],
    do: [extension: [alerts: true], render: [sourcepos: true]]

  defp options(input) when input in [:shortcode_colons, :shortcode_unclosed_names, :shortcode_unknown_names, :shortcodes],
    do: [extension: [shortcodes: true, autolink: true], render: [sourcepos: true]]

  defp options(input) when input in @attribute_inputs do
    [
      extension: [header_attributes: true, fenced_code_attributes: true, inline_code_attributes: true, link_attributes: true],
      render: [attributes: true, unsafe: true, sourcepos: true]
    ]
  end

  defp options(input) when input in @delimiter_inputs do
    extension = [:strikethrough, :subscript, :superscript, :highlight, :insert, :spoiler, :underline, :cjk_friendly_emphasis, :table]
    [extension: for(key <- extension, do: {key, true}), render: [sourcepos: true]]
  end

  @multiline_quote_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "multiline_quote_"))
  defp options(input) when input in @multiline_quote_inputs, do: [extension: [multiline_block_quotes: true, alerts: true], render: [sourcepos: true]]

  defp options(input) when input in [:greentext_lines, :greentext_marker_run, :subtext_lines],
    do: [extension: [greentext: true, subtext: true], render: [sourcepos: true]]

  @description_list_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "description_list_"))
  defp options(input) when input in @description_list_inputs,
    do: [extension: [description_lists: true], parse: [leave_link_reference_definitions: true], render: [sourcepos: true]]

  @math_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "math_"))
  defp options(input) when input in @math_inputs,
    do: [
      extension: [math_dollars: true, math_dollars_block: true, math_latex: true, math_latex_block: true, math_code: true],
      render: [sourcepos: true]
    ]

  @grid_table_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "grid_table"))
  defp options(input) when input in @grid_table_inputs,
    do: [extension: [grid_table: true], render: [sourcepos: true, grid_table_widths: true]]

  @wikilink_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "wikilink"))
  defp options(input) when input in @wikilink_inputs,
    do: [extension: [wikilinks_title_after_pipe: true, table: true], render: [sourcepos: true]]

  defp options(input) when input in [:url_rewriter_links, :url_rewriter_long_url],
    do: [extension: [image_url_rewriter: "https://r.example/?u={@url}&v={@url}", link_url_rewriter: "{@url}\#{@url}", autolink: true]]

  @directive_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "directive_"))
  defp options(input) when input in @directive_inputs,
    do: [extension: [block_directive: true, ofm_block_ids: true, table: true], render: [sourcepos: true]]

  @block_id_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "block_id"))
  defp options(input) when input in @block_id_inputs,
    do: [extension: [ofm_block_ids: true, table: true, header_id_prefix: ""], render: [sourcepos: true]]

  @inline_footnote_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "inline_footnote"))
  defp options(input) when input in @inline_footnote_inputs,
    do: [extension: [footnotes: true, inline_footnotes: true, table: true], render: [sourcepos: true]]

  @comment_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "comment"))
  defp options(input) when input in @comment_inputs, do: [extension: [ofm_comments: true], render: [sourcepos: true, unsafe: true]]

  @callout_inputs Enum.filter(@inputs, &String.starts_with?(Atom.to_string(&1), "callout"))
  defp options(input) when input in @callout_inputs,
    do: [extension: [ofm_callouts: true, footnotes: true], render: [sourcepos: true]]

  defp options(input) when input in @heex_inputs, do: [extension: [phoenix_heex: true], render: [unsafe: true, sourcepos: true]]
  defp options(input) when input in @heading_id_inputs, do: [extension: [header_id_prefix: "fn-", footnotes: true], render: [sourcepos: true]]
  defp options(:footnote_definitions_left), do: [extension: [footnotes: true], parse: [leave_footnote_definitions: true]]
  defp options(input) when input in @footnote_inputs, do: [extension: [footnotes: true], render: [sourcepos: true]]
  defp options(_input), do: [render: [unsafe: true]]

  defp input(:nested_block_quotes, n), do: String.duplicate("> ", n) <> "a\n"
  defp input(:block_quote_lines, n), do: String.duplicate("> a\n", n)
  defp input(:alert_marker_run, n), do: String.duplicate(">", n) <> " [!NOTE] t\n"
  defp input(:alert_lines, n), do: String.duplicate("> [!NOTE] t\n> a\n\n", n)
  defp input(:alert_spaces_before_type, n), do: String.duplicate(">" <> String.duplicate(" ", 50) <> "[!NOTE]\n", n)
  defp input(:attribute_bare_brace_openers, n), do: "[x](/u){a=" <> String.duplicate("[y](/u){ a=", n) <> "b <\n"
  defp input(:attribute_bare_brace_openers_to_the_end, n), do: "[x](/u){a=" <> String.duplicate("[y](/u){ a=", n) <> "b\n"
  defp input(:attribute_heading_openers, n), do: "# h" <> String.duplicate(" {a=b", n) <> " !}\n"
  defp input(:attribute_heading_quotes, n), do: "# h " <> String.duplicate("{a=\" ", n) <> "}\n"
  defp input(:attribute_chain, n), do: "`c`" <> String.duplicate("{.a k=v}", n) <> "\n"
  defp input(:attribute_unclosed_quotes, n), do: String.duplicate("`c`{a=\" ", n) <> "\n"
  defp input(:attribute_code_spans, n), do: String.duplicate("`c`{#i .k a=b} [l](/u){.m} ", n) <> "\n"
  defp input(:attribute_fence_lines, n), do: String.duplicate("``` rs {#c .d}\nx\n```\n", n)
  defp input(:delimiter_spoiler_openers, n), do: String.duplicate("||a ", n) <> "\n"
  defp input(:delimiter_spoiler_runs, n), do: String.duplicate("a|||", n) <> "\n"
  defp input(:delimiter_superscript_openers, n), do: String.duplicate("^a ^^b ", n) <> "\n"
  defp input(:delimiter_subscript_mismatches, n), do: String.duplicate("~a~~ ~~b~ ", n) <> "\n"
  defp input(:delimiter_highlight_and_insert_openers, n), do: String.duplicate("==a ++b ", n) <> "\n"
  defp input(:delimiter_mixed_closers_without_openers, n), do: String.duplicate("a== b++ c|| d^ e~ f__ ", n) <> "\n"
  defp input(:delimiter_skipped_run, n), do: "a" <> String.duplicate("~=+", n) <> "*b*" <> String.duplicate("+=~", n) <> "\n"
  defp input(:delimiter_spoiler_table_cells, n), do: "| a |\n| - |\n" <> String.duplicate("| ||b|c|| '|d' |\n", n)
  defp input(:delimiter_cjk_variation_selectors, n), do: String.duplicate("好\uFE00**.a** \u2018\uFE01__.b__ ", n) <> "\n"
  defp input(:multiline_quote_pairs, n), do: String.duplicate(">>>\na\n>>>\n", n)

  defp input(:multiline_quote_long_fence, n),
    do: String.duplicate(">", n) <> "\na\n" <> String.duplicate(">", n - 1) <> "\n" <> String.duplicate(">", n) <> "\n"

  defp input(:multiline_quote_alerts, n), do: String.duplicate(">>> [!NOTE] t\na\n>>>\n", n)
  defp input(:multiline_quote_closing_over_open_blocks, n), do: String.duplicate(">>>>\n- > - >>>\n>>>>\n", n)
  defp input(:multiline_quote_unclosed_in_items, n), do: String.duplicate("- >>>\n  a\n", n)
  defp input(:greentext_lines, n), do: String.duplicate(">a\n> b\nc\n", n)
  defp input(:greentext_marker_run, n), do: String.duplicate(">", n) <> "a\n" <> String.duplicate("> ", n) <> "b\n"
  defp input(:subtext_lines, n), do: String.duplicate("-# a *b*\n-#\n", n)
  defp input(:description_list_terms, n), do: String.duplicate("T\n: a\n\n", n)
  defp input(:description_list_loose_terms, n), do: String.duplicate("T\n\n: a\n\n", n)
  defp input(:description_list_details, n), do: "T\n" <> String.duplicate(": a\n", n)
  defp input(:description_list_loose_details, n), do: "T\n" <> String.duplicate(": a\n\n  b\n", n)
  defp input(:description_list_loosened_group, n), do: "T\n" <> String.duplicate(": a\n", n) <> ": b\n\n  c\n"
  defp input(:description_list_markers_without_term, n), do: String.duplicate(": a\n~\n", n)
  defp input(:description_list_kept_definitions, n), do: String.duplicate("T\n: a\n\n[r]: /u\n\n[s]: /v\nU\n\n: b\n\n", n)
  defp input(:math_spans, n), do: String.duplicate("$a$ $$b$$ \\(c\\) \\[d\\] $`e`$ ", n) <> "\n"
  defp input(:math_dollar_openers, n), do: String.duplicate("$a ", n) <> "\n"
  defp input(:math_dollar_runs, n), do: String.duplicate("$$$ ", n) <> String.duplicate("$", n) <> "\n"
  defp input(:math_double_dollar_before_single_dollars, n), do: "$$a" <> String.duplicate(" $b", n) <> "\n"
  defp input(:math_escaped_dollars, n), do: "$a" <> String.duplicate("\\$", n) <> " $$b" <> String.duplicate("\\$$ ", n) <> "\n"
  defp input(:math_backslashes_before_dollars, n), do: String.duplicate("$a" <> String.duplicate("\\", 51) <> "$ ", n) <> "\n"
  defp input(:math_latex_openers, n), do: String.duplicate("\\(a \\[b ", n) <> "\n"
  defp input(:math_latex_escaped_closers, n), do: String.duplicate("\\(a\\\\) \\[b\\\\] ", n) <> "\n"
  defp input(:math_code_openers, n), do: String.duplicate("$`a $``b ", n) <> "\n"
  defp input(:math_code_spans_without_closing_dollar, n), do: String.duplicate("$`a` ", n) <> "\n"
  defp input(:math_blocks, n), do: String.duplicate("$$\na\n$$\n", n)
  defp input(:math_latex_blocks, n), do: String.duplicate("\\[\na\n\\]\n", n)
  defp input(:math_block_lines, n), do: "$$\n" <> String.duplicate("a\n\n", n)
  defp input(:math_block_fences_in_items, n), do: String.duplicate("- $$\n  a\n", n)
  defp input(:grid_table_rows, n), do: "+---+---+\n" <> String.duplicate("| a | b |\n+---+---+\n", n)

  defp input(:grid_table_columns, n),
    do: "+" <> String.duplicate("-+", n) <> "\n|" <> String.duplicate("a|", n) <> "\n+" <> String.duplicate("-+", n) <> "\n"

  defp input(:grid_table_square, n) do
    side = n |> :math.sqrt() |> round()
    separator = "+" <> String.duplicate("-+", side) <> "\n"
    separator <> String.duplicate("|" <> String.duplicate("a|", side) <> "\n" <> separator, side)
  end

  defp input(:grid_table_cell_lines, n), do: "+---+\n" <> String.duplicate("| a |\n", n) <> "+---+\n"
  defp input(:grid_table_line_breaks, n), do: "+-----+-----+\n" <> String.duplicate("| a\\  | *b  |\n| c   | d*  |\n", n) <> "+-----+-----+\n"
  defp input(:grid_table_row_span, n), do: "+---+---+\n" <> String.duplicate("| a | b |\n+---+   +\n", n) <> "| a | b |\n+---+---+\n"

  defp input(:grid_table_column_span, n) do
    "+" <>
      String.duplicate("-", 2 * n - 1) <>
      "+\n|" <>
      String.duplicate(" ", 2 * n - 1) <>
      "|\n+" <>
      String.duplicate("-+", n) <>
      "\n|" <>
      String.duplicate("a|", n) <> "\n+" <> String.duplicate("-+", n) <> "\n"
  end

  defp input(:grid_table_top_corners_over_one_cell, n) do
    "+" <> String.duplicate("-+", n) <> "\n|" <> String.duplicate(" ", 2 * n - 1) <> "|\n+" <> String.duplicate("-", 2 * n - 1) <> "+\n"
  end

  defp input(:grid_table_plus_lines_in_a_cell, n), do: "+---+\n" <> String.duplicate("+ a |\n", n) <> "+---+\n"

  defp input(:grid_table_zero_width_border, n),
    do:
      "+---+\n|[r]|\n" <>
        String.duplicate("+---+\n| a |\n", n) <> "+" <> String.duplicate("\u200B", n) <> "---+\n\n[r]: /" <> String.duplicate("u", n) <> "\n"

  defp input(:grid_tables, n), do: String.duplicate("+---+\n| a |\n+---+\n\n", n)

  defp input(:grid_tables_nested, n) do
    String.duplicate(
      "+---------------+\n| +-----------+ |\n| | +-------+ | |\n| | | +---+ | | |\n| | | | a | | | |\n| | | +---+ | | |\n| | +-------+ | |\n| +-----------+ |\n+---------------+\n\n",
      n
    )
  end

  defp input(:grid_table_without_bottom, n), do: "+---+\n" <> String.duplicate("| a |\n", n)
  defp input(:grid_tables_without_bottom, n), do: String.duplicate("+---+\n| a |\n\n", n)
  defp input(:grid_table_wide_characters, n), do: "+----+\n" <> String.duplicate("| 日 |\n| é  |\n", n) <> "+----+\n"
  defp input(:callouts, n), do: String.duplicate("> [!note]\n> b\n\n", n)
  defp input(:callouts_with_titles, n), do: String.duplicate("> [!tip|m]- *T* `c`\n> b\n\n", n)
  defp input(:callout_nested_in_titles, n), do: String.duplicate("> [!a] ", min(n, 90)) <> String.duplicate("T ", n) <> "\n"

  defp input(:callout_nested_in_quotes, n),
    do: Enum.map_join(1..min(n, 90), "\n", &(String.duplicate("> ", &1) <> "[!a] T")) <> "\n" <> input(:paragraphs, n)

  defp input(:callout_lazy_lines, n), do: "> [!note] T\n" <> String.duplicate("lazy\n", n)
  defp input(:callout_long_type, n), do: "> [!" <> String.duplicate("A", n) <> "]\n"
  defp input(:callout_long_metadata, n), do: "> [!a|" <> String.duplicate("|", n) <> "] T\n"
  defp input(:callout_type_words, n), do: "> [!" <> String.duplicate("A \u00A0", n) <> "]\n"
  defp input(:callout_title_separator_run, n), do: "> [!a]" <> String.duplicate(" ", n) <> "T\n"
  defp input(:callout_unclosed_markers, n), do: String.duplicate("> [!note\n\n", n)
  defp input(:callout_footnote_titles, n), do: String.duplicate("> [!note] [^a]: b\n\n", n) <> "c[^a]\n"
  defp input(:block_id_paragraphs, n), do: String.duplicate("a ^b\n\n", n)
  defp input(:block_id_lines, n), do: String.duplicate("a ^b\n", n)
  defp input(:block_id_long_name, n), do: "a ^" <> String.duplicate("b", n)
  defp input(:block_id_long_line, n), do: String.duplicate("a ", n) <> "^b"
  defp input(:block_id_carets, n), do: "a " <> String.duplicate("^", n) <> "b"
  defp input(:block_id_nested_quotes, n), do: String.duplicate(">", min(n, 90)) <> String.duplicate(" x ^a\n", n)

  defp input(:block_id_nested_lists, n),
    do: Enum.map_join(0..min(n, 40), "", &[String.duplicate(" ", &1 * 2), "- x ^a\n"]) <> String.duplicate("y ^b\n\n", n)

  defp input(:block_id_quote_paragraphs, n), do: String.duplicate("> p ^a\n>\n", n)
  defp input(:block_id_items, n), do: String.duplicate("- x ^a\n", n)
  defp input(:block_id_cells, n), do: "| a |\n|---|\n" <> String.duplicate("| b ^c |\n", n)
  defp input(:block_id_headings, n), do: String.duplicate("# a ^a\n\nx ^a\n\n", n)
  defp input(:block_id_same_name, n), do: "> x ^a\n>\n" <> String.duplicate("> > y ^a\n>\n", n) <> "> z ^a\n"
  defp input(:block_id_nested_emphasis, n), do: "x ^a\n\n" <> String.duplicate("*", n) <> "b" <> String.duplicate("*", n)
  defp input(:directive_nested, n), do: String.duplicate("::: x\n", n)
  defp input(:directive_closed, n), do: String.duplicate(":::a\nb ^c\n:::\n", n)
  defp input(:directive_unclosed_paragraphs, n), do: ":::a\n" <> String.duplicate("b\n\n", n)
  defp input(:directive_long_info, n), do: ":::" <> String.duplicate("a ", n) <> "\nb\n:::"
  defp input(:directive_long_fence, n), do: String.duplicate(":", n) <> "a\nb\n" <> String.duplicate(":", n)
  defp input(:directive_short_closers, n), do: String.duplicate(":", n + 3) <> "\n" <> String.duplicate(":::\n", n)
  defp input(:directive_entity_info, n), do: ":::" <> String.duplicate("&amp;", n)
  defp input(:directive_escaped_info, n), do: ":::" <> String.duplicate("\\*", n)
  defp input(:directive_in_quotes, n), do: String.duplicate("> :::a\n> b\n> :::\n", n)
  defp input(:directive_in_items, n), do: String.duplicate("- :::a\n  b\n  :::\n", n)
  defp input(:directive_indented_lines, n), do: "   :::a\n" <> String.duplicate("   b\n", n) <> ":::"
  defp input(:url_rewriter_links, n), do: String.duplicate("[a](u) ![b](i) <http://c.d> ", n)
  defp input(:url_rewriter_long_url, n), do: "[a](" <> String.duplicate("u", n) <> ") ![b](" <> String.duplicate("{@url}", n) <> ")"
  defp input(:directive_colon_lines, n), do: ":::a\n" <> String.duplicate("::\n", n) <> ":::"
  defp input(:inline_footnotes, n), do: String.duplicate("a ^[b] ", n)
  defp input(:inline_footnote_paragraphs, n), do: String.duplicate("a ^[b *c*]\n\n", n)
  defp input(:inline_footnote_openers, n), do: String.duplicate("^[", n)
  defp input(:inline_footnote_nested, n), do: String.duplicate("^[a ", n) <> String.duplicate(" b]", n)
  defp input(:inline_footnote_empty, n), do: String.duplicate("^[] ", n)
  defp input(:inline_footnote_blank, n), do: String.duplicate("^[ ] ", n)
  defp input(:inline_footnote_long, n), do: "^[" <> String.duplicate("a ", n) <> "] ^[" <> String.duplicate(" ", n) <> "]"
  defp input(:inline_footnote_lines, n), do: "^[" <> String.duplicate("a\n", n) <> "]"
  defp input(:inline_footnote_unclosed_lines, n), do: String.duplicate("a ^[b\n", n)
  defp input(:inline_footnote_closers, n), do: String.duplicate("]", n) <> String.duplicate("[", n) <> "^[a]"
  defp input(:inline_footnote_escapes, n), do: "^[" <> String.duplicate("\\]", n) <> "]"
  defp input(:inline_footnote_cells, n), do: "| a |\n|---|\n" <> String.duplicate("| ^[b\\|c] |\n", n)
  defp input(:comment_inline, n), do: String.duplicate("a %%b%% ", n)
  defp input(:comment_inline_unclosed_lines, n), do: String.duplicate("a %%b\n", n)
  defp input(:comment_inline_long, n), do: "a %%" <> String.duplicate("b", n) <> "%% c %%" <> String.duplicate("d", n)
  defp input(:comment_percent_run, n), do: "a " <> String.duplicate("%", n)
  defp input(:comment_single_percents, n), do: String.duplicate("% ", n) <> "%%"
  defp input(:comment_blocks, n), do: String.duplicate("%%\na\n%%\n\n", n)
  defp input(:comment_block_long, n), do: "%%\n" <> String.duplicate("a % b\n\n", n) <> "%%tail\n"
  defp input(:comment_block_unclosed, n), do: "%%\n" <> String.duplicate("# a\n- b\n", n)
  defp input(:comment_block_reopened, n), do: "%%\n" <> String.duplicate("a%%%%\n", n)
  defp input(:comment_block_closer_line, n), do: "%%\na" <> String.duplicate("%% ", n) <> "\n"
  defp input(:comment_block_in_quotes, n), do: String.duplicate("> ", min(n, 90)) <> "%%\n" <> String.duplicate("a\n", n)
  defp input(:comment_blocks_in_item, n), do: "- a\n" <> String.duplicate("  %%\n  b%%\n", n) <> "  <div>\n"
  defp input(:callout_reference_titles, n), do: Enum.map_join(1..n, "\n", &"> [!note] [a#{&1}]: /u\n") <> "\n[a1]\n"
  defp input(:wikilinks, n), do: String.duplicate("[[a|b]] ", n) <> "\n"
  defp input(:wikilink_embeds, n), do: String.duplicate("![[a|b]] ", n) <> "\n"
  defp input(:wikilink_openers, n), do: String.duplicate("[[a ", n) <> "\n"
  defp input(:wikilink_open_bracket_run, n), do: String.duplicate("[", n) <> "\n"
  defp input(:wikilink_pipes, n), do: "[[" <> String.duplicate("a|", n) <> "]]\n"
  defp input(:wikilink_escapes, n), do: String.duplicate("[[\\*\\*\\*\\*|\\]\\[\\|\\\\]] ", n) <> "\n"
  defp input(:wikilink_multiline_labels, n), do: String.duplicate("[[a\nb|c\nd]]\n", n)
  defp input(:wikilink_parts_over_the_limit, n), do: String.duplicate("[[" <> String.duplicate("a", 1_001) <> "]] ", div(n, 10)) <> "\n"
  defp input(:wikilink_unclosed_long_parts, n), do: String.duplicate("[[" <> String.duplicate("a", 1_000), div(n, 10)) <> "\n"
  defp input(:wikilinks_in_table_cells, n), do: "| a |\n|---|\n" <> String.duplicate("| [[a\\|b]] | ![[c]] |\n", n)
  defp input(:heex_open_braces, n), do: String.duplicate("{", n) <> "\n"
  defp input(:heex_unclosed_expressions, n), do: String.duplicate("a {b \"c ", n) <> "\n"
  defp input(:heex_unclosed_expressions_in_strings, n), do: "a {\"" <> String.duplicate("{\\\"", n) <> "\"" <> String.duplicate("b", n) <> "\n"
  defp input(:heex_unclosed_directives, n), do: String.duplicate("a <% b ", n) <> "\n"
  defp input(:heex_unclosed_comments, n), do: "a " <> String.duplicate("<%!-- -", n) <> "\n"
  defp input(:heex_tag_openers, n), do: String.duplicate("a <.b c ", n) <> "\n"
  defp input(:heex_tag_quotes, n), do: String.duplicate("a <.b c=\" d={ ", n) <> "\n"
  defp input(:heex_nested_tags, n), do: String.duplicate("<.a>\n", n) <> String.duplicate("</.a>\n", n)
  defp input(:heex_tag_lines, n), do: "<.a>\n" <> String.duplicate("<.b> </.a\n", n)
  defp input(:heex_blocks, n), do: String.duplicate("<.a b={c}>\n\n</.a>\n\n<%= d %>\n\n{e}\n\n", n)
  defp input(:heex_inlines, n), do: String.duplicate("a {b} <.c d={e}>f</.c> <%= g %> ", n) <> "\n"
  defp input(:heex_code_braces, n), do: String.duplicate("`{a}` <code>{b}</code> {c} ", n) <> "\n"
  defp input(:heex_code_unclosed_tags, n), do: String.duplicate("<a><code>{", n) <> "\n"
  defp input(:heex_code_unmatched_end_tags, n), do: "<code>" <> String.duplicate("<a>", n) <> String.duplicate("</b>{", n) <> "\n"
  defp input(:heex_code_script, n), do: "<code><script>" <> String.duplicate("<!--<script>{</script>-->", n) <> "\n"
  defp input(:heex_code_declarations, n), do: "<code>" <> String.duplicate("<!-{</<?", n) <> "\n"
  defp input(:heex_code_raw_text_end_tags, n), do: "<code><title>" <> String.duplicate("{</titl</", n) <> "\n"
  defp input(:shortcode_colons, n), do: String.duplicate(":", n) <> "\n"
  defp input(:shortcode_unclosed_names, n), do: String.duplicate(":a", n) <> "\n"
  defp input(:shortcode_unknown_names, n), do: String.duplicate(":" <> String.duplicate("a", 50) <> ": ", n) <> "\n"
  defp input(:shortcodes, n), do: String.duplicate(":tada::+1: ", n) <> "\n"
  defp input(:heading_ids_equal, n), do: String.duplicate("# a\n", n)
  defp input(:heading_ids_taken_suffixes, n), do: Enum.map_join(1..n, &"# a-#{&1}\n") <> String.duplicate("# a\n", n)
  defp input(:heading_ids_reserved_by_footnotes, n), do: Enum.map_join(1..n, &"[^a-#{&1}]: n\n") <> Enum.map_join(1..n, &"# a [^a-#{&1}]\n")
  defp input(:heading_ids_final_sigmas, n), do: "# " <> String.duplicate("Σ'", n) <> "\n"
  defp input(:front_matter_lines, n), do: "---\n" <> String.duplicate("a: b\n", n) <> "---\n\n# h\n"
  defp input(:front_matter_unclosed, n), do: "---\n" <> String.duplicate("a: b\n\n", n)
  defp input(:paragraphs, n), do: String.duplicate("a\n\n", n)
  defp input(:one_long_paragraph, n), do: String.duplicate("a b c\n", n)
  defp input(:list_items, n), do: String.duplicate("- a\n", n)
  defp input(:loose_list_items, n), do: String.duplicate("- a\n\n", n)
  defp input(:nested_lists, n), do: Enum.map_join(0..n, "\n", &(String.duplicate("  ", rem(&1, 40)) <> "- a")) <> "\n"
  defp input(:empty_lines_in_nested_lists, n), do: String.duplicate("- ", 60) <> "x" <> String.duplicate("\n", n)
  defp input(:thematic_break_prefix, n), do: String.duplicate("- ", n) <> "x\n"
  defp input(:fenced_code_lines, n), do: "```\n" <> String.duplicate("code\n", n) <> "```\n"
  defp input(:indented_code_with_blank_lines, n), do: String.duplicate("    a\n\n", n)
  defp input(:html_block_lines, n), do: "<div>\n" <> String.duplicate("x\n", n) <> "</div>\n"
  defp input(:reference_definitions, n), do: Enum.map_join(1..n, &"[#{&1}]: /url#{&1}\n") <> "\n" <> Enum.map_join(1..n, &"[#{&1}] ")
  defp input(:nested_strong_emph, n), do: String.duplicate("*a **a ", n) <> "b" <> String.duplicate(" a** a*", n)
  defp input(:emph_closers_without_openers, n), do: String.duplicate("a_ ", n)
  defp input(:emph_openers_without_closers, n), do: String.duplicate("_a ", n)
  defp input(:link_closers_without_openers, n), do: String.duplicate("a]", n)
  defp input(:link_openers_without_closers, n), do: String.duplicate("[a", n)
  defp input(:mismatched_openers_and_closers, n), do: String.duplicate("*a_ ", n)
  defp input(:openers_and_closers_multiple_of_3, n), do: "a**b" <> String.duplicate("c* ", n)
  defp input(:link_openers_and_emph_closers, n), do: String.duplicate("[ a_", n)
  defp input(:bracket_paren_pattern, n), do: String.duplicate("[ (](", n)
  defp input(:image_bracket_pattern, n), do: String.duplicate("![[]()", n)
  defp input(:nested_brackets, n), do: String.duplicate("[", n) <> "a" <> String.duplicate("]", n)
  defp input(:backticks, n), do: Enum.map_join(1..n, &("e" <> String.duplicate("`", rem(&1, 79) + 1)))
  defp input(:unclosed_inline_links, n), do: String.duplicate("[a](<b", n)
  defp input(:unclosed_comments, n), do: String.duplicate("</", n) <> String.duplicate("<!--", n)
  defp input(:entities, n), do: String.duplicate("&amp;&#35;&x;&", n)
  defp input(:backslashes, n), do: String.duplicate("\\*\\a\\\n", n)
  defp input(:smart_quotes_in_emphasis, n), do: String.duplicate("*'a* b' \"c\" ", n)
  defp input(:kept_definitions, n), do: Enum.map_join(1..n, &"[#{&1}]: /u\n\n")
  defp input(:kept_definitions_in_items, n), do: String.duplicate("- x\n\n  [a]: /u\n", n)
  defp input(:long_line_in_characters, n), do: String.duplicate("好*a*", n) <> "\n"
  defp input(:table_rows, n), do: "a|b\n-|-\n" <> String.duplicate("c|d\n", n)
  defp input(:table_columns, n), do: String.duplicate("|a", n) <> "|\n" <> String.duplicate("|-", n) <> "|\n" <> String.duplicate("a|b\n", 7)
  defp input(:table_short_rows, n), do: String.duplicate("|a", 20) <> "|\n" <> String.duplicate("|-", 20) <> "|\n" <> String.duplicate("a\n", n)
  defp input(:tables, n), do: String.duplicate("a|b\n-|-\nc|d\n\n", n)
  defp input(:table_delimiter_rows_in_paragraph, n), do: "x\n" <> String.duplicate("-|-\n-|-|-\n", n)
  defp input(:table_after_long_paragraph, n), do: String.duplicate("x | y | z\n", n) <> "a|b\n-|-\n"
  defp input(:table_escaped_pipes_cell, n), do: "a|b\n-|-\n" <> String.duplicate("\\|ä", n) <> "|x\n"
  defp input(:table_escaped_pipes_inlines, n), do: "a|b\n-|-\n" <> String.duplicate("*e*\\|", n) <> "|x\n"
  defp input(:table_escaped_pipes_paragraph, n), do: String.duplicate("x\\|y\n", n) <> "a|b\n-|-\n"
  defp input(:autolink_urls, n), do: String.duplicate("http://a.com<", n)
  defp input(:autolink_url_failing_domains, n), do: String.duplicate("http://a_", n)
  defp input(:autolink_www_failing_domains, n), do: String.duplicate("*www.", n)
  defp input(:autolink_www_trailing_punctuation_unreached, n), do: String.duplicate("*www.a.b_*/", n)
  defp input(:autolink_emails, n), do: String.duplicate("a@b.cc ", n)
  defp input(:autolink_email_non_literal, n), do: String.duplicate("a&#64;b.c ", n)
  defp input(:autolink_email_after_escapes, n), do: String.duplicate("\\.a@b.cc", n)
  defp input(:autolink_email_revisits, n), do: String.duplicate("x@y.zz ''a&#64;b.cc ", n)
  defp input(:autolink_emails_in_table_cell, n), do: "a|b\n-|-\n" <> String.duplicate("x@y.zz\\|", n) <> "|x\n"
  defp input(:relaxed_autolink_url_dead_zone, n), do: String.duplicate("://a", n) <> "]("
  defp input(:relaxed_autolink_www_dead_zone, n), do: String.duplicate("~www.a", n) <> "]("
  defp input(:relaxed_autolink_failing_domains, n), do: String.duplicate("a://_", n)
  defp input(:task_items, n), do: String.duplicate("- [x] a\n- [ ] b@c.dd\n- [x]\n", n)
  defp input(:task_nested_items, n), do: Enum.map_join(0..n, "\n", &(String.duplicate("  ", rem(&1, 40)) <> "- [x] a")) <> "\n"
  defp input(:task_table_cells, n), do: "a|b\n-|-\n" <> String.duplicate("[x]|[ ]\n", n)
  defp input(:footnote_definitions, n), do: Enum.map_join(1..n, &"[^#{&1}]: n\n") <> "\n" <> Enum.map_join(n..1//-1, &"[^#{&1}] ")
  defp input(:footnote_references, n), do: Enum.map_join(1..n, &"x[^#{&1}] [^missing#{&1}]\n\n[^#{&1}]: n [^#{rem(&1, 7) + 1}]\n\n")
  defp input(:footnote_references_to_one_definition, n), do: String.duplicate("[^a] ", n) <> "\n\n[^a]: n\n"
  defp input(:footnote_nested_definitions, n), do: Enum.map_join(1..n, &"[^#{&1}]: [^#{&1}]\n    [^n#{&1}]: [^#{&1}][^n#{&1}]\n")
  defp input(:footnote_duplicate_definitions, n), do: String.duplicate("[^a]: n [^a]\n", n) <> "\n[^a]\n"
  defp input(:footnote_definitions_left, n), do: Enum.map_join(1..n, &"[^#{&1}]: n [^#{&1 + 1}]\n\n") <> "[^#{div(n, 2)}]\n"
end
