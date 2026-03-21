defmodule NetisDashWeb.PageControllerTest do
  use NetisDashWeb.ConnCase

  test "GET / redirects to dashboard", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "stat-card"
  end
end
