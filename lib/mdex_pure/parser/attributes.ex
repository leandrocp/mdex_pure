defmodule MDExPure.Parser.Attributes do
  @moduledoc false

  import Bitwise, only: [band: 2]
  import MDExPure.Strings, only: [is_whitespace: 1]

  alias MDExPure.Attributes
  alias MDExPure.Entity

  defguardp is_blank(char) when char === ?\s or char === ?\t or char === ?\r or char === ?\n
  defguardp is_alpha(char) when char in ?a..?z or char in ?A..?Z
  defguardp is_name_char(char) when is_alpha(char) or char in ?0..?9 or char === ?- or char === ?_ or char === ?: or char === ?.

  @type rejected :: MapSet.t(non_neg_integer())

  @spec parse(binary(), non_neg_integer()) :: {Attributes.t(), pos_integer()} | nil
  def parse(input, offset \\ 0) do
    case scan_from(input, offset) do
      {:ok, attrs, stop} -> {attrs, stop - offset}
      {:error, _settled} -> nil
    end
  end

  @spec parse_chained(binary(), non_neg_integer(), rejected()) :: {{Attributes.t(), pos_integer()} | nil, rejected()}
  def parse_chained(input, offset, rejected) do
    case parse_sanctioned(input, offset, rejected) do
      {nil, rejected} -> {nil, rejected}
      {{attrs, len}, rejected} -> chain(input, offset, attrs.id, Enum.reverse(attrs.classes), Enum.reverse(attrs.pairs), len, rejected)
    end
  end

  defp chain(input, offset, id, classes, pairs, len, rejected) do
    case parse_sanctioned(input, offset + len, rejected) do
      {nil, rejected} ->
        {{%Attributes{id: id, classes: Enum.reverse(classes), pairs: pairs |> Enum.reverse() |> dedupe_pairs()}, len}, rejected}

      {{more, more_len}, rejected} ->
        chain(input, offset, more.id || id, Enum.reverse(more.classes, classes), Enum.reverse(more.pairs, pairs), len + more_len, rejected)
    end
  end

  defp parse_sanctioned(input, offset, rejected) do
    if MapSet.member?(rejected, offset) do
      {nil, rejected}
    else
      case scan_from(input, offset) do
        {:ok, attrs, stop} -> {{attrs, stop - offset}, rejected}
        {:error, settled} -> {nil, Enum.into(settled, rejected)}
      end
    end
  end

  @spec parse_off(binary()) :: {Attributes.t(), binary()} | nil
  def parse_off(content) do
    stop = trim_end(content, byte_size(content))
    if stop > 0 and :binary.at(content, stop - 1) == ?}, do: within(content, stop - 2, stop)
  end

  defp within(_content, i, _stop) when i < 0, do: nil

  defp within(content, i, stop) do
    case :binary.at(content, i) do
      ?" -> quoted(content, i - 1, stop)
      ?{ -> opener(content, i, stop)
      _ -> within(content, i - 1, stop)
    end
  end

  defp opener(content, i, stop) do
    kept = trim_end(content, i)

    with true <- kept < i or i == 0,
         {attrs, len} when i + len == stop <- parse(content, i) do
      {attrs, binary_part(content, 0, kept)}
    else
      _ -> within(content, i - 1, stop)
    end
  end

  defp quoted(_content, i, _stop) when i < 0, do: nil
  defp quoted(content, i, stop), do: if(:binary.at(content, i) == ?", do: maybe_quote_end(content, i - 1, stop), else: quoted(content, i - 1, stop))

  defp maybe_quote_end(_content, i, _stop) when i < 0, do: nil
  defp maybe_quote_end(content, i, stop), do: if(:binary.at(content, i) == ?\\, do: quoted(content, i - 1, stop), else: within(content, i, stop))

  defp trim_end(_content, 0), do: 0

  defp trim_end(content, size) do
    start = char_start(content, size - 1)

    case binary_part(content, start, size - start) do
      <<char::utf8>> when is_whitespace(char) -> trim_end(content, start)
      _ -> size
    end
  end

  defp char_start(content, i) do
    if i > 0 and band(:binary.at(content, i), 0xC0) == 0x80, do: char_start(content, i - 1), else: i
  end

  defp scan_from(input, offset) do
    case input do
      <<_::binary-size(offset), ?{, rest::binary>> -> scan(rest, offset + 1, :betwixt, %Attributes{}, {[], []})
      _ -> {:error, []}
    end
  end

  defp scan(<<>>, _i, _state, _attrs, {pending, settled}), do: {:error, pending ++ settled}

  defp scan(<<?#, rest::binary>>, i, :betwixt, attrs, braces), do: scan(rest, i + 1, {:bare, :id, <<>>}, attrs, braces)
  defp scan(<<?., rest::binary>>, i, :betwixt, attrs, braces), do: scan(rest, i + 1, {:bare, :class, <<>>}, attrs, braces)

  defp scan(<<char, rest::binary>>, i, :betwixt, attrs, braces) when is_alpha(char) or char === ?_ or char === ?:,
    do: scan(rest, i + 1, {:key, <<char>>}, attrs, braces)

  defp scan(<<?}, _rest::binary>>, i, :betwixt, attrs, _braces) do
    {:ok, %{attrs | classes: Enum.reverse(attrs.classes), pairs: attrs.pairs |> Enum.reverse() |> dedupe_pairs()}, i + 1}
  end

  defp scan(<<char, rest::binary>>, i, :betwixt, attrs, braces) when is_blank(char), do: scan(rest, i + 1, :betwixt, attrs, braces)

  defp scan(<<?", rest::binary>>, i, {:bare, kind, <<>>}, attrs, braces), do: scan(rest, i + 1, {:quoted, kind, <<>>}, attrs, braces)

  defp scan(<<char, _rest::binary>> = input, i, {:bare, kind, value}, attrs, {pending, settled})
       when (is_blank(char) or char === ?}) and value != <<>>,
       do: scan(input, i, :betwixt, put(attrs, kind, value), {[], pending ++ settled})

  defp scan(<<char, rest::binary>>, i, {:bare, kind, value}, attrs, braces) when is_name_char(char) or char === ?%,
    do: scan(rest, i + 1, {:bare, kind, <<value::binary, char>>}, attrs, braces)

  defp scan(<<?&, _rest::binary>> = input, i, {:bare, {:pair, _key} = kind, value}, attrs, braces),
    do: push_entity(input, i, {:bare, kind, value}, attrs, braces)

  defp scan(<<char::utf8, rest::binary>> = input, i, {:bare, {:pair, _key} = kind, value}, attrs, {pending, settled})
       when not is_whitespace(char) and char not in [?", ?', ?=, ?<, ?>, ?`, ?}] do
    pending = if char == ?{, do: [i | pending], else: pending
    scan(rest, i + byte_size(input) - byte_size(rest), {:bare, kind, <<value::binary, char::utf8>>}, attrs, {pending, settled})
  end

  defp scan(<<?", rest::binary>>, i, {:quoted, kind, value}, attrs, braces), do: scan(rest, i + 1, :post_quote, put(attrs, kind, value), braces)
  defp scan(<<?\\, rest::binary>>, i, {:quoted, kind, value}, attrs, braces), do: scan(rest, i + 1, {:quoted_escaped, kind, value}, attrs, braces)
  defp scan(<<?&, _rest::binary>> = input, i, {:quoted, _kind, _value} = state, attrs, braces), do: push_entity(input, i, state, attrs, braces)

  defp scan(<<byte, rest::binary>>, i, {:quoted, kind, value}, attrs, braces),
    do: scan(rest, i + 1, {:quoted, kind, <<value::binary, byte>>}, attrs, braces)

  defp scan(<<byte, rest::binary>>, i, {:quoted_escaped, kind, value}, attrs, braces),
    do: scan(rest, i + 1, {:quoted, kind, <<value::binary, byte>>}, attrs, braces)

  defp scan(<<char, rest::binary>>, i, {:key, key}, attrs, braces) when is_name_char(char),
    do: scan(rest, i + 1, {:key, <<key::binary, char>>}, attrs, braces)

  defp scan(<<?=, rest::binary>>, i, {:key, key}, attrs, braces), do: scan(rest, i + 1, {:bare, {:pair, key}, <<>>}, attrs, braces)

  defp scan(<<char, _rest::binary>> = input, i, :post_quote, attrs, braces) when is_blank(char) or char === ?},
    do: scan(input, i, :betwixt, attrs, braces)

  defp scan(_input, _i, _state, _attrs, {_pending, settled}), do: {:error, settled}

  defp push_entity(input, i, {quote, kind, value}, attrs, braces) do
    {decoded, len} = Entity.unescape(input) || {"&", 1}
    scan(binary_part(input, len, byte_size(input) - len), i + len, {quote, kind, value <> decoded}, attrs, braces)
  end

  defp put(attrs, :id, value), do: %{attrs | id: value}
  defp put(attrs, :class, <<>>), do: attrs
  defp put(attrs, :class, value), do: %{attrs | classes: [value | attrs.classes]}

  defp put(attrs, {:pair, key}, value) do
    case String.downcase(key, :ascii) do
      "id" -> put(attrs, :id, value)
      "class" -> put(attrs, :class, value)
      _ -> %{attrs | pairs: [{key, value} | attrs.pairs]}
    end
  end

  defp dedupe_pairs(pairs) do
    pairs |> Enum.reverse() |> Enum.uniq_by(fn {key, _value} -> String.downcase(key, :ascii) end) |> Enum.reverse()
  end
end
