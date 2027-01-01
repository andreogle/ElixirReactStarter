defmodule ElixirReactStarter.Sentry do
  @moduledoc """
  Limits structured user and request data sent to Sentry.

  Two hooks:

    * `before_send/1` — keeps only the user's ID and the request method/URL
      without its query string. Drops bodies, cookies, headers and IPs.
    * `scrub_params/1` — a `Sentry.PlugContext` body scrubber. It extends
      the SDK default (which masks `password`/`secret`/…) to also drop the
      email/token/code params recursively, including nested maps and lists.

  Wired in `config/config.exs` (`before_send`) and on the endpoint's
  `Sentry.PlugContext` plug (`scrub_params`).
  """

  # Request params that can carry PII or secrets and must never reach Sentry.
  # Kept as strings because `Sentry.PlugContext.default_body_scrubber/1`
  # returns a string-keyed map of the parsed body.
  @pii_params ~w(email new_email current_password password password_confirmation token code secret)

  @doc """
  Keeps user IDs and request locations while limiting personal data.
  """
  def before_send(%Sentry.Event{} = event) do
    user = if is_map(event.user), do: Map.take(event.user, [:id, "id"]), else: event.user
    %{event | user: user, request: scrub_request(event.request)}
  end

  defp scrub_request(nil), do: nil

  defp scrub_request(request) do
    url =
      if request.url do
        request.url
        |> URI.parse()
        |> Map.merge(%{query: nil, fragment: nil, userinfo: nil})
        |> URI.to_string()
      end

    %Sentry.Interfaces.Request{method: request.method, url: url}
  end

  @doc """
  `Sentry.PlugContext` body scrubber. Runs the SDK default scrubber, then
  drops the project's additional PII/secret params.
  """
  def scrub_params(conn) do
    conn
    |> Sentry.PlugContext.default_body_scrubber()
    |> scrub_content()
  end

  @deferred_rescue_handler_id "elixir-react-starter-inertia-deferred-rescue"

  @doc """
  Attaches telemetry handlers that forward rescued background/partial errors
  to Sentry, such as `inertia_defer(..., on_error: :ignore)` failures.
  """
  def attach_telemetry do
    case :telemetry.attach(
           @deferred_rescue_handler_id,
           [:inertia, :deferred_prop, :rescue],
           &__MODULE__.handle_deferred_prop_rescue/4,
           nil
         ) do
      :ok -> :ok
      {:error, :already_exists} -> :ok
    end
  end

  @doc """
  Reports a rescued Inertia deferred-prop failure to Sentry.
  """
  def handle_deferred_prop_rescue(_event, _measurements, metadata, _config) do
    prop = Map.get(metadata, :prop)
    kind = Map.get(metadata, :kind, :error)
    reason = Map.get(metadata, :reason)
    stacktrace = Map.get(metadata, :stacktrace, [])

    _ =
      case kind do
        :error ->
          reason = Exception.normalize(:error, reason, stacktrace)
          Sentry.capture_exception(reason, stacktrace: stacktrace, extra: %{prop: prop})

        other ->
          Sentry.capture_message(
            "Inertia rescued deferred prop #{inspect(prop)} (#{other}): #{inspect(reason)}",
            extra: %{prop: prop, kind: other}
          )
      end

    :ok
  end

  defp scrub_content(params) when is_map(params) do
    params
    |> Map.drop(@pii_params)
    |> Map.new(fn {key, value} -> {key, scrub_content(value)} end)
  end

  defp scrub_content(params) when is_list(params), do: Enum.map(params, &scrub_content/1)
  defp scrub_content(value), do: value
end
