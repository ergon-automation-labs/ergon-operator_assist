defmodule BotArmyOperatorAssist.Intent.ContextAnalyzerTest do
  use ExUnit.Case
  @moduletag :intent

  alias BotArmyOperatorAssist.Intent.{Recognizer, ContextAnalyzer}
  alias BotArmyOperatorAssist.Intent.Recognizer.Intent

  test "analyze deploy intent context" do
    intent = %Intent{action: :deploy, bot: "gtd", version: "0.7.160", confidence: 0.9}
    context_req = ContextAnalyzer.analyze(intent)

    assert context_req.priority == :high
    assert length(context_req.sources) >= 5
    assert Enum.any?(context_req.sources, fn {src, _} -> src == :git_history end)
    assert Enum.any?(context_req.sources, fn {src, _} -> src == :deployment_history end)
  end

  test "analyze refactor intent context" do
    intent = %Intent{action: :refactor, component: "llm_handler", confidence: 0.8}
    context_req = ContextAnalyzer.analyze(intent)

    assert context_req.priority == :high
    assert Enum.any?(context_req.sources, fn {src, _} -> src == :test_coverage end)
    assert Enum.any?(context_req.sources, fn {src, _} -> src == :dependents end)
  end

  test "analyze investigate intent context" do
    intent = %Intent{
      action: :investigate,
      symptom: "bridge.chat_slow",
      time_range_hours: 24,
      confidence: 0.85
    }

    context_req = ContextAnalyzer.analyze(intent)

    assert context_req.priority == :high
    assert Enum.any?(context_req.sources, fn {src, _} -> src == :logs end)
    assert Enum.any?(context_req.sources, fn {src, _} -> src == :metrics end)
  end

  test "analyze status check intent context" do
    intent = %Intent{action: :status_check, confidence: 0.8}
    context_req = ContextAnalyzer.analyze(intent)

    assert Enum.any?(context_req.sources, fn {src, _} -> src == :system_health end)
    assert Enum.any?(context_req.sources, fn {src, _} -> src == :active_bots end)
  end

  test "context requirements include reasoning" do
    intent = %Intent{action: :deploy, bot: "gtd", version: "0.7.160"}
    context_req = ContextAnalyzer.analyze(intent)

    assert is_list(context_req.reasoning)
    assert length(context_req.reasoning) > 0
  end

  test "recommended_queries format" do
    intent = %Intent{action: :deploy, bot: "gtd", version: "0.7.160"}
    context_req = ContextAnalyzer.analyze(intent)
    queries = ContextAnalyzer.recommended_queries(context_req)

    assert is_list(queries)
    assert Enum.all?(queries, fn q -> Map.has_key?(q, :source) and Map.has_key?(q, :params) end)
  end
end
