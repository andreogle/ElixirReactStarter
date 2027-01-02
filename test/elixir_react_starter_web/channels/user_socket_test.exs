defmodule ElixirReactStarterWeb.UserSocketTest do
  use ElixirReactStarterWeb.ChannelCase, async: true

  alias ElixirReactStarter.Accounts
  alias ElixirReactStarterWeb.Endpoint
  alias ElixirReactStarterWeb.UserSocket

  describe "connect/3" do
    test "accepts a valid token for an active session and assigns user_id" do
      user = :user |> build() |> confirmed() |> insert()
      session_token = Accounts.generate_user_session_token(user)
      token = UserSocket.sign_token(user.id, session_token)

      assert {:ok, socket} = connect(UserSocket, %{"token" => token})
      assert socket.assigns.user_id == user.id
    end

    test "rejects a token whose session has been revoked" do
      user = :user |> build() |> confirmed() |> insert()
      session_token = Accounts.generate_user_session_token(user)
      token = UserSocket.sign_token(user.id, session_token)
      :ok = Accounts.delete_user_session_token(session_token)

      assert :error = connect(UserSocket, %{"token" => token})
    end

    test "rejects a missing token" do
      assert :error = connect(UserSocket, %{})
    end

    test "rejects a malformed token" do
      assert :error = connect(UserSocket, %{"token" => "not-a-real-token"})
    end

    test "rejects a token signed with the wrong salt" do
      user = :user |> build() |> confirmed() |> insert()
      session_token = Accounts.generate_user_session_token(user)
      hash = Accounts.hash_session_token(session_token)
      bad = Phoenix.Token.sign(Endpoint, "different salt", {user.id, hash})

      assert :error = connect(UserSocket, %{"token" => bad})
    end
  end

  describe "id/1 and disconnect/1" do
    test "returns a deterministic per-user topic and broadcasts disconnect to it" do
      user = :user |> build() |> confirmed() |> insert()
      session_token = Accounts.generate_user_session_token(user)
      token = UserSocket.sign_token(user.id, session_token)
      {:ok, socket} = connect(UserSocket, %{"token" => token})

      topic = UserSocket.id(socket)
      assert topic == "user_socket:#{user.id}"

      :ok = Endpoint.subscribe(topic)
      assert :ok = UserSocket.disconnect(user.id)
      assert_receive %Phoenix.Socket.Broadcast{topic: ^topic, event: "disconnect", payload: %{}}
    end
  end
end
