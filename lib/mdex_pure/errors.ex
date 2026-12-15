defmodule MDExPure.NotImplementedError do
  @moduledoc """
  The function, or the option, is part of mdex_pure's interface but has not been ported from comrak yet.
  """

  defexception [:function, :option]

  @type t() :: %__MODULE__{function: {atom(), arity()} | nil, option: atom() | nil}

  @impl true
  @spec message(t()) :: String.t()
  def message(%__MODULE__{function: {name, arity}}), do: "MDExPure.#{name}/#{arity} is not implemented yet"
  def message(%__MODULE__{option: option}), do: "the #{inspect(option)} option of MDExPure is not implemented yet"
end

defmodule MDExPure.InvalidInputError do
  @moduledoc """
  The input cannot be parsed or rendered: Markdown that is not valid UTF-8, as
  `MDExNative.InvalidInputError` reports it.
  """

  defexception [:reason]

  @type t() :: %__MODULE__{reason: :invalid_utf8 | :invalid_document}

  @impl true
  @spec message(t()) :: String.t()
  def message(%__MODULE__{reason: :invalid_utf8}), do: "Markdown is not valid UTF-8"
  def message(%__MODULE__{reason: :invalid_document}), do: "document could not be decoded"
end
