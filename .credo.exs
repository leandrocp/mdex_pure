# Credo runs in strict mode, so `mix credo` locally reports exactly what CI
# reports. The settings below are the ones this repository pins on purpose;
# everything else is Credo's own default.
%{
  configs: [
    %{
      name: "default",
      strict: true,
      files: %{
        included: ["lib/", "src/", "test/", "config/", "mix.exs"],
        excluded: [~r"/_build/", ~r"/deps/", ~r"/node_modules/"]
      },
      checks: %{
        extra: [
          # Credo's strict default, or `line_length` from .formatter.exs where
          # that is larger, so the formatter and the linter cannot disagree about
          # a line the formatter itself produced.
          {Credo.Check.Readability.MaxLineLength, max_length: 150}
        ],
        disabled: [
          # TODO and FIXME notes are tracked in the issue tracker. Failing a
          # build on one only encourages deleting the note.
          {Credo.Check.Design.TagTODO, []},
          {Credo.Check.Design.TagFIXME, []},
          {Credo.Check.Refactor.CyclomaticComplexity, []},
          {Credo.Check.Refactor.Nesting, []},
          {Credo.Check.Warning.StructFieldAmount, []}
        ]
      }
    }
  ]
}
