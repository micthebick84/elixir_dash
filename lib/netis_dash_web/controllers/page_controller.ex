defmodule NetisDashWeb.PageController do
  use NetisDashWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
