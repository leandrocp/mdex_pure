defmodule MDExPure.SpecTest do
  # mdex_pure renders every example comrak runs to the HTML comrak expects, and writes its document as mdex_native writes CommonMark.
  use ExUnit.Case, async: true

  alias MDExPure.Test.Fixtures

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
          {:ok, document} = MDExNative.Comrak.parse_document(example.markdown, options) do
        assert {example.number, MDExPure.document_to_commonmark(Fixtures.to_pure(document), options)} ==
                 {example.number, MDExNative.Comrak.document_to_commonmark(document, options)}
      end
    end
  end
end
