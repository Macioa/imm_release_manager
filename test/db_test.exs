defmodule ImmReleaseManager.DbTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.Db

  test "nothing set returns nothing, so the env config's defaults stay" do
    assert Db.config("APP_AUTH", [], %{}) == []
  end

  test "databases sharing the global URL keep their own names" do
    env = %{"DATABASE_URL" => "ecto://u:p@shared:5433/shared_db"}
    auth = Db.config("APP_AUTH", [], env)
    assert auth[:hostname] == "shared"
    assert auth[:port] == 5433
    assert auth[:username] == "u"
    assert auth[:password] == "p"
    refute Keyword.has_key?(auth, :database)
  end

  test "a database's own host detaches it from the shared server" do
    env = %{"DATABASE_URL" => "ecto://u:p@shared/x", "APP_AUTH_DATABASE_HOST" => "auth-server"}
    assert Db.config("APP_AUTH", [], env)[:hostname] == "auth-server"
    assert Db.config("APP_EVENTS", [], env)[:hostname] == "shared"
  end

  test "most specific first: own option, own URL, global option, global URL" do
    env = %{
      "DATABASE_URL" => "ecto://gu:gp@gurl/x",
      "DATABASE_USER" => "global_user",
      "APP_AUTH_DATABASE_URL" => "ecto://ou:op@ourl/auth_db",
      "APP_AUTH_DATABASE_PASSWORD" => "own_pass"
    }

    auth = Db.config("APP_AUTH", [], env)
    assert auth[:hostname] == "ourl"
    assert auth[:username] == "ou"
    assert auth[:password] == "own_pass"
    assert auth[:database] == "auth_db"
  end

  test "the global name option is ignored; the own name is used" do
    env = %{"DATABASE_NAME" => "one_for_all", "APP_AUTH_DATABASE_NAME" => "auth_prod"}
    assert Db.config("APP_AUTH", [], env)[:database] == "auth_prod"
    refute Keyword.has_key?(Db.config("APP_EVENTS", [], env), :database)
  end

  test "pool size, ssl and ipv6 are cast; skip leaves keys to the env config" do
    env = %{"DATABASE_POOL_SIZE" => "5", "APP_AUTH_DATABASE_POOL_SIZE" => "2", "DATABASE_SSL" => "true", "DATABASE_IPV6" => "1"}
    auth = Db.config("APP_AUTH", [], env)
    assert auth[:pool_size] == 2
    assert auth[:ssl] == true
    assert auth[:socket_options] == [:inet6]
    refute Keyword.has_key?(Db.config("APP_AUTH", [skip: [:pool_size]], env), :pool_size)
  end

  test "required raises with the settings that can set it" do
    assert_raise ArgumentError, ~r/APP_AUTH_DATABASE_HOST or APP_AUTH_DATABASE_URL/, fn ->
      Db.config("APP_AUTH", [required: [:hostname]], %{})
    end
  end
end
