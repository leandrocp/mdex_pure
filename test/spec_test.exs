defmodule MDExPure.SpecTest do
  # mdex_pure renders every example comrak runs to the HTML comrak expects.
  use ExUnit.Case, async: true

  alias MDExPure.Test.Fixtures

  @known_failures Fixtures.known_failures()

  for file <- Fixtures.files() do
    @fixture file
    test file do
      Fixtures.check(@fixture, :html, @known_failures, &Fixtures.html_result/2)
    end
  end
end
