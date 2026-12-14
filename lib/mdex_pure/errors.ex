defmodule MDExPure.NotImplementedError do
  @moduledoc """
  The function is part of mdex_pure's interface but has not been ported from comrak yet.
  """

  defexception [:function]

  @type t() :: %__MODULE__{function: {atom(), arity()}}

  @impl true
  @spec message(t()) :: String.t()
  def message(%__MODULE__{function: {name, arity}}) do
    "MDExPure.#{name}/#{arity} is not implemented yet"
  end
end
