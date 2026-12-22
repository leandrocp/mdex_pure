defmodule MDExPure.Sanitizer.Css.Tokenizer do
  @moduledoc false

  alias MDExPure.Sanitizer.Css.Float32

  @type numeric :: {has_sign :: boolean(), value :: Float32.bits(), int_value :: -0x80000000..0x7FFFFFFF | nil}
  @type token ::
          {:ident, String.t()}
          | {:at_keyword, String.t()}
          | {:hash, String.t()}
          | {:id_hash, String.t()}
          | {:quoted_string, String.t()}
          | {:unquoted_url, String.t()}
          | {:delim, byte()}
          | {:number, numeric()}
          | {:percentage, numeric()}
          | {:dimension, numeric(), String.t()}
          | {:function, String.t()}
          | :white_space
          | :comment
          | :colon
          | :semicolon
          | :comma
          | :include_match
          | :dash_match
          | :prefix_match
          | :suffix_match
          | :substring_match
          | :cdo
          | :cdc
          | :parenthesis_block
          | :square_bracket_block
          | :curly_bracket_block
          | :bad_url
          | :bad_string
          | :close_parenthesis
          | :close_square_bracket
          | :close_curly_bracket

  @typep extended :: Float32.extended()

  @replacement "\uFFFD"

  defguardp is_newline(c) when c in [?\n, ?\f, ?\r]
  defguardp is_blank(c) when c in [?\s, ?\t]
  defguardp is_digit(c) when c in ?0..?9
  defguardp is_letter(c) when c in ?a..?z or c in ?A..?Z
  defguardp is_hex(c) when c in ?0..?9 or c in ?a..?f or c in ?A..?F
  defguardp is_name(c) when is_letter(c) or is_digit(c) or c in [?_, ?-] or c >= 0x80
  defguardp is_non_printable(c) when c in 0x01..0x08 or c == 0x0B or c in 0x0E..0x1F or c == 0x7F

  @spec next_token(binary()) :: {token(), binary()} | :eof
  def next_token(<<>>), do: :eof
  def next_token(<<c, rest::binary>>) when is_blank(c) or is_newline(c), do: {:white_space, consume_whitespace(rest)}
  def next_token(<<?", rest::binary>>), do: consume_string(rest, ?")
  def next_token(<<?', rest::binary>>), do: consume_string(rest, ?')

  def next_token(<<?#, rest::binary>>) do
    cond do
      ident_start?(rest) -> name_token(:id_hash, rest)
      match?(<<c, _::binary>> when is_digit(c) or c == ?-, rest) -> name_token(:hash, rest)
      true -> {{:delim, ?#}, rest}
    end
  end

  def next_token(<<"$=", rest::binary>>), do: {:suffix_match, rest}
  def next_token(<<?(, rest::binary>>), do: {:parenthesis_block, rest}
  def next_token(<<?), rest::binary>>), do: {:close_parenthesis, rest}
  def next_token(<<"*=", rest::binary>>), do: {:substring_match, rest}
  def next_token(<<?+, c, _::binary>> = input) when is_digit(c), do: consume_numeric(input)
  def next_token(<<?+, ?., c, _::binary>> = input) when is_digit(c), do: consume_numeric(input)
  def next_token(<<?,, rest::binary>>), do: {:comma, rest}
  def next_token(<<?-, c, _::binary>> = input) when is_digit(c), do: consume_numeric(input)
  def next_token(<<?-, ?., c, _::binary>> = input) when is_digit(c), do: consume_numeric(input)
  def next_token(<<"-->", rest::binary>>), do: {:cdc, rest}

  def next_token(<<?-, rest::binary>> = input) do
    if ident_start?(input), do: consume_ident_like(input), else: {{:delim, ?-}, rest}
  end

  def next_token(<<?., c, _::binary>> = input) when is_digit(c), do: consume_numeric(input)
  def next_token(<<"/*", rest::binary>>), do: {:comment, consume_comment(rest)}
  def next_token(<<c, _::binary>> = input) when is_digit(c), do: consume_numeric(input)
  def next_token(<<?:, rest::binary>>), do: {:colon, rest}
  def next_token(<<?;, rest::binary>>), do: {:semicolon, rest}
  def next_token(<<"<!--", rest::binary>>), do: {:cdo, rest}

  def next_token(<<?@, rest::binary>>) do
    if ident_start?(rest), do: name_token(:at_keyword, rest), else: {{:delim, ?@}, rest}
  end

  def next_token(<<c, _::binary>> = input) when is_letter(c) or c in [?_, 0], do: consume_ident_like(input)
  def next_token(<<?[, rest::binary>>), do: {:square_bracket_block, rest}
  def next_token(<<?\\, c, _::binary>> = input) when is_newline(c), do: {{:delim, ?\\}, skip(input, 1)}
  def next_token(<<?\\, _::binary>> = input), do: consume_ident_like(input)
  def next_token(<<?], rest::binary>>), do: {:close_square_bracket, rest}
  def next_token(<<"^=", rest::binary>>), do: {:prefix_match, rest}
  def next_token(<<?{, rest::binary>>), do: {:curly_bracket_block, rest}
  def next_token(<<"|=", rest::binary>>), do: {:dash_match, rest}
  def next_token(<<?}, rest::binary>>), do: {:close_curly_bracket, rest}
  def next_token(<<"~=", rest::binary>>), do: {:include_match, rest}
  def next_token(<<c, _::binary>> = input) when c >= 0x80, do: consume_ident_like(input)
  def next_token(<<c, rest::binary>>), do: {{:delim, c}, rest}

  @spec skip_whitespace(binary()) :: binary()
  def skip_whitespace(<<c, rest::binary>>) when is_blank(c) or is_newline(c), do: skip_whitespace(rest)
  def skip_whitespace(<<"/*", rest::binary>>), do: rest |> consume_comment() |> skip_whitespace()
  def skip_whitespace(rest), do: rest

  @spec consume_whitespace(binary()) :: binary()
  defp consume_whitespace(<<c, rest::binary>>) when is_blank(c) or is_newline(c), do: consume_whitespace(rest)
  defp consume_whitespace(rest), do: rest

  @spec consume_comment(binary()) :: binary()
  defp consume_comment(<<"*/", rest::binary>>), do: rest
  defp consume_comment(<<_, rest::binary>>), do: consume_comment(rest)
  defp consume_comment(<<>>), do: <<>>

  @spec consume_newline(binary()) :: binary()
  defp consume_newline(<<"\r\n", rest::binary>>), do: rest
  defp consume_newline(<<_, rest::binary>>), do: rest

  @spec consume_string(binary(), ?" | ?') :: {{:quoted_string, String.t()} | :bad_string, binary()}
  defp consume_string(rest, quote), do: consume_quoted_string(rest, quote, <<>>)

  @spec consume_quoted_string(binary(), ?" | ?', binary()) :: {{:quoted_string, String.t()} | :bad_string, binary()}
  defp consume_quoted_string(<<>>, _quote, acc), do: {{:quoted_string, acc}, <<>>}
  defp consume_quoted_string(<<quote, rest::binary>>, quote, acc), do: {{:quoted_string, acc}, rest}
  defp consume_quoted_string(<<c, _::binary>> = rest, _quote, _acc) when is_newline(c), do: {:bad_string, rest}
  defp consume_quoted_string(<<?\\>>, _quote, acc), do: {{:quoted_string, acc}, <<>>}

  defp consume_quoted_string(<<?\\, c, _::binary>> = rest, quote, acc) when is_newline(c),
    do: rest |> skip(1) |> consume_newline() |> consume_quoted_string(quote, acc)

  defp consume_quoted_string(<<?\\, rest::binary>>, quote, acc) do
    {char, rest} = consume_escape(rest)
    consume_quoted_string(rest, quote, <<acc::binary, char::binary>>)
  end

  defp consume_quoted_string(<<0, rest::binary>>, quote, acc), do: consume_quoted_string(rest, quote, <<acc::binary, @replacement>>)
  defp consume_quoted_string(<<c, rest::binary>>, quote, acc), do: consume_quoted_string(rest, quote, <<acc::binary, c>>)

  @spec skip(binary(), non_neg_integer()) :: binary()
  defp skip(binary, n), do: binary_part(binary, n, byte_size(binary) - n)

  @spec ident_start?(binary()) :: boolean()
  defp ident_start?(<<c, _::binary>>) when is_letter(c) or c in [?_, 0] or c >= 0x80, do: true
  defp ident_start?(<<?-, c, _::binary>>) when is_letter(c) or c in [?-, ?_, 0, ?\\] or c >= 0x80, do: true
  defp ident_start?(<<?\\, c, _::binary>>) when is_newline(c), do: false
  defp ident_start?(<<?\\, _::binary>>), do: true
  defp ident_start?(_rest), do: false

  @spec name_token(:id_hash | :hash | :at_keyword, binary()) :: {token(), binary()}
  defp name_token(kind, rest) do
    {name, rest} = consume_name(rest, <<>>)
    {{kind, name}, rest}
  end

  @spec consume_ident_like(binary()) :: {token(), binary()}
  defp consume_ident_like(input) do
    case consume_name(input, <<>>) do
      {name, <<?(, rest::binary>>} ->
        if String.downcase(name, :ascii) == "url", do: consume_unquoted_url(rest, name), else: {{:function, name}, rest}

      {name, rest} ->
        {{:ident, name}, rest}
    end
  end

  @spec consume_name(binary(), binary()) :: {String.t(), binary()}
  defp consume_name(<<?\\, c, _::binary>> = rest, acc) when is_newline(c), do: {acc, rest}

  defp consume_name(<<?\\, rest::binary>>, acc) do
    {char, rest} = consume_escape(rest)
    consume_name(rest, <<acc::binary, char::binary>>)
  end

  defp consume_name(<<0, rest::binary>>, acc), do: consume_name(rest, <<acc::binary, @replacement>>)
  defp consume_name(<<c, rest::binary>>, acc) when is_name(c), do: consume_name(rest, <<acc::binary, c>>)
  defp consume_name(rest, acc), do: {acc, rest}

  @spec consume_escape(binary()) :: {String.t(), binary()}
  defp consume_escape(<<>>), do: {@replacement, <<>>}

  defp consume_escape(<<c, _::binary>> = rest) when is_hex(c) do
    {code, rest} = consume_hex_digits(rest, 0, 0)

    rest =
      case rest do
        <<c, rest::binary>> when is_blank(c) -> rest
        <<c, _::binary>> when is_newline(c) -> consume_newline(rest)
        _ -> rest
      end

    if code == 0 or code in 0xD800..0xDFFF or code > 0x10FFFF, do: {@replacement, rest}, else: {<<code::utf8>>, rest}
  end

  defp consume_escape(<<0, rest::binary>>), do: {@replacement, rest}
  defp consume_escape(<<c::utf8, rest::binary>>), do: {<<c::utf8>>, rest}
  defp consume_escape(<<c, rest::binary>>), do: {<<c>>, rest}

  @spec consume_hex_digits(binary(), non_neg_integer(), 0..6) :: {non_neg_integer(), binary()}
  defp consume_hex_digits(<<c, rest::binary>>, value, digits) when digits < 6 and is_hex(c),
    do: consume_hex_digits(rest, value * 16 + hex_digit(c), digits + 1)

  defp consume_hex_digits(rest, value, _digits), do: {value, rest}

  @spec hex_digit(byte()) :: 0..15
  defp hex_digit(c) when is_digit(c), do: c - ?0
  defp hex_digit(c) when c in ?a..?f, do: c - ?a + 10
  defp hex_digit(c) when c in ?A..?F, do: c - ?A + 10

  @spec consume_unquoted_url(binary(), String.t()) :: {token(), binary()}
  defp consume_unquoted_url(after_parenthesis, name) do
    case consume_whitespace(after_parenthesis) do
      <<c, _::binary>> when c in [?", ?'] -> {{:function, name}, after_parenthesis}
      <<?), rest::binary>> -> {{:unquoted_url, ""}, rest}
      <<>> -> {{:unquoted_url, ""}, <<>>}
      rest -> consume_unquoted_url_internal(rest, <<>>)
    end
  end

  @spec consume_unquoted_url_internal(binary(), binary()) :: {{:unquoted_url, String.t()} | :bad_url, binary()}
  defp consume_unquoted_url_internal(<<>>, acc), do: {{:unquoted_url, acc}, <<>>}
  defp consume_unquoted_url_internal(<<c, _::binary>> = rest, acc) when is_blank(c) or is_newline(c), do: consume_url_end(rest, acc)
  defp consume_unquoted_url_internal(<<?), rest::binary>>, acc), do: {{:unquoted_url, acc}, rest}
  defp consume_unquoted_url_internal(<<c, rest::binary>>, _acc) when is_non_printable(c) or c in [?", ?', ?(], do: consume_bad_url(rest)
  defp consume_unquoted_url_internal(<<?\\, c, _::binary>> = rest, _acc) when is_newline(c), do: rest |> skip(1) |> consume_bad_url()

  defp consume_unquoted_url_internal(<<?\\, rest::binary>>, acc) do
    {char, rest} = consume_escape(rest)
    consume_unquoted_url_internal(rest, <<acc::binary, char::binary>>)
  end

  defp consume_unquoted_url_internal(<<0, rest::binary>>, acc), do: consume_unquoted_url_internal(rest, <<acc::binary, @replacement>>)
  defp consume_unquoted_url_internal(<<c, rest::binary>>, acc), do: consume_unquoted_url_internal(rest, <<acc::binary, c>>)

  @spec consume_url_end(binary(), String.t()) :: {{:unquoted_url, String.t()} | :bad_url, binary()}
  defp consume_url_end(<<>>, url), do: {{:unquoted_url, url}, <<>>}
  defp consume_url_end(<<?), rest::binary>>, url), do: {{:unquoted_url, url}, rest}
  defp consume_url_end(<<c, rest::binary>>, url) when is_blank(c) or is_newline(c), do: consume_url_end(rest, url)
  defp consume_url_end(<<_, rest::binary>>, _url), do: consume_bad_url(rest)

  @spec consume_bad_url(binary()) :: {:bad_url, binary()}
  defp consume_bad_url(<<>>), do: {:bad_url, <<>>}
  defp consume_bad_url(<<?), rest::binary>>), do: {:bad_url, rest}
  defp consume_bad_url(<<?\\, c, rest::binary>>) when c in [?), ?\\], do: consume_bad_url(rest)
  defp consume_bad_url(<<_, rest::binary>>), do: consume_bad_url(rest)

  @spec consume_numeric(binary()) :: {token(), binary()}
  defp consume_numeric(input) do
    {has_sign, sign, rest} = sign(input)
    {integral, rest} = digits(rest, 0.0)

    {fractional, integer?, rest} =
      case rest do
        <<?., c, _::binary>> when is_digit(c) ->
          {fractional, rest} = fraction(skip(rest, 1), 0.0, 0.1)
          {fractional, false, rest}

        _ ->
          {0.0, true, rest}
      end

    value = multiply(sign, add(integral, fractional))

    {value, integer?, rest} =
      case rest do
        <<e, c, _::binary>> when e in [?e, ?E] and is_digit(c) -> exponent(value, skip(rest, 1))
        <<e, s, c, _::binary>> when e in [?e, ?E] and s in [?+, ?-] and is_digit(c) -> exponent(value, skip(rest, 1))
        _ -> {value, integer?, rest}
      end

    int_value = if integer?, do: int_value(value)

    case rest do
      <<?%, rest::binary>> ->
        {{:percentage, {has_sign, value |> divide_by_100() |> Float32.from_float(), int_value}}, rest}

      _ ->
        numeric = {has_sign, Float32.from_float(value), int_value}

        if ident_start?(rest) do
          {unit, rest} = consume_name(rest, <<>>)
          {{:dimension, numeric, unit}, rest}
        else
          {{:number, numeric}, rest}
        end
    end
  end

  @spec int_value(extended()) :: -0x80000000..0x7FFFFFFF
  defp int_value(:infinity), do: 0x7FFFFFFF
  defp int_value(:neg_infinity), do: -0x80000000
  defp int_value(value) when value >= 0x7FFFFFFF, do: 0x7FFFFFFF
  defp int_value(value) when value <= -0x80000000, do: -0x80000000
  defp int_value(value), do: trunc(value)

  @spec sign(binary()) :: {boolean(), float(), binary()}
  defp sign(<<?-, rest::binary>>), do: {true, -1.0, rest}
  defp sign(<<?+, rest::binary>>), do: {true, 1.0, rest}
  defp sign(rest), do: {false, 1.0, rest}

  @spec digits(binary(), extended()) :: {extended(), binary()}
  defp digits(<<c, rest::binary>>, acc) when is_digit(c), do: digits(rest, acc |> multiply(10.0) |> add((c - ?0) * 1.0))
  defp digits(rest, acc), do: {acc, rest}

  @spec fraction(binary(), float(), float()) :: {float(), binary()}
  defp fraction(<<c, rest::binary>>, acc, factor) when is_digit(c), do: fraction(rest, acc + (c - ?0) * factor, factor * 0.1)
  defp fraction(rest, acc, _factor), do: {acc, rest}

  @spec exponent(extended(), binary()) :: {extended(), false, binary()}
  defp exponent(value, rest) do
    {_has_sign, sign, rest} = sign(rest)
    {exponent, rest} = digits(rest, 0.0)
    {multiply(value, power_of_10(multiply(sign, exponent))), false, rest}
  end

  @spec power_of_10(extended()) :: extended()
  defp power_of_10(:infinity), do: :infinity
  defp power_of_10(:neg_infinity), do: 0.0

  defp power_of_10(exponent) do
    :math.pow(10.0, exponent)
  rescue
    ArithmeticError -> if exponent > 0, do: :infinity, else: 0.0
  end

  @spec add(extended(), float()) :: extended()
  defp add(:infinity, _b), do: :infinity

  defp add(a, b) do
    a + b
  rescue
    ArithmeticError -> :infinity
  end

  @spec multiply(extended(), extended()) :: extended()
  defp multiply(:nan, _b), do: :nan
  defp multiply(_a, :nan), do: :nan
  defp multiply(a, b) when is_float(a) and is_float(b), do: multiply_floats(a, b)

  defp multiply(a, b) do
    case {extended_sign(a), extended_sign(b)} do
      {0, _} -> :nan
      {_, 0} -> :nan
      {s, s} -> :infinity
      _ -> :neg_infinity
    end
  end

  @spec multiply_floats(float(), float()) :: extended()
  defp multiply_floats(a, b) do
    a * b
  rescue
    ArithmeticError -> if negative?(a) == negative?(b), do: :infinity, else: :neg_infinity
  end

  @spec extended_sign(extended()) :: -1 | 0 | 1
  defp extended_sign(:infinity), do: 1
  defp extended_sign(:neg_infinity), do: -1
  defp extended_sign(value) when value == 0.0, do: 0
  defp extended_sign(value), do: if(negative?(value), do: -1, else: 1)

  @spec negative?(float()) :: boolean()
  defp negative?(value) do
    <<sign::1, _::63>> = <<value::float>>
    sign == 1
  end

  @spec divide_by_100(extended()) :: extended()
  defp divide_by_100(value) when is_float(value), do: value / 100.0
  defp divide_by_100(value), do: value
end
