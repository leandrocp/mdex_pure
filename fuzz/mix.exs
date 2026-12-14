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
      {:mdex_native, "== 0.3.7"},
      {:ex_fuzz, "~> 0.2"}
    ]
  end
end
