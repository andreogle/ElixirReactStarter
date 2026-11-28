defmodule ElixirReactStarterWeb.LocalPath do
  @moduledoc """
  The one place that decides whether a user-controlled value is safe to
  redirect to. Every redirect whose target comes from the request (the
  `Referer` header, a stored return-to path) goes through here, so the
  open-redirect defence has a single implementation.

  A target is local when it starts with `/` but not `//` (a
  protocol-relative URL such as `//evil.com/x` names another host), and it
  holds none of the characters a browser strips or treats as a separator
  (`\\`, tab, newline).
  """

  import Plug.Conn, only: [get_req_header: 2]

  @doc """
  True when `path` is a same-origin path that is safe to redirect to.

      iex> ElixirReactStarterWeb.LocalPath.local?("/settings?tab=email")
      true

      iex> ElixirReactStarterWeb.LocalPath.local?("//evil.com/settings")
      false

      iex> ElixirReactStarterWeb.LocalPath.local?("https://evil.com")
      false
  """
  @spec local?(term()) :: boolean()
  def local?("//" <> _), do: false
  def local?("/" <> _ = path), do: not String.contains?(path, ["\\", "/%09", "/\t", "\n", "\r"])
  def local?(_), do: false

  @doc """
  The path of the request's `Referer` header when it is local, otherwise
  `nil`. Only the path is kept: the host of the referer is ignored, so
  the redirect always stays on this origin.
  """
  @spec referer(Plug.Conn.t()) :: String.t() | nil
  def referer(conn) do
    with [referer | _] <- get_req_header(conn, "referer"),
         %URI{path: path} <- URI.parse(referer),
         true <- local?(path) do
      path
    else
      _ -> nil
    end
  end
end
