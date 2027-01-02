defmodule ElixirReactStarterWeb.UserChannelTest do
  use ElixirReactStarterWeb.ChannelCase, async: true

  alias ElixirReactStarter.Accounts
  alias ElixirReactStarterWeb.UserSocket

  setup do
    user = :user |> build() |> confirmed() |> insert()
    session_token = Accounts.generate_user_session_token(user)
    token = UserSocket.sign_token(user.id, session_token)
    {:ok, socket} = connect(UserSocket, %{"token" => token})
    %{socket: socket, user: user}
  end

  test "a user can join their own user:<id> channel", %{socket: socket, user: user} do
    assert {:ok, _, _socket} =
             subscribe_and_join(socket, ElixirReactStarterWeb.UserChannel, "user:#{user.id}")
  end

  test "a user cannot join someone else's user:<id> channel", %{socket: socket} do
    other = :user |> build() |> confirmed() |> insert()

    assert {:error, %{reason: "unauthorized"}} =
             subscribe_and_join(socket, ElixirReactStarterWeb.UserChannel, "user:#{other.id}")
  end
end
