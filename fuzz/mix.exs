defmodule MDExPureFuzz.MixProject do
  use Mix.Project

  def project do
    [
      app: :mdex_pure_fuzz,
      version: "0.0.0",
      elixir: "~> 1.16",
      elixirc_paths: [Path.expand("../test/support", __DIR__)],
      deps: deps()
    ]
  end

  def cli do
    [preferred_envs: [fuzz: :test]]
  end

  defp deps do
    [
      {:mdex_pure, path: ".."},
      {:mdex_native, github: "leandrocp/mdex_native", ref: "6394bbf0fc3e1824e31a626bbebaf14ea6c9579f"},
      {:mdex_core, github: "leandrocp/mdex_core", branch: "main", override: true},
      {:ex_fuzz, "~> 0.2"}
    ]
  end
end
