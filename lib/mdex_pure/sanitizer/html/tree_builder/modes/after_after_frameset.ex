defmodule MDExPure.Sanitizer.Html.TreeBuilder.Modes.AfterAfterFrameset do
  @moduledoc false

  @behaviour MDExPure.Sanitizer.Html.TreeBuilder.InsertionMode

  import MDExPure.Sanitizer.Html.TreeBuilder.Helpers

  alias MDExPure.Sanitizer.Html.TreeBuilder.Modes.InHead

  @impl true
  def process({:comment, text}, state) do
    # Insert comment as child of the Document (sibling of html, stored in post_html_nodes)
    ok(%{state | post_html_nodes: [{:comment, text} | state.post_html_nodes]})
  end

  def process({:pi, target, data}, state) do
    ok(%{state | post_html_nodes: [{:pi, target, data} | state.post_html_nodes]})
  end

  def process({:doctype, _name, _public, _system, _force_quirks}, state) do
    # Parse error, ignore
    state
    |> parse_error()
    |> ok()
  end

  def process({:character, text}, state) do
    text
    |> extract_whitespace()
    |> handle_characters(text, state)
  end

  # Process using "in body" rules
  def process({:start_tag, "html", _, _} = token, state), do: process_in_body(state, token)

  # Process using "in head" rules
  def process({:start_tag, "noframes", _, _} = token, state) do
    InHead.process(token, state)
  end

  # EOF: stop parsing
  def process(:eof, state) do
    ok(state)
  end

  def process(_token, state) do
    state
    |> parse_error()
    |> ok()
  end

  defp handle_characters("", text, state) do
    state
    |> parse_error(String.length(text))
    |> ok()
  end

  # Whitespace: "Process the token using the rules for the in body insertion
  # mode", which reconstructs the active formatting elements before inserting.
  # Anything else is a parse error per character and is ignored.
  defp handle_characters(ws, ws, state), do: process_in_body(state, {:character, ws})

  defp handle_characters(whitespace, text, state) do
    n = String.length(text) - String.length(whitespace)

    state
    |> parse_error(n)
    |> process_in_body({:character, whitespace})
  end
end
