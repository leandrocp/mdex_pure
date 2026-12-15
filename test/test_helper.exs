# test/unicode_test.exs has a test of every code point, which takes 30 seconds.
ExUnit.start(exclude: [:exhaustive])
MDExPure.Test.Reference.start()
