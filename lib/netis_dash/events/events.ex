defmodule NetisDash.Events do
  @moduledoc "Events Context — event queries and batch insert."

  import Ecto.Query
  alias NetisDash.Repo
  alias NetisDash.Events.Event

  def list_recent(limit, opts \\ []) do
    severity = Keyword.get(opts, :severity)

    Event
    |> maybe_filter_severity(severity)
    |> order_by([e], desc: e.occurred_at)
    |> limit(^limit)
    |> preload(:device)
    |> Repo.all()
  end

  def insert_batch(events_attrs) when is_list(events_attrs) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    entries =
      Enum.map(events_attrs, fn attrs ->
        attrs
        |> Map.put(:inserted_at, now)
        |> Map.put(:updated_at, now)
        |> Map.update(:occurred_at, now, &ensure_usec/1)
      end)

    {count, _} = Repo.insert_all(Event, entries)
    {:ok, count}
  end

  defp ensure_usec(%DateTime{} = dt), do: DateTime.truncate(dt, :microsecond)
  defp ensure_usec(%NaiveDateTime{} = dt), do: NaiveDateTime.truncate(dt, :microsecond)
  defp ensure_usec(other), do: other

  defp maybe_filter_severity(query, nil), do: query
  defp maybe_filter_severity(query, severity) do
    where(query, [e], e.severity == ^severity)
  end
end
