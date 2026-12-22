defmodule MDExPure.Sanitizer.Html.TreeBuilder.Modes.InRow do
  @moduledoc false

  @behaviour MDExPure.Sanitizer.Html.TreeBuilder.InsertionMode

  import MDExPure.Sanitizer.Html.TreeBuilder.Helpers

  # Start tags that close the row
  @row_closing_start_tags ~w(caption col colgroup tbody tfoot thead tr)

  # End tags that are parse errors and ignored
  @ignored_end_tags ~w(body caption col colgroup html td th)

  # Table body end tags that close row if in scope
  @table_body_end_tags ~w(tbody tfoot thead)

  # Table row context tags
  @table_row_context ~w(tr template html)

  @impl true
  # Character tokens: process using in_table rules
  def process({:character, _} = token, state) do
    process_in_table(state, token)
  end

  # Comments: process using in_table rules
  def process({:comment, _} = token, state) do
    process_in_table(state, token)
  end

  def process({:pi, _, _} = token, state) do
    process_in_table(state, token)
  end

  # DOCTYPE: parse error, ignore
  def process({:doctype, _, _, _, _}, state) do
    state
    |> parse_error()
    |> ok()
  end

  # Start tag: th, td - insert cell, switch to in_cell
  def process({:start_tag, tag, attrs, _}, state) when tag in ["th", "td"] do
    state
    |> clear_to_table_row_context()
    |> push_element(tag, attrs)
    |> push_af_marker()
    |> set_mode(:in_cell)
    |> ok()
  end

  # Row-closing start tags: close row, reprocess
  # Per spec: "If not in table scope, parse error; ignore."
  def process({:start_tag, tag, _, _}, state) when tag in @row_closing_start_tags do
    if in_scope?(state, "tr", :table) do
      state
      |> close_row()
      |> reprocess()
    else
      state
      |> parse_error()
      |> ok()
    end
  end

  # Other start tags: per spec, process the token using the rules for the
  # "in table" insertion mode.
  def process({:start_tag, _, _, _} = token, state) do
    process_in_table(state, token)
  end

  # End tag: tr - close row, switch to in_table_body
  # Per spec: "If not in scope, parse error; ignore."
  def process({:end_tag, "tr"}, state) do
    if in_scope?(state, "tr", :table) do
      state
      |> close_row()
      |> ok()
    else
      state
      |> parse_error()
      |> ok()
    end
  end

  # End tag: table - close row, reprocess
  # Per spec: "If not in scope, parse error; ignore."
  def process({:end_tag, "table"}, state) do
    if in_scope?(state, "tr", :table) do
      state
      |> close_row()
      |> reprocess()
    else
      state
      |> parse_error()
      |> ok()
    end
  end

  # Table body end tags: close row if in scope, reprocess
  # Per spec: "If not in table scope, parse error; ignore."
  def process({:end_tag, tag}, state) when tag in @table_body_end_tags do
    if in_scope?(state, tag, :table) and in_scope?(state, "tr", :table) do
      state
      |> close_row()
      |> reprocess()
    else
      state
      |> parse_error()
      |> ok()
    end
  end

  # Ignored end tags: parse error, ignore
  def process({:end_tag, tag}, state) when tag in @ignored_end_tags do
    state
    |> parse_error()
    |> ok()
  end

  # Other end tags: per spec, process the token using the rules for the
  # "in table" insertion mode.
  def process({:end_tag, _} = token, state) do
    process_in_table(state, token)
  end

  # EOF: process using in_body rules
  def process(:eof, state), do: process_in_body(state, :eof)

  # --------------------------------------------------------------------------
  # Helpers
  # --------------------------------------------------------------------------

  # Clear stack to table row context (tr, template, html)
  defp clear_to_table_row_context(state) do
    pop_until_one_of(state, @table_row_context)
  end

  # Close the current row (tr). Caller guarantees a tr is in table scope.
  defp close_row(state) do
    state
    |> pop_until_tag("tr")
    |> after_pop_row()
  end

  defp after_pop_row({:ok, state}), do: set_mode(state, :in_table_body)
end
