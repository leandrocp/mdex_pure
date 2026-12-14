defmodule MDExPure.Parser.Shortcodes do
  @moduledoc false

  path = Path.expand("../../../priv/emoji_shortcodes.tsv", __DIR__)
  @external_resource path

  @emojis for line <- File.stream!(path),
              [shortcode, emoji] = line |> String.trim_trailing("\n") |> String.split("\t"),
              into: %{},
              do: {shortcode, emoji}

  @spec emoji(binary()) :: binary() | nil
  def emoji(shortcode), do: Map.get(@emojis, shortcode)

  @spec name_len(binary(), non_neg_integer()) :: non_neg_integer()
  def name_len(input, pos), do: name_len(input, pos, 0)

  @spec name_len(binary(), non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  defp name_len(input, pos, len) when pos + len < byte_size(input) do
    byte = :binary.at(input, pos + len)

    if byte in ?a..?z or byte in ?A..?Z or byte in ?0..?9 or byte in ~c"+_-",
      do: name_len(input, pos, len + 1),
      else: len
  end

  defp name_len(_input, _pos, len), do: len
end
