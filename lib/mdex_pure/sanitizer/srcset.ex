defmodule MDExPure.Sanitizer.Srcset do
  @moduledoc false

  @whitespace [?\t, ?\n, ?\f, ?\r, ?\s]
  @max_u64 18_446_744_073_709_551_615

  @type source :: {url :: String.t(), width :: pos_integer() | nil, density :: String.t() | nil}

  @typep state :: :in_descriptor | :in_parens | :after_descriptor
  @typep descriptors :: %{error: boolean(), width: pos_integer() | nil, density: String.t() | nil, height: pos_integer() | nil}

  @spec parse(String.t()) :: [source()]
  def parse(input) when is_binary(input), do: splitting_loop(input, [])

  @spec to_string([source()]) :: String.t()
  def to_string(sources) do
    Enum.map_join(sources, ", ", fn {url, width, density} ->
      IO.iodata_to_binary([url, if(width, do: [" ", Integer.to_string(width), "w"], else: []), if(density, do: [" ", density, "x"], else: [])])
    end)
  end

  @spec splitting_loop(String.t(), [source()]) :: [source()]
  defp splitting_loop(input, candidates) do
    case skip(input, [?, | @whitespace]) do
      "" ->
        Enum.reverse(candidates)

      input ->
        {url, rest} = take_url(input, 0)

        {url, descriptors, rest} =
          if String.ends_with?(url, ","),
            do: {String.trim_trailing(url, ","), [], rest},
            else: Tuple.insert_at(tokenize(:in_descriptor, skip(rest, @whitespace), "", []), 0, url)

        case descriptor_parser(descriptors) do
          {:ok, width, density} -> splitting_loop(rest, [{url, width, density} | candidates])
          :error -> splitting_loop(rest, candidates)
        end
    end
  end

  @spec skip(String.t(), [byte()]) :: String.t()
  defp skip(<<c, rest::binary>>, chars) do
    if c in chars, do: skip(rest, chars), else: <<c, rest::binary>>
  end

  defp skip("", _chars), do: ""

  @spec take_url(String.t(), non_neg_integer()) :: {String.t(), String.t()}
  defp take_url(input, size) do
    case input do
      <<_::binary-size(^size), c, _::binary>> when c not in @whitespace -> take_url(input, size + 1)
      <<url::binary-size(^size), rest::binary>> -> {url, rest}
    end
  end

  @spec tokenize(state(), String.t(), String.t(), [String.t()]) :: {[String.t()], String.t()}
  defp tokenize(:in_descriptor, <<c, rest::binary>>, current, acc) when c in @whitespace,
    do: tokenize(:after_descriptor, rest, "", push(acc, current))

  defp tokenize(:in_descriptor, <<?,, rest::binary>>, current, acc), do: {Enum.reverse(push(acc, current)), rest}
  defp tokenize(:in_descriptor, <<?(, rest::binary>>, current, acc), do: tokenize(:in_parens, rest, current <> "(", acc)
  defp tokenize(:in_descriptor, "", current, acc), do: {Enum.reverse(push(acc, current)), ""}
  defp tokenize(:in_descriptor, <<c, rest::binary>>, current, acc), do: tokenize(:in_descriptor, rest, <<current::binary, c>>, acc)

  defp tokenize(:in_parens, <<?), rest::binary>>, current, acc), do: tokenize(:in_descriptor, rest, current <> ")", acc)
  defp tokenize(:in_parens, "", current, acc), do: {Enum.reverse(push(acc, current)), ""}
  defp tokenize(:in_parens, <<c, rest::binary>>, current, acc), do: tokenize(:in_parens, rest, <<current::binary, c>>, acc)

  defp tokenize(:after_descriptor, <<c, rest::binary>>, current, acc) when c in @whitespace, do: tokenize(:after_descriptor, rest, current, acc)
  defp tokenize(:after_descriptor, "", _current, acc), do: {Enum.reverse(acc), ""}
  defp tokenize(:after_descriptor, input, current, acc), do: tokenize(:in_descriptor, input, current, acc)

  @spec push([String.t()], String.t()) :: [String.t()]
  defp push(acc, ""), do: acc
  defp push(acc, descriptor), do: [descriptor | acc]

  @spec descriptor_parser([String.t()]) :: {:ok, pos_integer() | nil, String.t() | nil} | :error
  defp descriptor_parser(descriptors) do
    state = Enum.reduce(descriptors, %{error: false, width: nil, density: nil, height: nil}, &descriptor/2)

    if state.error or (state.height != nil and state.width == nil), do: :error, else: {:ok, state.width, state.density}
  end

  @spec descriptor(String.t(), descriptors()) :: descriptors()
  defp descriptor(descriptor, state) do
    size = byte_size(descriptor) - 1

    case descriptor do
      <<number::binary-size(^size), unit>> when unit in [?w, ?x, ?h] -> descriptor(unit, number, state)
      _ -> %{state | error: true}
    end
  end

  @spec descriptor(byte(), String.t(), descriptors()) :: descriptors()
  defp descriptor(?w, number, state) do
    case parse_u64(number) do
      {:ok, width} ->
        state = if state.width != nil or state.density != nil, do: %{state | error: true}, else: state
        if width == 0, do: %{state | error: true}, else: %{state | width: width}

      :error ->
        %{state | error: true}
    end
  end

  defp descriptor(?x, number, state) do
    case parse_f64(number) do
      {:ok, density} ->
        state = if state.width != nil or state.density != nil or state.height != nil, do: %{state | error: true}, else: state
        if density == :negative, do: %{state | error: true}, else: %{state | density: density}

      :error ->
        %{state | error: true}
    end
  end

  defp descriptor(?h, number, state) do
    case parse_u64(number) do
      {:ok, height} ->
        state = if state.height != nil or state.density != nil, do: %{state | error: true}, else: state
        if height == 0, do: %{state | error: true}, else: %{state | height: height}

      :error ->
        %{state | error: true}
    end
  end

  @spec parse_u64(String.t()) :: {:ok, non_neg_integer()} | :error
  defp parse_u64("+" <> digits), do: parse_u64_digits(digits)
  defp parse_u64(digits), do: parse_u64_digits(digits)

  @spec parse_u64_digits(String.t()) :: {:ok, non_neg_integer()} | :error
  defp parse_u64_digits(digits) do
    if digits != "" and digits?(digits) do
      n = String.to_integer(digits)
      if n <= @max_u64, do: {:ok, n}, else: :error
    else
      :error
    end
  end

  @spec parse_f64(String.t()) :: {:ok, String.t() | :negative} | :error
  defp parse_f64("-" <> number), do: unsigned_f64(number, "-")
  defp parse_f64("+" <> number), do: unsigned_f64(number, "")
  defp parse_f64(number), do: unsigned_f64(number, "")

  @spec unsigned_f64(String.t(), String.t()) :: {:ok, String.t() | :negative} | :error
  defp unsigned_f64(number, sign) do
    case String.downcase(number, :ascii) do
      "nan" -> {:ok, "NaN"}
      infinity when infinity in ["inf", "infinity"] -> {:ok, if(sign == "-", do: :negative, else: "inf")}
      lower -> decimal(lower, sign)
    end
  end

  @spec decimal(String.t(), String.t()) :: {:ok, String.t() | :negative} | :error
  defp decimal(number, sign) do
    with {mantissa, exponent} <- split_exponent(number),
         {integer, fraction} <- split_fraction(mantissa),
         true <- integer != "" or fraction != "",
         true <- digits?(integer) and digits?(fraction) do
      float = to_float(integer, fraction, exponent)

      cond do
        float == :infinity and sign == "-" -> {:ok, :negative}
        float == :infinity -> {:ok, "inf"}
        float == 0.0 -> {:ok, sign <> "0"}
        sign == "-" -> {:ok, :negative}
        true -> {:ok, display(float)}
      end
    else
      _ -> :error
    end
  end

  @spec split_exponent(String.t()) :: {String.t(), integer()} | :error
  defp split_exponent(number) do
    case String.split(number, "e", parts: 2) do
      [mantissa] -> {mantissa, 0}
      [mantissa, exponent] -> with {:ok, exponent} <- exponent(exponent), do: {mantissa, exponent}
    end
  end

  @spec exponent(String.t()) :: {:ok, integer()} | :error
  defp exponent("-" <> digits), do: with({:ok, n} <- exponent_digits(digits), do: {:ok, -n})
  defp exponent("+" <> digits), do: exponent_digits(digits)
  defp exponent(digits), do: exponent_digits(digits)

  @spec exponent_digits(String.t()) :: {:ok, non_neg_integer()} | :error
  defp exponent_digits(digits), do: if(digits != "" and digits?(digits), do: {:ok, String.to_integer(digits)}, else: :error)

  @spec split_fraction(String.t()) :: {String.t(), String.t()} | :error
  defp split_fraction(mantissa) do
    case String.split(mantissa, ".", parts: 2) do
      [integer] -> if(integer == "", do: :error, else: {integer, ""})
      [integer, fraction] -> {integer, fraction}
    end
  end

  @spec digits?(String.t()) :: boolean()
  defp digits?(binary), do: binary |> :binary.bin_to_list() |> Enum.all?(&(&1 in ?0..?9))

  @spec to_float(String.t(), String.t(), integer()) :: float() | :infinity
  defp to_float(integer, fraction, exponent) do
    digits = String.trim_leading(integer <> fraction, "0")
    magnitude = byte_size(digits) - byte_size(fraction) + exponent

    cond do
      digits == "" -> 0.0
      magnitude > 400 -> :infinity
      magnitude < -400 -> 0.0
      true -> parse_float("0." <> digits <> "e" <> Integer.to_string(magnitude))
    end
  end

  @spec parse_float(String.t()) :: float() | :infinity
  defp parse_float(text) do
    String.to_float(text)
  rescue
    ArgumentError -> :infinity
  end

  @spec display(float()) :: String.t()
  defp display(float) do
    case float |> :erlang.float_to_binary([:short]) |> String.split("e") do
      [plain] -> String.replace_suffix(plain, ".0", "")
      [mantissa, exponent] -> shift(mantissa, String.to_integer(exponent))
    end
  end

  @spec shift(String.t(), integer()) :: String.t()
  defp shift(mantissa, exponent) do
    [integer, fraction] = String.split(mantissa, ".")
    fraction = if fraction == "0", do: "", else: fraction

    if exponent >= 0 do
      digits = integer <> String.pad_trailing(fraction, exponent, "0")
      {whole, rest} = String.split_at(digits, byte_size(integer) + exponent)
      if rest == "", do: whole, else: whole <> "." <> rest
    else
      "0." <> String.duplicate("0", -exponent - byte_size(integer)) <> integer <> fraction
    end
  end
end
