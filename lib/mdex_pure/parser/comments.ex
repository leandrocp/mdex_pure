defmodule MDExPure.Parser.Comments do
  @moduledoc false

  @typedoc "A byte offset into a binary."
  @type offset :: non_neg_integer()

  @doc """
  The scan of comrak's `handle_ofm_comment` in `parser/inlines.rs`: the offset
  of the second `%` of the first `%%` that starts at `pos` or later, or `nil`
  when a line ending or the end of `input` comes first.

  `pos` is the offset after the opening `%%`.
  """
  @spec inline_end(binary(), offset()) :: pos_integer() | nil
  def inline_end(input, pos) do
    case input do
      <<_::binary-size(^pos), rest::binary>> -> closer(rest, pos)
      _ -> nil
    end
  end

  @spec closer(binary(), offset()) :: pos_integer() | nil
  defp closer(<<?%, ?%, _::binary>>, pos), do: pos + 1
  defp closer(<<?\n, _::binary>>, _pos), do: nil
  defp closer(<<_byte, rest::binary>>, pos), do: closer(rest, pos + 1)
  defp closer(<<>>, _pos), do: nil

  @doc """
  The check of comrak's `handle_ofm_comment` in `parser/mod.rs`: whether
  `line`, the rest of a line from its first character that is not a space or a
  tab, opens a block comment. It does when it starts with `%%` and has no `%`
  after that.
  """
  @spec block_start?(binary()) :: boolean()
  def block_start?(<<"%%", rest::binary>>), do: :binary.match(rest, "%") == :nomatch
  def block_start?(_line), do: false

  @doc """
  The offset of the first `%%` of `line` that starts at `offset` or later,
  which closes a block comment, or `nil`.
  """
  @spec block_end(binary(), offset()) :: offset() | nil
  def block_end(line, offset) do
    case line do
      <<_::binary-size(^offset), rest::binary>> ->
        case :binary.match(rest, "%%") do
          {found, 2} -> offset + found
          :nomatch -> nil
        end

      _ ->
        nil
    end
  end
end
