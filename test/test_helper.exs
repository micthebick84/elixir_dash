ExUnit.configure(exclude: [:integration])
ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(NetisDash.Repo, :manual)
