Enum.each([:inets, :public_key, :ssl], &Mix.ensure_application!/1)
{:ok, _} = Application.ensure_all_started([:inets, :ssl])
ExUnit.start(timeout: 900_000)
