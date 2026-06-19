defmodule BotArmyOperatorAssist.Outcomes.DefinitionTest do
  use ExUnit.Case
  @moduletag :outcomes

  alias BotArmyOperatorAssist.Outcomes.Definition

  test "create definition from map" do
    definition =
      Definition.new(%{
        bot: "gtd",
        version: "0.7.160",
        metric: :task_latency_p95,
        baseline: 250.0,
        target: 200.0
      })

    assert definition.bot == "gtd"
    assert definition.version == "0.7.160"
    assert definition.metric == :task_latency_p95
    assert definition.baseline == 250.0
    assert definition.target == 200.0
  end

  test "create from query" do
    query = %{
      "bot" => "gtd",
      "version" => "0.7.160",
      "metric" => "task_latency_p95",
      "baseline" => 250.0,
      "target" => 200.0,
      "direction" => "down"
    }

    definition = Definition.from_query(query)

    assert definition.bot == "gtd"
    assert definition.metric == :task_latency_p95
    assert definition.direction == :down
  end

  test "calculate expected improvement" do
    definition =
      Definition.new(%{
        bot: "gtd",
        version: "0.7.160",
        metric: :latency,
        baseline: 250.0,
        target: 200.0,
        direction: :down
      })

    improvement = Definition.expected_improvement(definition)
    assert improvement == 50.0
  end

  test "set deployment time" do
    definition =
      Definition.new(%{
        bot: "gtd",
        version: "0.7.160",
        metric: :latency,
        baseline: 250.0,
        target: 200.0
      })

    now = DateTime.utc_now()
    updated = Definition.with_deployment_time(definition, now)

    assert updated.deployment_time == now
  end

  test "to_map includes all relevant fields" do
    definition =
      Definition.new(%{
        bot: "gtd",
        version: "0.7.160",
        metric: :latency,
        baseline: 250.0,
        target: 200.0,
        unit: "ms",
        direction: :down
      })

    map = Definition.to_map(definition)

    assert map["bot"] == "gtd"
    assert map["metric"] == "latency"
    assert map["baseline"] == 250.0
    assert map["target"] == 200.0
    assert map["expected_improvement"] == 50.0
  end
end
