defmodule MDExPure.MixProject do
  use Mix.Project

  @source_url "https://github.com/leandrocp/mdex_pure"
  @version "0.1.5"

  def project do
    [
      app: :mdex_pure,
      version: @version,
      elixir: "~> 1.16",
      elixirc_paths: elixirc_paths(Mix.env()),
      test_ignore_filters: ["test/fixtures/known_failures.exs"],
      start_permanent: Mix.env() == :prod,
      package: package(),
      deps: deps(),
      aliases: aliases(),
      name: "MDExPure",
      homepage_url: @source_url,
      description: "Markdown parser in pure Elixir"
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
      links: %{GitHub: @source_url, Site: "https://mdelixir.dev"},
      files: ~w[lib/mdex_pure.ex lib/mdex_pure guides priv mix.exs docs.exs README.md CHANGELOG.md MISSING.md CONTRIBUTING.md LICENSE.md NOTICE]
    ]
  end

  defp mdex_core_dep do
    if path = System.get_env("MDEX_CORE_PATH") do
      {:mdex_core, path: path}
    else
      {:mdex_core, github: "leandrocp/mdex_core", branch: "light-dark-fallback"}
    end
  end

  defp lumis_deps do
    if path = System.get_env("LUMIS_PATH") do
      [{:lumis, path: path, optional: true}, {:rustler, "~> 0.38", optional: true}]
    else
      [
        {:lumis, github: "leandrocp/lumis", branch: "main", subdir: "packages/elixir/lumis", optional: true},
        {:lumis_queries, "~> 0.26", optional: true},
        {:rustler, "~> 0.38", optional: true}
      ]
    end
  end

  defp deps do
    lumis_deps() ++
      [
        mdex_core_dep(),
        {:nimble_options, "~> 1.0"},
        {:nimble_parsec, "~> 1.0"},
        {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
        {:makeup, "~> 1.2", optional: true},
        {:makeup_elixir, "~> 1.0", only: :test},
        {:lumis_wasm_elixir, "~> 0.26", only: :test},
        {:stream_data, "~> 1.0", only: :test}
      ]
  end

  @spec aliases() :: [docs: ([String.t()] -> :ok)]
  defp aliases do
    [
      docs: &build_docs/1
    ]
  end

  @spec build_docs([String.t()]) :: :ok
  defp build_docs(_) do
    Mix.Task.run("compile")
    ex_doc = Path.join(Mix.path_for(:escripts), "ex_doc")

    if not File.exists?(ex_doc) do
      raise "cannot build docs because the ex_doc escript is not installed, " <>
              "make sure to run `mix escript.install hex ex_doc` before"
    end

    args = ["MDExPure", @version, Mix.Project.compile_path()]

    opts =
      ~w[--main MDExPure --source-ref v#{@version} --source-url #{@source_url} --config docs.exs --paths #{Mix.Project.build_path()}/lib/*/ebin]

    case System.cmd(ex_doc, args ++ opts, into: IO.stream()) do
      {_, 0} -> :ok
      {_, status} -> Mix.raise("ex_doc failed with exit status #{status}")
    end
  end
end
