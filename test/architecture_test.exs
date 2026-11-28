defmodule ElixirReactStarter.ArchitectureTest do
  @moduledoc """
  Machine-checked architecture rules. Each test pins one boundary from
  `docs/architecture.md` so a later change can't quietly reintroduce what a
  refactor removed. The checks walk the source AST (comments and docs never
  count), and every exception is listed by path with its reason.
  """

  use ExUnit.Case, async: true

  @domain_files "lib/elixir_react_starter/**/*.ex"
  @web_files "lib/elixir_react_starter_web/**/*.ex"

  test "the domain layer never depends on the web layer" do
    # application.ex is the composition root: it starts the Endpoint.
    # Gettext is the translation backend that changeset messages use.
    offenders =
      for path <- files(@domain_files, except: ["lib/elixir_react_starter/application.ex"]),
          [:ElixirReactStarterWeb | rest] <- aliases(path),
          rest != [:Gettext],
          uniq: true,
          do: "#{path}: #{inspect(Module.concat([ElixirReactStarterWeb | rest]))}"

    assert offenders == [],
           "domain modules reference the web layer:\n" <> Enum.join(offenders, "\n")
  end

  test "web modules reach the database only through contexts" do
    # The readiness probe checks the pool itself, below any context.
    offenders =
      for path <-
            files(@web_files,
              except: ["lib/elixir_react_starter_web/controllers/health_controller.ex"]
            ),
          segments <- aliases(path),
          match?([:Repo], segments) or match?([:ElixirReactStarter, :Repo], segments),
          uniq: true,
          do: path

    assert offenders == [], "web modules use Repo directly:\n" <> Enum.join(offenders, "\n")
  end

  test "only LocalPath reads the Referer header" do
    offenders =
      for path <- files(@web_files, except: ["lib/elixir_react_starter_web/local_path.ex"]),
          "referer" in strings(path),
          do: path

    assert offenders == [],
           "validate redirect targets with ElixirReactStarterWeb.LocalPath:\n" <>
             Enum.join(offenders, "\n")
  end

  test "only ElixirReactStarter.Locale reads the locale config" do
    # i18n.check is a build-time Mix task; it reads config before the app compiles.
    offenders =
      for path <-
            files("lib/**/*.ex",
              except: ["lib/elixir_react_starter/locale.ex", "lib/mix/tasks/i18n_check.ex"]
            ),
          atom <- atoms(path),
          atom in [:supported_locales, :default_locale],
          uniq: true,
          do: path

    assert offenders == [],
           "ask ElixirReactStarter.Locale instead:\n" <> Enum.join(offenders, "\n")
  end

  test "wire shapes live in *_json.ex view modules, not ad-hoc serializers" do
    offenders =
      for path <- files(@web_files, except: []),
          name <-
            definitions(path) ++ Enum.map(aliases(path), &(&1 |> List.last() |> Atom.to_string())),
          String.starts_with?(name, "serialize") or
            String.ends_with?(name, ["Serializer", "Props"]),
          uniq: true,
          do: "#{path}: #{name}"

    assert offenders == [], "use a *_json.ex module's data/1:\n" <> Enum.join(offenders, "\n")
  end

  test "only Email.deliver/1 talks to the mailer" do
    offenders =
      for path <-
            files("lib/**/*.ex",
              except: [
                "lib/elixir_react_starter_web/email.ex",
                "lib/elixir_react_starter/mailer.ex"
              ]
            ),
          segments <- aliases(path),
          segments in [[:Mailer], [:ElixirReactStarter, :Mailer]],
          uniq: true,
          do: path

    assert offenders == [],
           "send mail with ElixirReactStarterWeb.Email.deliver/1:\n" <> Enum.join(offenders, "\n")
  end

  # ---------------------------------------------------------------------------
  # AST helpers
  # ---------------------------------------------------------------------------
  # A glob that matches nothing would make every rule pass vacuously.
  defp files(glob, except: excluded) do
    matched = Path.wildcard(glob)
    assert matched != [], "#{glob} matched no files; run from the project root"
    matched -- excluded
  end

  defp ast(path), do: path |> File.read!() |> Code.string_to_quoted!(file: path)

  # Every alias written in the file (`Foo.Bar` → `[:Foo, :Bar]`).
  defp aliases(path) do
    collect(path, fn
      {:__aliases__, _, segments} -> {:ok, segments}
      _node -> :skip
    end)
  end

  # Names of every function defined in the file.
  defp definitions(path) do
    collect(path, fn
      {kind, _, [{:when, _, [{name, _, _} | _]} | _]}
      when kind in [:def, :defp] and is_atom(name) ->
        {:ok, Atom.to_string(name)}

      {kind, _, [{name, _, _} | _]} when kind in [:def, :defp] and is_atom(name) ->
        {:ok, Atom.to_string(name)}

      _node ->
        :skip
    end)
  end

  # Every atom literal in the file.
  defp atoms(path) do
    collect(path, fn
      atom when is_atom(atom) -> {:ok, atom}
      _node -> :skip
    end)
  end

  # Every string literal in the file.
  defp strings(path) do
    collect(path, fn
      string when is_binary(string) -> {:ok, string}
      _node -> :skip
    end)
  end

  defp collect(path, picker) do
    {_ast, found} =
      Macro.prewalk(ast(path), [], fn node, acc ->
        case picker.(node) do
          {:ok, value} -> {node, [value | acc]}
          :skip -> {node, acc}
        end
      end)

    found
  end
end
