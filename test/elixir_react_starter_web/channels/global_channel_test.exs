defmodule ElixirReactStarterWeb.GlobalChannelTest do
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

  test "any authenticated user can join `global`", %{socket: socket} do
    assert {:ok, _, _socket} =
             subscribe_and_join(socket, ElixirReactStarterWeb.GlobalChannel, "global")
  end
end
