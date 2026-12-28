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
      {:mdex_native, github: "leandrocp/mdex_native", ref: "7547a7a73a1cf63e13f8a590362335ff899f0bae"},
      {:mdex_core, github: "leandrocp/mdex_core", branch: "main", override: true},
      {:ex_fuzz, "~> 0.2"}
    ]
  end
end
