defmodule NetisDash.Repo do
  use Ecto.Repo,
    otp_app: :netis_dash,
    adapter: Ecto.Adapters.MyXQL
end
