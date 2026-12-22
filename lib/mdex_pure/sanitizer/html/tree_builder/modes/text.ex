defmodule MDExPure.Sanitizer.Html.TreeBuilder.Modes.Text do
  @moduledoc false

  @behaviour MDExPure.Sanitizer.Html.TreeBuilder.InsertionMode

  import MDExPure.Sanitizer.Html.TreeBuilder.Helpers

  @impl true
  def process({:character, text}, state), do: insert_text(text, state)

  def process({:end_tag, tag}, state) do
    state
    |> current_tag()
    |> close_if_matching_end_tag(tag, state)
  end

  def process(:eof, state) do
    # EOF in text mode - parse error, close element and reprocess
    state
    |> parse_error()
    |> close_current_element()
    |> reprocess()
  end

  def process(_token, state) do
    # Anything else shouldn't happen, but handle gracefully
    ok(state)
  end

  defp insert_text("", state), do: ok(state)

  defp insert_text(text, state) do
    state
    |> add_text_to_stack(text)
    |> ok()
  end

  # Close current element and restore original mode
  defp close_if_matching_end_tag(tag, tag, state) do
    state
    |> close_current_element()
    |> ok()
  end

  defp close_if_matching_end_tag(_current, _tag, state) do
    state
    |> parse_error()
    |> ok()
  end

  defp close_current_element(%{original_mode: original_mode} = state) do
    state
    |> pop_element()
    |> set_mode(original_mode)
    |> Map.put(:original_mode, nil)
  end
end
