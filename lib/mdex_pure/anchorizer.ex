defmodule MDExPure.Anchorizer do
  @moduledoc false

  alias MDExPure.Unicode

  @type t :: {ids :: MapSet.t(binary()), next_suffix :: %{binary() => pos_integer()}}

  @spec new() :: t()
  def new, do: {MapSet.new([""]), %{}}

  @spec reserve(t(), binary()) :: t()
  def reserve({ids, next_suffix}, id), do: {MapSet.put(ids, id), next_suffix}

  @spec anchorize(t(), binary()) :: {binary(), t()}
  def anchorize({ids, next_suffix}, header) do
    id = header |> Unicode.lowercase() |> keep_permitted(<<>>)
    {chosen, uniq} = choose(id, Map.get(next_suffix, id, 0), ids)
    {chosen, {MapSet.put(ids, chosen), Map.put(next_suffix, id, uniq + 1)}}
  end

  @spec choose(binary(), non_neg_integer(), MapSet.t(binary())) :: {binary(), non_neg_integer()}
  defp choose(id, uniq, ids) do
    anchor = if uniq == 0, do: id, else: <<id::binary, ?-, Integer.to_string(uniq)::binary>>
    if MapSet.member?(ids, anchor), do: choose(id, uniq + 1, ids), else: {anchor, uniq}
  end

  @spec keep_permitted(binary(), binary()) :: binary()
  defp keep_permitted(<<?\s, rest::binary>>, acc), do: keep_permitted(rest, <<acc::binary, ?->>)
  defp keep_permitted(<<?-, rest::binary>>, acc), do: keep_permitted(rest, <<acc::binary, ?->>)

  defp keep_permitted(<<char::utf8, rest::binary>>, acc) do
    if Unicode.anchor?(char), do: keep_permitted(rest, <<acc::binary, char::utf8>>), else: keep_permitted(rest, acc)
  end

  defp keep_permitted(<<_byte, rest::binary>>, acc), do: keep_permitted(rest, acc)
  defp keep_permitted(<<>>, acc), do: acc
end
