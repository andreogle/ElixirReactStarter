defmodule ElixirReactStarter.Locale do
  @moduledoc """
  The locales the app speaks. Reads `:supported_locales` and
  `:default_locale` from the application config — the only module that
  does, so every other module asks here instead of keeping its own copy.

  Adding a locale: append it to `:supported_locales` in `config/config.exs`,
  add `priv/gettext/<locale>/` and `assets/js/i18n/locales/<locale>.ts`, then
  run `mix i18n.check`.
  """

  @supported Application.compile_env(:elixir_react_starter, :supported_locales, ["en"])
  @default Application.compile_env(:elixir_react_starter, :default_locale, "en")

  @doc "Every supported locale code."
  @spec supported() :: [String.t(), ...]
  def supported, do: @supported

  @doc "The locale used when nothing else decides."
  @spec default() :: String.t()
  def default, do: @default

  @doc "Guard: true when `locale` is a supported locale code."
  defguard is_supported(locale) when locale in @supported
end
