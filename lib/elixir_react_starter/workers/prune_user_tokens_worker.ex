defmodule ElixirReactStarter.Workers.PruneUserTokensWorker do
  @moduledoc """
  Scheduled cleanup for expired `user_tokens` rows.

  Expiry is enforced at query time in `ElixirReactStarter.Accounts.UserToken`,
  so expired rows are never accepted — this worker reclaims their storage on
  an hourly cron (`Oban.Plugins.Cron` in `config/config.exs`).
  """

  use Oban.Worker, queue: :default, max_attempts: 3

  require Logger

  alias ElixirReactStarter.Accounts

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    case Accounts.delete_expired_tokens() do
      0 ->
        :ok

      count ->
        Logger.info("Pruned #{count} expired user token(s)")
        :ok
    end
  end
end
