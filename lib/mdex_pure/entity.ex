defmodule MDExPure.Entity do
  @moduledoc false

  # Port of comrak 1.4.0's src/entity.rs.
  #
  # comrak takes the named entities from the `entities` crate (1.0.1 in comrak's
  # Cargo.lock), which holds the WHATWG list. priv/entities.tsv is
  # https://html.spec.whatwg.org/entities.json as `entity<TAB>code points`, the
  # code points in decimal and separated by spaces.

  alias MDExPure.Scanners

  @max_codepoint 0x110000

  @entities_path Path.expand("../../priv/entities.tsv", __DIR__)
  @external_resource @entities_path

  @spec lookup(binary()) :: binary() | nil

  # As comrak's build.rs: only the entities written with the trailing ";", looked up by the name between "&" and ";".
  for line <- File.stream!(@entities_path), [entity, codepoints] = String.split(line, ["\t", "\n"], trim: true), String.ends_with?(entity, ";") do
    name = binary_part(entity, 1, byte_size(entity) - 2)
    characters = for codepoint <- String.split(codepoints, " "), into: "", do: <<String.to_integer(codepoint)::utf8>>

    defp lookup(unquote(name)), do: unquote(characters)
  end

  defp lookup(_name), do: nil

  @doc """
  Reads the entity at the start of `text`, which starts with "&".

  Returns the characters it stands for and the bytes it takes, or `nil` when
  `text` does not start with an entity.
  """
  @spec unescape(binary()) :: {binary(), pos_integer()} | nil
  def unescape(text) do
    case Scanners.entity(text) do
      nil ->
        nil

      {:named, length, value} ->
        with characters when is_binary(characters) <- lookup(value), do: {characters, length}

      {:decimal, length, value} ->
        {numeric(String.to_integer(value)), length}

      {:hexadecimal, length, value} ->
        {numeric(String.to_integer(value, 16)), length}
    end
  end

  # comrak caps the number at `MAX_CODEPOINT` digit by digit, which gives the same result.
  @spec numeric(non_neg_integer()) :: binary()
  defp numeric(codepoint) when codepoint == 0 or codepoint in 0xD800..0xDFFF or codepoint >= @max_codepoint, do: "\u{FFFD}"
  defp numeric(codepoint), do: <<codepoint::utf8>>

  @doc """
  Replaces every entity in `src` with the characters it stands for.
  """
  @spec unescape_html(binary()) :: binary()
  def unescape_html(src) do
    case :binary.match(src, "&") do
      :nomatch -> src
      {pos, 1} -> IO.iodata_to_binary(unescape_html(src, pos, []))
    end
  end

  @spec unescape_html(binary(), non_neg_integer(), iolist()) :: nonempty_improper_list(iolist(), binary())
  defp unescape_html(src, pos, acc) do
    <<before::binary-size(^pos), rest::binary>> = src

    {replacement, size} =
      case unescape(rest) do
        nil -> {"&", 1}
        found -> found
      end

    <<_entity::binary-size(^size), src::binary>> = rest
    acc = [acc, before, replacement]

    case :binary.match(src, "&") do
      :nomatch -> [acc | src]
      {pos, 1} -> unescape_html(src, pos, acc)
    end
  end
end
