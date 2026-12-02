import Config

# Like SECRET_KEY_BASE for a Phoenix endpoint: required only where the api runs
if config_env() == :prod and ImmReleaseManager.active?(:api) do
  config :demo,
    api_token: System.get_env("API_TOKEN") || raise("API_TOKEN is required by the api component")
end
