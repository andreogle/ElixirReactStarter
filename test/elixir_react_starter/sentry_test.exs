defmodule ElixirReactStarter.SentryTest do
  use ExUnit.Case, async: true

  alias ElixirReactStarter.Sentry, as: SentryGlue

  describe "before_send/1" do
    test "keeps only the id from the user context" do
      event =
        build_event(
          user: %{id: 42, email: "jane@example.com", username: "Jane", ip_address: "192.0.2.1"}
        )

      assert %Sentry.Event{user: user} = SentryGlue.before_send(event)
      assert user == %{id: 42}
    end

    test "keeps only the id with string keys too" do
      event =
        build_event(
          user: %{"id" => 42, "email" => "jane@example.com", "ip_address" => "192.0.2.1"}
        )

      assert %Sentry.Event{user: user} = SentryGlue.before_send(event)
      assert user == %{"id" => 42}
    end

    test "passes through an event with no user context unchanged" do
      event = build_event(user: nil)

      assert SentryGlue.before_send(event) == event
    end

    test "keeps the request location but drops request data and IP addresses" do
      event =
        build_event(
          request: %Sentry.Interfaces.Request{
            method: "POST",
            url: "https://user:password@example.com/login?email=jane@example.com#secret",
            query_string: "email=jane@example.com",
            data: %{"name" => "Jane"},
            cookies: %{"session" => "secret"},
            headers: %{"x-forwarded-for" => "192.0.2.1"},
            env: %{"REMOTE_ADDR" => "192.0.2.1"}
          }
        )

      assert SentryGlue.before_send(event).request == %Sentry.Interfaces.Request{
               method: "POST",
               url: "https://example.com/login"
             }
    end

    test "preserves errors outside a request" do
      event = build_event(request: nil, user: nil)
      assert SentryGlue.before_send(event) == event
    end
  end

  # Sentry.Event enforces :event_id and :timestamp; the values are
  # irrelevant to before_send, so any placeholders do.
  defp build_event(fields) do
    struct!(Sentry.Event, [event_id: "test-event", timestamp: "1970-01-01T00:00:00Z"] ++ fields)
  end

  describe "scrub_params/1" do
    test "removes sensitive fields from nested maps and lists" do
      conn = %Plug.Conn{
        params: %{
          "account" => %{"email" => "test@example.com", "locale" => "en"},
          "entries" => [
            %{"token" => "secret-token", "id" => 1},
            %{"nested" => %{"new_email" => "other@example.com", "code" => "123456"}},
            "unchanged",
            nil
          ]
        }
      }

      assert SentryGlue.scrub_params(conn) == %{
               "account" => %{"locale" => "en"},
               "entries" => [%{"id" => 1}, %{"nested" => %{}}, "unchanged", nil]
             }
    end

    test "drops PII/secret params while keeping benign ones" do
      conn = %Plug.Conn{
        params: %{
          "email" => "jane@example.com",
          "new_email" => "jane2@example.com",
          "password" => "hunter2",
          "current_password" => "hunter1",
          "token" => "abc",
          "code" => "123456",
          "secret" => "shh",
          "name" => "Jane"
        }
      }

      scrubbed = SentryGlue.scrub_params(conn)

      for key <- ~w(email new_email password current_password token code secret) do
        refute Map.has_key?(scrubbed, key), "expected #{key} to be scrubbed"
      end

      assert scrubbed["name"] == "Jane"
    end
  end

  describe "attach_telemetry/0 and handle_deferred_prop_rescue/4" do
    test "attach_telemetry/0 is idempotent" do
      assert SentryGlue.attach_telemetry() == :ok
      assert SentryGlue.attach_telemetry() == :ok
    end

    test "handles :error, Erlang error, :exit, and :throw deferred-prop rescues" do
      for {kind, reason} <- [
            {:error, RuntimeError.exception("boom")},
            {:error, :badarg},
            {:exit, :timeout},
            {:throw, :abort}
          ] do
        assert SentryGlue.handle_deferred_prop_rescue(
                 [:inertia, :deferred_prop, :rescue],
                 %{},
                 %{prop: "stats", kind: kind, reason: reason, stacktrace: []},
                 nil
               ) == :ok
      end
    end
  end
end
