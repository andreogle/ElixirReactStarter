defmodule ElixirReactStarterWeb.LocalPathTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias ElixirReactStarterWeb.LocalPath

  doctest LocalPath

  describe "local?/1" do
    test "accepts same-origin paths" do
      for path <- ["/", "/settings", "/a/b?c=d#e"] do
        assert LocalPath.local?(path), path
      end
    end

    test "rejects anything that can leave the origin" do
      for target <- [
            nil,
            "",
            "settings",
            "https://evil.com",
            "//evil.com",
            "/\\evil.com",
            "/%09/evil.com",
            "/\t/evil.com",
            "/a\nb",
            "/a\rb"
          ] do
        refute LocalPath.local?(target), inspect(target)
      end
    end
  end

  describe "referer/1" do
    defp with_referer(referer), do: conn(:get, "/") |> put_req_header("referer", referer)

    test "returns the path of a referer, dropping its host and query" do
      assert LocalPath.referer(with_referer("https://other.example/login?x=1")) == "/login"
    end

    test "returns nil without a referer" do
      assert LocalPath.referer(conn(:get, "/")) == nil
    end

    test "returns nil for a referer without a local path" do
      assert LocalPath.referer(with_referer("mailto:nobody@example.com")) == nil
      assert LocalPath.referer(with_referer("https://example.com//evil.com/x")) == nil
    end
  end
end
