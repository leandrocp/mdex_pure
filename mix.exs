defmodule MDExPure.MixProject do
  use Mix.Project

  @source_url "https://github.com/leandrocp/mdex_pure"
  @version "0.1.0-dev"

  def project do
    [
      app: :mdex_pure,
      version: @version,
      elixir: "~> 1.15",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      package: package(),
      deps: deps(),
      name: "MDExPure",
      homepage_url: @source_url,
      description: "Markdown Elixir Pure: a port of comrak to Elixir, without NIFs"
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp package do
    [
      maintainers: ["Leandro Pereira"],
      licenses: ["Apache-2.0"],
      links: %{GitHub: @source_url, Site: "https://mdelixir.dev", comrak: "https://crates.io/crates/comrak"},
      files: ~w[lib/mdex_pure.ex lib/mdex_pure priv mix.exs README.md LICENSE.md]
    ]
  end

  defp mdex_core_dep do
    if path = System.get_env("MDEX_CORE_PATH") do
      {:mdex_core, path: path}
    else
      {:mdex_core, github: "leandrocp/mdex_core"}
    end
  end

  defp deps do
    [
      mdex_core_dep(),
      {:nimble_options, "~> 1.0"},
      {:nimble_parsec, "~> 1.0"},
      {:stream_data, "~> 1.0", only: :test}
    ]
  end
end
