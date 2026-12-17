defmodule MDExPure.Document do
  @moduledoc false

  @type t :: %__MODULE__{nodes: [MDEx.Parser.md_node()], sourcepos: MDEx.Sourcepos.t()}
  defstruct nodes: [], sourcepos: %MDEx.Sourcepos{}

  @spec from_root(MDEx.Parser.document()) :: t()
  def from_root(root) when is_map(root), do: Map.put(root, :__struct__, __MODULE__)

  @spec to_root(t()) :: MDEx.Parser.document()
  def to_root(%__MODULE__{nodes: nodes, sourcepos: sourcepos}), do: %{nodes: nodes, sourcepos: sourcepos}
end
