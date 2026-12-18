defmodule MDExPure.ReferenceTest do
  # Checks the fixtures and the flag table in MDExPure.Test.Fixtures against the
  # reference: mdex_native renders every example to the HTML comrak expects,
  # except the ones marked `expect: :reference`, which it must render differently.
  use ExUnit.Case, async: true

  alias MDExPure.Test.Fixtures
  alias MDExPure.Test.Reference

  @no_known_failures %{html: %{}}

  test "comrak runs 2,281 examples" do
    examples = Fixtures.examples()

    assert length(examples) == 2285
    assert Enum.count(examples, & &1.disabled) == 4
  end

  for file <- Fixtures.files() do
    @fixture file
    test "mdex_native renders #{file}" do
      Fixtures.check(@fixture, :html, @no_known_failures, fn example, options ->
        html = Reference.trim_line_ending(Fixtures.html(example, Fixtures.reference_html(example, options)))
        expected = Reference.trim_line_ending(example.html)

        case example.expect do
          :file -> {html, expected}
          :reference -> {html != expected, true}
        end
      end)
    end
  end
end
