defmodule MDExPure.Sanitizer.Html.TreeBuilder.InsertionMode do
  @moduledoc false

  alias MDExPure.Sanitizer.Html.TreeBuilder.State

  @type token ::
          {:doctype, String.t(), String.t() | nil, String.t() | nil, boolean()}
          | {:start_tag, String.t(), map(), boolean()}
          | {:end_tag, String.t()}
          | {:character, String.t()}
          | {:comment, String.t()}
          | {:pi, String.t(), String.t()}
          | :eof

  @type result ::
          {:ok, State.t()}
          | {:reprocess, State.t()}

  @doc """
  Process a token in this insertion mode.

  Returns either:
  - `{:ok, state}` - Token fully processed, continue with next token
  - `{:reprocess, state}` - Token should be reprocessed in the new mode

  The state may include a mode transition.
  """
  @callback process(token(), State.t()) :: result()
end
