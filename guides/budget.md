# Budget

A budget is the most time and memory that parsing a document may take. A small Markdown document can need a lot of both,
so set a budget when the Markdown comes from people you don't trust:

```elixir
MDExPure.to_html(markdown, budget: [parse_time: 1_000, parse_memory: 50_000_000])
```

- `:parse_time` - the milliseconds the parse may take
- `:parse_memory` - the bytes of memory the parse may hold

There is no budget by default, and `0` or `nil` means no limit.

`MDExPure.parse_document/2`, `MDExPure.to_html/2` and `MDExPure.to_xml/2` apply the budget when they get Markdown.

## Handle the errors

A parse that goes over the budget returns an error and no partial result:

```elixir
case MDExPure.to_html(markdown, budget: [parse_time: 1_000, parse_memory: 50_000_000]) do
  {:ok, html} -> html
  {:error, %MDEx.ParseTimeExceededError{}} -> "This text takes too long to render."
  {:error, %MDEx.ParseMemoryExceededError{}} -> "This text is too complex to render."
end
```

`MDExPure.to_html!/2` and the other functions that end in `!` raise the same errors.

## Set both options

Each option covers a case the other one misses:

- With only `:parse_memory`, a slow parse that uses little memory runs until it ends.
- With only `:parse_time`, a parse can use all the memory it wants until the time is up.

A parse with a budget runs in a process of its own. When the process that called `MDExPure` is killed, such as a task
you shut down, the parse keeps running, and `:parse_time` is what stops it.

## Choose a budget

Try the largest documents you expect and leave room above what they need. For example, the CommonMark spec, 205 KB of
Markdown, takes about 60 ms and needs a `:parse_memory` of about 12 MB. Markdown made of many short blocks needs more:
50 KB of one-letter list items needs about 40 MB.

The numbers change with your machine and your version of Erlang/OTP. They are also higher than the ones `mdex_native`
needs, so don't copy its `:parse_memory`.

## What the budget doesn't cover

- A parse can go over `:parse_memory` for a moment before it is stopped, and more so with larger Markdown. Check
  `byte_size(markdown)` first and refuse what is larger than you need.
- The budget applies to each parse, so 100 parses at once can use 100 times the memory.
- Rendering, sanitizing and syntax highlighting are not limited.
- A document that is already parsed is not limited.
- On Erlang/OTP 25, long text doesn't count toward `:parse_memory`.
