defmodule MDExPureReference.MixProject do
  use Mix.Project

  def project do
    [
      app: :mdex_pure_reference,
      version: "0.0.0",
      elixir: "~> 1.16",
      elixirc_paths: [Path.expand("../test/support", __DIR__)],
      test_paths: [Path.expand("../test", __DIR__)],
      test_ignore_filters: [~r"/test/fixtures/"],
      deps: deps()
    ]
  end

  def cli do
    [preferred_envs: [test: :test]]
  end

  defp deps do
    [
      {:mdex_pure, path: ".."},
      {:mdex_native, github: "leandrocp/mdex_native", ref: "6394bbf0fc3e1824e31a626bbebaf14ea6c9579f"},
      {:mdex_core, github: "leandrocp/mdex_core", branch: "main", override: true},
      {:lumis, "~> 0.10"},
      {:makeup, "~> 1.2"},
      {:makeup_elixir, "~> 1.0", only: :test},
      {:lumis_wasm_elixir, "~> 0.26", only: :test},
      {:stream_data, "~> 1.0", only: :test}
    ]
  end
end
