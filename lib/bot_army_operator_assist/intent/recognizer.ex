defmodule BotArmyOperatorAssist.Intent.Recognizer do
  @moduledoc """
  Recognizes operator intent from queries and bridge interactions.
  Maps queries to actionable intents (deploy, refactor, investigate, etc.).

  Examples:
    "deploy gtd v0.7.160" → {action: :deploy, bot: "gtd", version: "0.7.160", confidence: 0.95}
    "should i refactor llm handler?" → {action: :refactor, component: "llm_handler", confidence: 0.8}
    "why did bridge.chat slow down?" → {action: :investigate, symptom: "bridge.chat_latency", confidence: 0.9}
  """

  require Logger

  defmodule Intent do
    @enforce_keys [:action]
    defstruct action: nil,
              bot: nil,
              version: nil,
              component: nil,
              symptom: nil,
              time_range_hours: 24,
              confidence: 0.0,
              reasoning: []
  end

  @type intent :: %Intent{}

  def recognize(query) when is_map(query) do
    case Map.get(query, "query") || Map.get(query, "action") do
      nil -> recognize_from_scope(query)
      query_str when is_binary(query_str) -> recognize_text(query_str, query)
    end
  end

  # Recognize from existing bridge.operator.* scopes
  defp recognize_from_scope(%{"scope" => "deployment", "bot" => bot, "version" => version}) do
    %Intent{
      action: :deploy,
      bot: bot,
      version: version,
      confidence: 0.9,
      reasoning: ["Explicit deployment readiness query detected"]
    }
  end

  defp recognize_from_scope(%{"bot" => bot, "version" => version}) do
    %Intent{
      action: :deploy,
      bot: bot,
      version: version,
      confidence: 0.85,
      reasoning: ["Bot + version detected, inferring deploy intent"]
    }
  end

  defp recognize_from_scope(%{"scope" => "bot", "bot_name" => bot}) do
    %Intent{
      action: :investigate,
      bot: bot,
      confidence: 0.7,
      reasoning: ["Bot state query detected, user investigating status"]
    }
  end

  defp recognize_from_scope(_), do: %Intent{action: :status_check, confidence: 0.5}

  # Recognize from natural language
  defp recognize_text(text, query) do
    text_lower = String.downcase(text)

    cond do
      # Deploy intents
      String.match?(text_lower, ~r/deploy|publish|release|push/i) ->
        bot = extract_bot_name(text)
        version = extract_version(text)
        outcome = extract_outcome(text)

        %Intent{
          action: :deploy,
          bot: bot,
          version: version,
          confidence: confidence_for(:deploy, bot, version),
          reasoning: build_reasoning(:deploy, bot, version, outcome)
        }

      # Refactor intents
      String.match?(text_lower, ~r/refactor|rewrite|improve|optimize|clean/i) ->
        component = extract_component(text)

        %Intent{
          action: :refactor,
          component: component,
          confidence: confidence_for(:refactor, component),
          reasoning: build_reasoning(:refactor, component)
        }

      # Investigate/debug intents
      String.match?(text_lower, ~r/slow|hang|fail|error|crash|why|what happened/i) ->
        symptom = extract_symptom(text)
        time_range = extract_time_range(text)

        %Intent{
          action: :investigate,
          symptom: symptom,
          time_range_hours: time_range,
          confidence: confidence_for(:investigate, symptom),
          reasoning: build_reasoning(:investigate, symptom, time_range)
        }

      # Status/health intents
      String.match?(text_lower, ~r/status|health|ready|safe|check/i) ->
        %Intent{
          action: :status_check,
          confidence: 0.8,
          reasoning: ["Health or readiness check detected"]
        }

      true ->
        %Intent{
          action: :unknown,
          confidence: 0.3,
          reasoning: ["Could not match query to known intent"]
        }
    end
  end

  # Extraction helpers
  defp extract_bot_name(text) do
    case Regex.run(
           ~r/\b(gtd|dispatcher|synapse|llm|bridge|chore|fitness|learning|terrain|advocate|media_ingest|youtube|graphify|job_applications|database_backups|factory_breaker|factory_watcher|feeds|notifications|context_broker|llm_proxy)\b/i,
           text,
           capture: :all_but_first
         ) do
      [bot] -> String.downcase(bot)
      _ -> nil
    end
  end

  defp extract_version(text) do
    case Regex.run(~r/v?(\d+\.\d+\.\d+)/, text, capture: :all_but_first) do
      [version] -> version
      _ -> nil
    end
  end

  defp extract_outcome(text) do
    case Regex.run(~r/(?:to|for)\s+(reduce|improve|fix|increase|decrease)\s+(\w+)/i, text,
           capture: :all_but_first
         ) do
      [verb, metric] -> "#{String.downcase(verb)}_#{String.downcase(metric)}"
      _ -> nil
    end
  end

  defp extract_component(text) do
    case Regex.run(~r/(?:refactor|improve|clean)\s+(?:the\s+)?(\w+[\w_]*)/i, text,
           capture: :all_but_first
         ) do
      [component] -> String.downcase(component)
      _ -> nil
    end
  end

  defp extract_symptom(text) do
    case Regex.run(~r/\b(bridge\.[\w.]+|[\w.]+\s+(?:slow|hang|fail|crash|error))/i, text,
           capture: :all_but_first
         ) do
      [symptom] -> String.downcase(symptom)
      _ -> nil
    end
  end

  defp extract_time_range(text) do
    case Regex.run(~r/(?:last|past|in\s+the\s+)(?:(\d+)\s+)?(\w+)/i, text,
           capture: :all_but_first
         ) do
      [count, unit] when count not in ["", nil] ->
        count = String.to_integer(count)

        case String.downcase(unit) do
          "hour" <> _ -> count
          "day" <> _ -> count * 24
          "minute" <> _ -> max(1, div(count, 60))
          _ -> 24
        end

      _ ->
        24
    end
  end

  # Confidence scoring
  defp confidence_for(:deploy, bot, version) when is_binary(bot) and is_binary(version), do: 0.95
  defp confidence_for(:deploy, bot, _) when is_binary(bot), do: 0.75
  defp confidence_for(:deploy, _, _), do: 0.5

  defp confidence_for(:refactor, component) when is_binary(component), do: 0.8
  defp confidence_for(:refactor, _), do: 0.5

  defp confidence_for(:investigate, symptom) when is_binary(symptom), do: 0.85
  defp confidence_for(:investigate, _), do: 0.6

  # Reasoning builders
  defp build_reasoning(:deploy, bot, version, outcome)
       when is_binary(bot) and is_binary(version) do
    base = ["Explicit deploy detected: #{bot}:#{version}"]
    if outcome, do: base ++ ["Intended outcome: #{outcome}"], else: base
  end

  defp build_reasoning(:deploy, _, _, _), do: ["Partial deploy info available"]

  defp build_reasoning(:refactor, component) when is_binary(component) do
    ["Refactor intent: #{component}"]
  end

  defp build_reasoning(:refactor, _), do: ["Refactor intent detected"]

  defp build_reasoning(:investigate, symptom, time_range) when is_binary(symptom) do
    ["Investigating: #{symptom}", "Time range: #{time_range}h"]
  end

  defp build_reasoning(:investigate, _, _), do: ["Investigating issue or performance"]
end
