defmodule BotArmyOperatorAssist.Handlers.DeploymentReadinessHandlerTest do
  use ExUnit.Case
  @moduletag :handlers

  alias BotArmyOperatorAssist.Handlers.DeploymentReadinessHandler

  test "handle deployment readiness query" do
    query = %{"bot" => "gtd", "version" => "0.7.160"}
    result = DeploymentReadinessHandler.handle(query)

    assert result["bot"] == "gtd"
    assert result["version"] == "0.7.160"
    assert Map.has_key?(result, "checks")
    assert Map.has_key?(result, "recommendation")
    assert Map.has_key?(result, "readiness_score")
  end

  test "handle readiness with intended outcome" do
    query = %{"bot" => "gtd", "version" => "0.7.160", "intended_outcome" => "reduce_latency"}
    result = DeploymentReadinessHandler.handle(query)

    assert result["intended_outcome"] == "reduce_latency"
  end

  test "require bot and version fields" do
    query = %{"bot" => "gtd"}
    result = DeploymentReadinessHandler.handle(query)

    assert Map.has_key?(result, "error")
    assert result["error"] == "missing_required_fields"
  end

  test "checks object contains expected fields" do
    query = %{"bot" => "dispatcher", "version" => "0.5.71"}
    result = DeploymentReadinessHandler.handle(query)
    checks = result["checks"]

    assert Map.has_key?(checks, "code_compiled")
    assert Map.has_key?(checks, "tests_passing")
    assert Map.has_key?(checks, "recent_stable_releases")
    assert Map.has_key?(checks, "blast_radius")
    assert Map.has_key?(checks, "similar_past_outcomes")
  end
end
