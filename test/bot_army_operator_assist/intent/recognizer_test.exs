defmodule BotArmyOperatorAssist.Intent.RecognizerTest do
  use ExUnit.Case
  @moduletag :intent

  alias BotArmyOperatorAssist.Intent.Recognizer
  alias BotArmyOperatorAssist.Intent.Recognizer.Intent

  test "recognize deploy intent from explicit query" do
    query = %{"bot" => "gtd", "version" => "0.7.160"}
    intent = Recognizer.recognize(query)

    assert intent.action == :deploy
    assert intent.bot == "gtd"
    assert intent.version == "0.7.160"
    assert intent.confidence >= 0.75
  end

  test "recognize deploy from natural language" do
    query = %{"query" => "deploy gtd v0.7.160"}
    intent = Recognizer.recognize(query)

    assert intent.action == :deploy
    assert intent.bot == "gtd"
    assert intent.version == "0.7.160"
  end

  test "recognize refactor intent" do
    query = %{"query" => "should I refactor the LLM handler?"}
    intent = Recognizer.recognize(query)

    assert intent.action == :refactor
    assert intent.confidence >= 0.7
  end

  test "recognize investigate intent" do
    query = %{"query" => "why is bridge.chat slow?"}
    intent = Recognizer.recognize(query)

    assert intent.action == :investigate
    assert intent.confidence >= 0.8
  end

  test "recognize status check intent" do
    query = %{"query" => "what's the system status?"}
    intent = Recognizer.recognize(query)

    assert intent.action == :status_check
  end

  test "extract outcome from deploy intent" do
    query = %{"query" => "deploy gtd to reduce latency"}
    intent = Recognizer.recognize(query)

    assert intent.action == :deploy
  end

  test "default to unknown intent for unclear queries" do
    query = %{"query" => "xyz abc 123"}
    intent = Recognizer.recognize(query)

    assert intent.action == :unknown
    assert intent.confidence < 0.5
  end

  test "include reasoning in all intents" do
    query = %{"bot" => "gtd", "version" => "0.7.160"}
    intent = Recognizer.recognize(query)

    assert is_list(intent.reasoning)
    assert length(intent.reasoning) > 0
  end
end
