defmodule ElixirReactStarterWeb.UserJSON do
  @moduledoc """
  Wire shape of a user, as the frontend sees it (`CurrentUser` in
  `assets/js/types.ts`). Only the fields a page needs: never the password
  hash or token data.
  """

  alias ElixirReactStarter.Accounts.User

  @doc "The user as a JSON-ready map."
  @spec data(User.t()) :: %{id: String.t(), email: String.t(), locale: String.t()}
  def data(%User{} = user) do
    %{id: user.id, email: user.email, locale: user.locale}
  end
end
