defmodule MDExPure.Sanitizer.Html.TreeBuilder.Modes.AfterAfterBody do
  @moduledoc false

  @behaviour MDExPure.Sanitizer.Html.TreeBuilder.InsertionMode

  import MDExPure.Sanitizer.Html.TreeBuilder.Helpers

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

  # "Process the token using the rules for the in body insertion mode": a parse
  # error and an attribute merge onto the html element, with no mode change.
  def process({:start_tag, "html", _attrs, _self_closing} = token, state) do
    process_in_body(state, token)
  end

  # EOF: stop parsing
  def process(:eof, state) do
    ok(state)
  end

  def process(_token, state) do
    state
    |> parse_error()
    |> set_mode(:in_body)
    |> reprocess()
  end

  # Whitespace: "Process the token using the rules for the in body insertion
  # mode", which reconstructs the active formatting elements before inserting.
  defp handle_characters(text, text, state), do: process_in_body(state, {:character, text})

  # Text with a character that is not whitespace: "Parse error. Switch the
  # insertion mode to "in body" and reprocess the token."
  defp handle_characters(_whitespace, _text, state) do
    state
    |> parse_error()
    |> set_mode(:in_body)
    |> reprocess()
  end
end
