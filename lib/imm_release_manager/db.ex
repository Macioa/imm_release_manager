defmodule ImmReleaseManager.Db do
  @moduledoc """
  A database's connection options, read from the environment, so the same release runs a
  database on a shared server or on its own server with only env changes.

  Every option has a global setting, `DATABASE_<OPTION>`, overridden by the database's own,
  `<NAME>_DATABASE_<OPTION>`. Most specific first: the database's own option, its own URL,
  the global option, the global URL. The database name is never taken from a global
  setting, so databases on one server stay separate databases.

      config :my_app_auth_db, MyApp.AuthRepo, ImmReleaseManager.Db.config("MY_APP_AUTH")

  `SSL_CA` trusts a CA for the server certificate (managed databases sign with their own):
  a PEM file path or the PEM text itself, so a secrets store can hold it. It turns SSL on
  with certificate checks, unless `SSL` is false.

  `SSL_VERIFY_HOST=false` keeps the CA check and skips the host name (Postgres's `verify-ca`),
  for a server whose certificate does not name its address, such as Cloud SQL's. It is read only
  with an `SSL_CA`: without one, any public certificate would pass.
  """

  # Option suffix => repo key
  @options [
    hostname: "HOST",
    port: "PORT",
    username: "USER",
    password: "PASSWORD",
    database: "NAME",
    pool_size: "POOL_SIZE",
    ssl: "SSL",
    socket_options: "IPV6"
  ]

  # Global settings never choose the database: one shared name would merge databases
  @own_only [:database]

  @doc """
  The repo options found in `env` for the database `prefix` (`"MY_APP_AUTH"` reads
  `MY_APP_AUTH_DATABASE_*`). Only options that are set are returned, so the env config's
  defaults stay for the rest.

  Options: `skip:` repo keys to leave to the env config (the test sandbox's pool size),
  `required:` repo keys that must be resolved, raising with the settings that can set them.
  """
  def config(prefix, opts \\ [], env \\ System.get_env()) do
    skip = Keyword.get(opts, :skip, [])

    resolved =
      [global_url(env), global_options(env), own_url(prefix, env), own_options(prefix, env)]
      |> Enum.reduce([], &Keyword.merge(&2, &1))
      |> Keyword.drop(skip)
      |> with_ca(ca(prefix, env), verify_host?(prefix, env))

    Enum.each(Keyword.get(opts, :required, []), &require!(resolved, &1, prefix))
    resolved
  end

  @doc "The env var a database's option is read from; `\"\"` names the global one."
  def var(prefix, suffix), do: prefixed(prefix) <> "DATABASE_" <> suffix

  defp prefixed(""), do: ""
  defp prefixed(prefix), do: prefix <> "_"

  defp global_url(env), do: env |> url("") |> Keyword.drop(@own_only)
  defp global_options(env), do: env |> options("") |> Keyword.drop(@own_only)
  defp own_url(prefix, env), do: url(env, prefix)
  defp own_options(prefix, env), do: options(env, prefix)

  # The database's own setting wins over the shared one
  defp own_or_shared(prefix, env, suffix),
    do: present(env[var(prefix, suffix)]) || present(env[var("", suffix)])

  defp ca(prefix, env), do: own_or_shared(prefix, env, "SSL_CA")

  defp verify_host?(prefix, env),
    do: prefix |> own_or_shared(env, "SSL_VERIFY_HOST") |> Kernel.||("true") |> truthy?()

  defp with_ca(resolved, nil, _verify_host?), do: resolved

  defp with_ca(resolved, ca, verify_host?) do
    case resolved[:ssl] do
      false -> resolved
      _on_or_unset -> Keyword.put(resolved, :ssl, [verify: :verify_peer] ++ ca_option(ca) ++ host_option(verify_host?))
    end
  end

  defp host_option(true), do: []
  defp host_option(false), do: [server_name_indication: :disable]

  defp ca_option("-----BEGIN" <> _ = pem),
    do: [cacerts: for({:Certificate, der, _} <- :public_key.pem_decode(pem), do: der)]

  defp ca_option(path), do: [cacertfile: path]

  defp options(env, prefix),
    do: Enum.flat_map(@options, fn {key, suffix} -> option(key, present(env[var(prefix, suffix)])) end)

  defp option(_key, nil), do: []
  defp option(key, value), do: [{key, cast(key, value)}]

  defp url(env, prefix) do
    case present(env[var(prefix, "URL")]) do
      nil -> []
      value -> parse_url(value)
    end
  end

  # ecto://user:pass@host:port/database?ssl=true, as Ecto reads it, split into options so
  # more specific settings can override any part of it
  defp parse_url(value) do
    %URI{userinfo: userinfo, host: host, port: port, path: path, query: query} = URI.parse(value)
    {user, pass} = credentials(userinfo)
    params = URI.decode_query(query || "")

    [
      hostname: present(host),
      port: port,
      username: user,
      password: pass,
      database: present(path && String.trim_leading(path, "/")),
      ssl: params["ssl"] && cast(:ssl, params["ssl"])
    ]
    |> Enum.reject(fn {_, value} -> is_nil(value) end)
  end

  defp credentials(nil), do: {nil, nil}

  defp credentials(userinfo) do
    case String.split(userinfo, ":", parts: 2) do
      [user, pass] -> {present(URI.decode(user)), present(URI.decode(pass))}
      [user] -> {present(URI.decode(user)), nil}
    end
  end

  defp cast(key, value) when key in [:port, :pool_size], do: String.to_integer(value)
  defp cast(:ssl, value), do: truthy?(value)
  defp cast(:socket_options, value), do: if(truthy?(value), do: [:inet6], else: [])
  defp cast(_key, value), do: value

  defp truthy?(value), do: String.downcase(value) in ["true", "1"]

  defp present(value) when value in [nil, ""], do: nil
  defp present(value), do: value

  defp require!(resolved, key, prefix) do
    if is_nil(resolved[key]) do
      suffix = @options[key]

      raise ArgumentError, """
      database #{prefix} has no #{key}. Set #{var(prefix, suffix)} or #{var(prefix, "URL")},
      or the shared #{var("", suffix)} or #{var("", "URL")}.
      """
    end
  end
end
