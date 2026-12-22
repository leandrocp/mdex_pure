defmodule MDExPure.Sanitizer.Css.Float32 do
  @moduledoc false

  import Bitwise

  @type bits :: 0..0xFFFFFFFF
  @type extended :: float() | :infinity | :neg_infinity | :nan
  @type notation :: {decimal_point :: boolean(), scientific :: boolean()}

  @typep diy_fp :: {f :: bits(), e :: integer()}

  @infinity 0x7F800000
  @neg_infinity 0xFF800000
  @nan 0xFFC00000
  @overflow (bsl(1, 128) - bsl(1, 103)) * 1.0
  @hidden_bit 0x00800000
  @cached_powers_f {0xAA242499, 0xFD87B5F3, 0xBCE50865, 0x8CBCCC09, 0xD1B71759, 0x9C400000, 0xE8D4A510, 0xAD78EBC6, 0x813F3979, 0xC097CE7C,
                    0x8F7E32CE, 0xD5D238A5}
  @cached_powers_e {-151, -125, -98, -71, -45, -18, 8, 35, 62, 88, 115, 141}
  @min_power -36
  @precision 6

  @spec from_float(extended()) :: bits()
  def from_float(:nan), do: @nan
  def from_float(:infinity), do: @infinity
  def from_float(:neg_infinity), do: @neg_infinity
  def from_float(value) when value >= @overflow, do: @infinity
  def from_float(value) when value <= -@overflow, do: @neg_infinity

  def from_float(value) do
    <<bits::32>> = <<value::float-32>>
    bits
  end

  @spec multiply_by_100(bits()) :: bits()
  def multiply_by_100(bits) do
    case to_float(bits) do
      nil -> bits
      value -> from_float(value * 100.0)
    end
  end

  @spec non_negative?(bits()) :: boolean()
  def non_negative?(bits), do: bits <= @infinity

  @spec zero?(bits()) :: boolean()
  def zero?(bits), do: band(bits, 0x7FFFFFFF) == 0

  @spec fract_zero?(bits()) :: boolean()
  def fract_zero?(bits) do
    case to_float(bits) do
      nil -> false
      value -> trunc(value) == value
    end
  end

  @spec to_float(bits()) :: float() | nil
  defp to_float(bits) when band(bits, @infinity) == @infinity, do: nil

  defp to_float(bits) do
    <<value::float-32>> = <<bits::32>>
    value
  end

  @spec write(bits()) :: {String.t(), notation()}
  def write(bits), do: bits |> dtoa() |> restrict_prec()

  @spec dtoa(bits()) :: String.t()
  defp dtoa(bits) do
    cond do
      bits == 0 ->
        "0.0"

      zero?(bits) ->
        "-0.0"

      true ->
        sign = if bits > 0x80000000 and bits <= @neg_infinity, do: "-", else: ""
        {digits, k} = grisu2(bits)
        sign <> prettify(digits, k)
    end
  end

  @spec grisu2(bits()) :: {[byte()], integer()}
  defp grisu2(bits) do
    v = diy_fp(bits)
    {w_m, {_, w_p_e} = w_p} = normalized_boundaries(v)
    {c_mk, k} = get_cached_power(w_p_e)
    w = v |> normalize() |> mul(c_mk)
    {wp_f, wp_e} = mul(w_p, c_mk)
    {wm_f, _} = mul(w_m, c_mk)
    wp_f = u32(wp_f - 1)
    digit_gen(w, {wp_f, wp_e}, u32(wp_f - u32(wm_f + 1)), k)
  end

  @spec diy_fp(bits()) :: diy_fp()
  defp diy_fp(bits) do
    biased_e = band(bits, @infinity) >>> 23
    significand = band(bits, 0x007FFFFF)
    if biased_e != 0, do: {significand + @hidden_bit, biased_e - 0x7F - 23}, else: {significand, 1 - 0x7F - 23}
  end

  @spec normalize(diy_fp()) :: diy_fp()
  defp normalize({f, e}) when band(f, 0x80000000) == 0, do: normalize({f <<< 1, e - 1})
  defp normalize(fp), do: fp

  @spec normalize_boundary(diy_fp()) :: diy_fp()
  defp normalize_boundary({f, e}) when band(f, @hidden_bit <<< 1) == 0, do: normalize_boundary({f <<< 1, e - 1})
  defp normalize_boundary({f, e}), do: {shl(f, 7), e - 7}

  @spec normalized_boundaries(diy_fp()) :: {diy_fp(), diy_fp()}
  defp normalized_boundaries({f, e}) do
    {pl_f, pl_e} = normalize_boundary({(f <<< 1) + 1, e - 1})
    {mi_f, mi_e} = if f == @hidden_bit, do: {(f <<< 2) - 1, e - 2}, else: {(f <<< 1) - 1, e - 1}
    {{shl(mi_f, mi_e - pl_e), pl_e}, {pl_f, pl_e}}
  end

  @spec get_cached_power(integer()) :: {diy_fp(), integer()}
  defp get_cached_power(e) do
    dk = (3 - 32 - e) * 0.30102999566398114 - (@min_power + 1)
    k = trunc(dk)
    k = if dk - k > 0.0, do: k + 1, else: k
    index = (k >>> 3) + 1
    {{elem(@cached_powers_f, index), elem(@cached_powers_e, index)}, -(@min_power + (index <<< 3))}
  end

  @spec mul(diy_fp(), diy_fp()) :: diy_fp()
  defp mul({f1, e1}, {f2, e2}), do: {(f1 * f2 + (1 <<< 31)) >>> 32, e1 + e2 + 32}

  @spec u32(integer()) :: bits()
  defp u32(n), do: band(n, 0xFFFFFFFF)

  @spec shl(integer(), integer()) :: bits()
  defp shl(n, shift), do: u32(n <<< band(shift, 31))

  @spec digit_gen(diy_fp(), diy_fp(), bits(), integer()) :: {[byte()], integer()}
  defp digit_gen({w_f, _}, {mp_f, mp_e}, delta, k) do
    shift = band(-mp_e, 31)
    one_f = shl(1, shift)
    wp_w = u32(mp_f - w_f)
    p1 = mp_f >>> shift
    p2 = band(mp_f, u32(one_f - 1))
    integral_digits(p1, p2, count_decimal_digit32(p1), [], %{delta: delta, k: k, shift: shift, one_f: one_f, wp_w: wp_w})
  end

  @typep context :: %{delta: bits(), k: integer(), shift: 0..31, one_f: bits(), wp_w: bits()}

  @spec integral_digits(bits(), bits(), 0..10, [byte()], context()) :: {[byte()], integer()}
  defp integral_digits(_p1, p2, 0, digits, c), do: fractional_digits(p2, c.delta, 0, digits, c)

  defp integral_digits(p1, p2, kappa, digits, c) do
    power = pow10(kappa - 1)
    digits = push(digits, div(p1, power))
    p1 = rem(p1, power)
    kappa = kappa - 1
    tmp = u32(shl(p1, c.shift) + p2)

    if tmp <= c.delta,
      do: {digits |> grisu_round(c.delta, tmp, shl(pow10(kappa), c.shift), c.wp_w) |> Enum.reverse(), c.k + kappa},
      else: integral_digits(p1, p2, kappa, digits, c)
  end

  @spec fractional_digits(bits(), bits(), integer(), [byte()], context()) :: {[byte()], integer()}
  defp fractional_digits(p2, delta, kappa, digits, c) do
    p2 = u32(p2 * 10)
    delta = u32(delta * 10)
    digits = push(digits, band(p2 >>> c.shift, 0xFF))
    p2 = band(p2, u32(c.one_f - 1))
    kappa = kappa - 1

    if p2 < delta do
      index = -kappa
      wp_w = u32(c.wp_w * if(index < 9, do: pow10(index), else: 0))
      {digits |> grisu_round(delta, p2, c.one_f, wp_w) |> Enum.reverse(), c.k + kappa}
    else
      fractional_digits(p2, delta, kappa, digits, c)
    end
  end

  @spec push([byte()], non_neg_integer()) :: [byte()]
  defp push([], 0), do: []
  defp push(digits, d), do: [band(?0 + d, 0xFF) | digits]

  @spec grisu_round([byte()], bits(), bits(), bits(), bits()) :: [byte()]
  defp grisu_round([last | digits] = all, delta, rest, ten_kappa, wp_w) do
    if rest < wp_w and u32(delta - rest) >= ten_kappa and (u32(rest + ten_kappa) < wp_w or u32(wp_w - rest) > u32(rest + ten_kappa - wp_w)),
      do: grisu_round([band(last - 1, 0xFF) | digits], delta, u32(rest + ten_kappa), ten_kappa, wp_w),
      else: all
  end

  defp grisu_round([], _delta, _rest, _ten_kappa, _wp_w), do: []

  @spec count_decimal_digit32(bits()) :: 1..9
  defp count_decimal_digit32(n) do
    cond do
      n < 10 -> 1
      n < 100 -> 2
      n < 1000 -> 3
      n < 10_000 -> 4
      n < 100_000 -> 5
      n < 1_000_000 -> 6
      n < 10_000_000 -> 7
      n < 100_000_000 -> 8
      true -> 9
    end
  end

  @spec pow10(0..9) :: pos_integer()
  defp pow10(n), do: elem({1, 10, 100, 1000, 10_000, 100_000, 1_000_000, 10_000_000, 100_000_000, 1_000_000_000}, n)

  @spec prettify([byte()], integer()) :: String.t()
  defp prettify(digits, k) do
    length = length(digits)
    kk = length + k
    digits = IO.iodata_to_binary(digits)

    cond do
      0 <= k and kk <= 21 ->
        digits <> String.duplicate("0", k) <> ".0"

      0 < kk and kk <= 21 ->
        binary_part(digits, 0, kk) <> "." <> binary_part(digits, kk, length - kk)

      -6 < kk and kk <= 0 ->
        "0." <> String.duplicate("0", -kk) <> digits

      length == 1 ->
        digits <> "e" <> Integer.to_string(kk - 1)

      true ->
        binary_part(digits, 0, 1) <> "." <> binary_part(digits, 1, length - 1) <> "e" <> Integer.to_string(kk - 1)
    end
  end

  @spec restrict_prec(String.t()) :: {String.t(), notation()}
  defp restrict_prec(string) do
    {coefficient, exponent} =
      case :binary.split(string, "e") do
        [coefficient, exponent] -> {coefficient, "e" <> exponent}
        [coefficient] -> {coefficient, ""}
      end

    {sign, coefficient} =
      case coefficient do
        "-" <> coefficient -> {?-, "0" <> coefficient}
        coefficient -> {nil, coefficient}
      end

    buf = List.to_tuple([?0 | :binary.bin_to_list(coefficient)])
    coeff_end = tuple_size(buf)

    case Enum.find(1..(coeff_end - 1), &(elem(buf, &1) not in [?0, ?.])) do
      nil ->
        {"0", {false, false}}

      prec_start ->
        pos_dot = Enum.find(1..(coeff_end - 1), coeff_end, &(elem(buf, &1) == ?.))
        prec_end = if pos_dot > prec_start and pos_dot <= prec_start + @precision, do: prec_start + @precision + 1, else: prec_start + @precision

        {buf, new_coeff_end} =
          cond do
            prec_end >= coeff_end -> {buf, coeff_end}
            elem(buf, prec_end) >= ?5 -> round_up(buf, prec_end - 1, prec_end)
            true -> {buf, prec_end}
          end

        {buf, new_coeff_end} =
          if new_coeff_end < pos_dot,
            do: {Enum.reduce(new_coeff_end..(pos_dot - 1), buf, &put_elem(&2, &1, ?0)), pos_dot},
            else: {buf, strip_zeros(buf, new_coeff_end - 1, new_coeff_end)}

        {buf, first} =
          cond do
            sign != nil and elem(buf, 1) == ?0 and elem(buf, 2) != ?. -> {put_elem(buf, 1, sign), 1}
            sign != nil -> {put_elem(buf, 0, sign), 0}
            elem(buf, 0) == ?0 and elem(buf, 1) != ?. -> {buf, 1}
            true -> {buf, 0}
          end

        digits = buf |> Tuple.to_list() |> Enum.slice(first, new_coeff_end - first) |> :binary.list_to_bin()
        {digits <> exponent, {pos_dot < new_coeff_end, exponent != ""}}
    end
  end

  @spec round_up(tuple(), integer(), non_neg_integer()) :: {tuple(), non_neg_integer()}
  defp round_up(buf, i, new_coeff_end) when i < 0, do: {buf, new_coeff_end}

  defp round_up(buf, i, new_coeff_end) do
    case elem(buf, i) do
      ?. -> round_up(buf, i - 1, new_coeff_end)
      ?9 -> round_up(put_elem(buf, i, ?0), i - 1, new_coeff_end)
      digit -> {put_elem(buf, i, digit + 1), i + 1}
    end
  end

  @spec strip_zeros(tuple(), integer(), non_neg_integer()) :: non_neg_integer()
  defp strip_zeros(_buf, i, new_coeff_end) when i < 0, do: new_coeff_end

  defp strip_zeros(buf, i, new_coeff_end) do
    case elem(buf, i) do
      ?0 -> strip_zeros(buf, i - 1, i)
      ?. -> i
      _ -> new_coeff_end
    end
  end
end
