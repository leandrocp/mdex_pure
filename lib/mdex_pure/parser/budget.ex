defmodule MDExPure.Parser.Budget do
  @moduledoc false

  alias MDExPure.Parser.Blocks

  @max_heap_words 2 ** 58
  @max_milliseconds 2 ** 32 - 1

  @type error :: MDEx.ParseMemoryExceededError.t() | MDEx.ParseTimeExceededError.t()

  @doc """
  Parses `markdown` within the limits of `budget:`.

  With a limit, the parse runs in a process of its own, which the BEAM kills when
  its heap and the binaries it refers to grow over `parse_memory:`, and which
  exits after `parse_time:`, also when the caller is gone. It parses a copy of
  `markdown`, so that a larger binary `markdown` is a part of does not count.
  """
  @spec parse(MDExPure.markdown(), MDEx.Options.t()) :: {:ok, MDExPure.Document.t()} | {:error, error()}
  def parse(markdown, %MDEx.Options{budget: budget} = options) do
    case {budget[:parse_memory] || 0, budget[:parse_time] || 0} do
      {0, 0} -> {:ok, Blocks.parse(markdown, options)}
      {parse_memory, parse_time} -> parse(:binary.copy(markdown), options, parse_memory, parse_time)
    end
  end

  @spec parse(MDExPure.markdown(), MDEx.Options.t(), non_neg_integer(), non_neg_integer()) ::
          {:ok, MDExPure.Document.t()} | {:error, error()}
  defp parse(markdown, options, parse_memory, parse_time) do
    {pid, ref} =
      spawn_monitor(fn ->
        if parse_memory > 0,
          do: Process.flag(:max_heap_size, %{size: heap_words(parse_memory), kill: true, error_logger: false, include_shared_binaries: true})

        exit({:shutdown, {:parsed, Blocks.parse(markdown, options)}})
      end)

    timer = if parse_time > 0, do: :timer.exit_after(min(parse_time, @max_milliseconds), pid, :parse_time)

    reason =
      receive do
        {:DOWN, ^ref, :process, ^pid, reason} -> reason
      end

    with {:ok, timer} <- timer, do: :timer.cancel(timer)

    case reason do
      {:shutdown, {:parsed, document}} -> {:ok, document}
      :killed when parse_memory > 0 -> {:error, %MDEx.ParseMemoryExceededError{parse_memory: parse_memory}}
      :parse_time when parse_time > 0 -> {:error, %MDEx.ParseTimeExceededError{parse_time: parse_time}}
      reason -> exit(reason)
    end
  end

  @spec heap_words(pos_integer()) :: pos_integer()
  defp heap_words(bytes) do
    {:min_heap_size, min_heap_words} = :erlang.system_info(:min_heap_size)
    bytes |> div(:erlang.system_info(:wordsize)) |> max(min_heap_words) |> min(@max_heap_words)
  end
end
