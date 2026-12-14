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

  # `mix fuzz` comes from ex_fuzz, a test-only dependency.
  def cli do
    [preferred_envs: [fuzz: :test]]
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
      licenses: ["MIT"],
      links: %{GitHub: @source_url, comrak: "https://crates.io/crates/comrak"},
      files: ~w[lib priv mix.exs README.md LICENSE.md]
    ]
  end

  defp deps do
    [
      {:nimble_parsec, "~> 1.0"},
      # The reference implementation every test compares against: comrak 1.4.0.
      {:mdex_native, "== 0.3.7", only: [:dev, :test]},
      {:stream_data, "~> 1.0", only: :test}
    ] ++ fuzz_deps()
  end

  # ex_fuzz needs Elixir 1.16, so on Elixir 1.15 test/fuzz_test.exs is skipped.
  defp fuzz_deps do
    if Version.match?(System.version(), ">= 1.16.0"), do: [{:ex_fuzz, "~> 0.2", only: :test}], else: []
  end
end
