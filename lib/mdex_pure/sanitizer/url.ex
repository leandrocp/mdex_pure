defmodule MDExPure.Sanitizer.Url do
  @moduledoc false

  @spec classify(String.t()) :: {:ok, String.t()} | :relative
  def classify(url) do
    url = url |> trim_c0() |> String.replace(["\t", "\n", "\r"], "")

    case url do
      <<c, _::binary>> when c in ?a..?z or c in ?A..?Z -> scheme(url, 0)
      _ -> :relative
    end
  end

  @spec evaluate(:passthrough | :deny, String.t()) :: String.t() | nil
  def evaluate(:passthrough, url), do: url
  def evaluate(:deny, _url), do: nil

  @spec scheme(String.t(), non_neg_integer()) :: {:ok, String.t()} | :relative
  defp scheme(url, i) do
    case url do
      <<_::binary-size(^i), c, _::binary>> when c in ?a..?z or c in ?A..?Z or c in ?0..?9 or c in [?+, ?-, ?.] ->
        scheme(url, i + 1)

      <<s::binary-size(^i), ?:, _::binary>> ->
        {:ok, String.downcase(s)}

      _ ->
        :relative
    end
  end

  @spec trim_c0(String.t()) :: String.t()
  defp trim_c0(s) do
    s |> trim_leading() |> String.reverse() |> trim_leading() |> String.reverse()
  end

  @spec trim_leading(String.t()) :: String.t()
  defp trim_leading(<<c::utf8, rest::binary>>) when c <= 0x20, do: trim_leading(rest)
  defp trim_leading(s), do: s
end
