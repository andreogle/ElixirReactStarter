defmodule ElixirReactStarterWeb.EmailDeliveryTest do
  # Not async: lowering Email's log level is global Logger state.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import Swoosh.TestAssertions

  alias ElixirReactStarterWeb.Email

  setup do
    # The test config logs warnings and up; let Email's info line through.
    Logger.put_module_level(Email, :info)
    on_exit(fn -> Logger.delete_module_level(Email) end)
  end

  test "deliver/1 sends the email and logs the recipient redacted" do
    email = Email.confirmation_email(%{email: "person@example.com"}, "raw-token")

    log = capture_log([level: :info], fn -> assert Email.deliver(email) == :ok end)

    assert_email_sent(email)
    assert log =~ "p***@example.com"
    refute log =~ "person@example.com"
  end
end
