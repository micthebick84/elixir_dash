defmodule NetisDash.Collector.ManagerTest do
  use NetisDash.DataCase

  alias NetisDash.Collector.Manager

  describe "device_diff/2" do
    test "identifies devices to start and stop" do
      current = MapSet.new(["SW-01", "SW-02", "SW-03"])
      db_ids = MapSet.new(["SW-02", "SW-03", "SW-04"])

      {to_start, to_stop} = Manager.device_diff(current, db_ids)

      assert to_start == MapSet.new(["SW-04"])
      assert to_stop == MapSet.new(["SW-01"])
    end

    test "no changes when sets are equal" do
      current = MapSet.new(["SW-01", "SW-02"])
      db_ids = MapSet.new(["SW-01", "SW-02"])

      {to_start, to_stop} = Manager.device_diff(current, db_ids)

      assert MapSet.size(to_start) == 0
      assert MapSet.size(to_stop) == 0
    end
  end
end
