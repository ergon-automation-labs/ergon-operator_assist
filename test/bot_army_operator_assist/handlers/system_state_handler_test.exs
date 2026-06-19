defmodule BotArmyOperatorAssist.Handlers.SystemStateHandlerTest do
  use ExUnit.Case
  @moduletag :handlers

  alias BotArmyOperatorAssist.Handlers.SystemStateHandler

  test "handle system state query with all scope" do
    query = %{"scope" => "all", "time_range_hours" => 24}
    result = SystemStateHandler.handle(query)

    assert Map.has_key?(result, "timestamp")
    assert Map.has_key?(result, "scope")
    assert result["scope"] == "all"
    assert Map.has_key?(result, "system_health")
    assert Map.has_key?(result, "recommendation")
  end

  test "handle bot scope query" do
    query = %{"scope" => "bot", "bot_name" => "gtd", "time_range_hours" => 24}
    result = SystemStateHandler.handle(query)

    assert result["scope"] == "bot"
    assert result["bot_name"] == "gtd"
    assert Map.has_key?(result, "health_status")
  end

  test "handle deployment scope query" do
    query = %{"scope" => "deployment", "time_range_hours" => 48}
    result = SystemStateHandler.handle(query)

    assert result["scope"] == "deployment"
    assert Map.has_key?(result, "recent_deployments")
    assert Map.has_key?(result, "success_rate")
  end

  test "handle unknown scope gracefully" do
    query = %{"scope" => "unknown"}
    result = SystemStateHandler.handle(query)

    assert Map.has_key?(result, "error")
    assert result["error"] == "unknown_scope"
  end
end
