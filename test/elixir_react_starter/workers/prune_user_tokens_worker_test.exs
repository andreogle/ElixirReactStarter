defmodule ElixirReactStarter.Workers.PruneUserTokensWorkerTest do
  use ElixirReactStarter.DataCase, async: true
  use Oban.Testing, repo: ElixirReactStarter.Repo

  import Ecto.Query
  import ElixirReactStarter.Factory

  alias ElixirReactStarter.Accounts
  alias ElixirReactStarter.Accounts.UserToken
  alias ElixirReactStarter.Repo
  alias ElixirReactStarter.Workers.PruneUserTokensWorker

  @moduletag :capture_log

  test "succeeds when no tokens are expired" do
    assert :ok = perform_job(PruneUserTokensWorker, %{})
  end

  test "prunes expired tokens and leaves active ones untouched" do
    user = :user |> build() |> confirmed() |> insert()
    active_token = Accounts.generate_user_session_token(user)
    expired_token = Accounts.generate_user_link_token(user, "email_confirmation")

    old_time = DateTime.add(DateTime.utc_now(), -2, :hour)

    Repo.update_all(
      from(t in UserToken, where: t.token == ^:crypto.hash(:sha3_256, expired_token)),
      set: [inserted_at: old_time]
    )

    assert :ok = perform_job(PruneUserTokensWorker, %{})
    assert Accounts.get_user_by_session_token(active_token).id == user.id
    assert Repo.aggregate(UserToken, :count) == 1
  end
end
