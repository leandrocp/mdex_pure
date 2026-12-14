defmodule MDExPureLaws.MixProject do
  use Mix.Project

  def project do
    [
      app: :mdex_pure_laws,
      version: "0.0.0",
      elixir: "~> 1.18",
      deps: deps()
    ]
  end

  defp deps do
    [
      {:mdex_pure, path: ".."},
      {:lynx, "~> 0.3.1"}
    ]
  end
end
