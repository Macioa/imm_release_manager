Enum.each([:inets, :public_key, :ssl], &Mix.ensure_application!/1)
{:ok, _} = Application.ensure_all_started([:inets, :ssl])
# Phoenix binds IPv6 in prod; try it first, then IPv4
:ok = :httpc.set_options(ipfamily: :inet6fb4)
ExUnit.start(timeout: 900_000)
