defmodule MDExPure.Sanitizer.Css.Serializer do
  @moduledoc false

  alias MDExPure.Sanitizer.Css.Float32
  alias MDExPure.Sanitizer.Css.Tokenizer

  @type serializable ::
          {:ident, String.t()}
          | {:at_keyword, String.t()}
          | {:hash, String.t()}
          | {:id_hash, String.t()}
          | {:quoted_string, String.t()}
          | {:delim, byte()}
          | {:number, Tokenizer.numeric()}
          | {:percentage, Tokenizer.numeric()}
          | {:dimension, Tokenizer.numeric(), String.t()}
          | {:function, String.t()}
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
          | :close_parenthesis
          | :close_square_bracket
          | :close_curly_bracket

  defguardp is_name(c) when c in ?0..?9 or c in ?A..?Z or c in ?a..?z or c in [?_, ?-] or c >= 0x80
  defguardp is_control(c) when c in 0x01..0x1F or c == 0x7F

  @spec to_css(serializable()) :: String.t()
  def to_css({:ident, value}), do: serialize_identifier(value)
  def to_css({:at_keyword, value}), do: "@" <> serialize_identifier(value)
  def to_css({:hash, value}), do: "#" <> serialize_name(value)
  def to_css({:id_hash, value}), do: "#" <> serialize_identifier(value)
  def to_css({:quoted_string, value}), do: serialize_string(value)
  def to_css({:delim, value}), do: <<value>>
  def to_css({:number, numeric}), do: write_numeric(numeric)
  def to_css({:percentage, {has_sign, unit_value, int_value}}), do: write_numeric({has_sign, Float32.multiply_by_100(unit_value), int_value}) <> "%"
  def to_css({:dimension, numeric, <<e, rest::binary>>}) when e in [?e, ?E] and rest == "", do: write_numeric(numeric) <> "\\65 "

  def to_css({:dimension, numeric, <<e, ?-, _::binary>> = unit}) when e in [?e, ?E],
    do: write_numeric(numeric) <> "\\65 " <> serialize_name(binary_part(unit, 1, byte_size(unit) - 1))

  def to_css({:dimension, numeric, unit}), do: write_numeric(numeric) <> serialize_identifier(unit)
  def to_css({:function, name}), do: serialize_identifier(name) <> "("
  def to_css(:colon), do: ":"
  def to_css(:semicolon), do: ";"
  def to_css(:comma), do: ","
  def to_css(:include_match), do: "~="
  def to_css(:dash_match), do: "|="
  def to_css(:prefix_match), do: "^="
  def to_css(:suffix_match), do: "$="
  def to_css(:substring_match), do: "*="
  def to_css(:cdo), do: "<!--"
  def to_css(:cdc), do: "-->"
  def to_css(:parenthesis_block), do: "("
  def to_css(:square_bracket_block), do: "["
  def to_css(:curly_bracket_block), do: "{"
  def to_css(:close_parenthesis), do: ")"
  def to_css(:close_square_bracket), do: "]"
  def to_css(:close_curly_bracket), do: "}"

  @spec write_numeric(Tokenizer.numeric()) :: String.t()
  defp write_numeric({has_sign, value, int_value}) do
    plus = if has_sign and Float32.non_negative?(value), do: "+", else: ""

    cond do
      Float32.zero?(value) and not Float32.non_negative?(value) ->
        "-0"

      int_value != nil ->
        plus <> Integer.to_string(int_value)

      true ->
        {digits, {decimal_point, scientific}} = Float32.write(value)
        suffix = if Float32.fract_zero?(value) and not decimal_point and not scientific, do: ".0", else: ""
        plus <> digits <> suffix
    end
  end

  @spec serialize_identifier(String.t()) :: String.t()
  def serialize_identifier(""), do: ""
  def serialize_identifier("--" <> value), do: "--" <> serialize_name(value)
  def serialize_identifier("-"), do: "\\-"
  def serialize_identifier("-" <> value), do: "-" <> leading_digit(value)
  def serialize_identifier(value), do: leading_digit(value)

  @spec leading_digit(String.t()) :: String.t()
  defp leading_digit(<<digit, value::binary>>) when digit in ?0..?9, do: hex_escape(digit) <> serialize_name(value)
  defp leading_digit(value), do: serialize_name(value)

  @spec serialize_name(String.t()) :: String.t()
  def serialize_name(value), do: for(<<c <- value>>, into: "", do: name_byte(c))

  @spec name_byte(byte()) :: binary()
  defp name_byte(c) when is_name(c), do: <<c>>
  defp name_byte(0), do: "\uFFFD"
  defp name_byte(c) when is_control(c), do: hex_escape(c)
  defp name_byte(c), do: <<?\\, c>>

  @spec serialize_string(String.t()) :: String.t()
  def serialize_string(value), do: "\"" <> for(<<c <- value>>, into: "", do: string_byte(c)) <> "\""

  @spec string_byte(byte()) :: binary()
  defp string_byte(?"), do: "\\\""
  defp string_byte(?\\), do: "\\\\"
  defp string_byte(0), do: "\uFFFD"
  defp string_byte(c) when is_control(c), do: hex_escape(c)
  defp string_byte(c), do: <<c>>

  @spec hex_escape(byte()) :: String.t()
  defp hex_escape(c), do: "\\" <> String.downcase(Integer.to_string(c, 16)) <> " "
end
