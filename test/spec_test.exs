defmodule MDExPure.SpecTest do
  use ExUnit.Case, async: true

  alias MDExPure.Test.Fixtures
  alias MDExPure.Test.Reference

  @known_failures Fixtures.known_failures()

  for file <- Fixtures.files() do
    @fixture file
    test file do
      Fixtures.check(@fixture, :html, @known_failures, &Fixtures.html_result/2)
    end
  end

  for file <- Fixtures.files() do
    @fixture file
    test "#{file} written as CommonMark" do
      for example <- Fixtures.examples(@fixture),
          extra <- [[], [render: [width: 20, list_style: :star, ol_width: 4, prefer_fenced: true]]],
          options = example.flags |> Fixtures.options() |> Keyword.update(:extension, [], &Keyword.delete(&1, :disabled)),
          options = Keyword.merge(options, extra, fn _group, ours, theirs -> Keyword.merge(ours, theirs) end),
          {:ok, document} = Reference.parse_document(example.markdown, options) do
        assert {example.number, MDExPure.to_markdown(document, options)} ==
                 {example.number, Reference.to_markdown(document, options)}
      end
    end
  end
end
