[
  import_deps: [:nimble_parsec],
  # test/fixtures/known_failures.exs is written by `mix mdex_pure.known_failures`, one fixture file per line.
  inputs: ["{mix,.formatter}.exs", "{config,lib}/**/*.{ex,exs}", "test/*.exs", "test/support/**/*.{ex,exs}"],
  line_length: 150
]
