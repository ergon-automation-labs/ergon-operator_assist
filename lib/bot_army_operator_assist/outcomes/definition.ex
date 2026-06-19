defmodule BotArmyOperatorAssist.Outcomes.Definition do
  @moduledoc """
  Outcome definitions: what success looks like for a deployment.

  Operator specifies upfront:
    - Which metric matters (latency, error_rate, throughput, etc.)
    - Baseline value (what it is now)
    - Target value (what we want after deploy)
    - Time window (how long to measure)
    - Confidence threshold (how sure we need to be)

  Example:
    %Definition{
      metric: :task_latency_p95,
      baseline: 250.0,
      target: 200.0,
      unit: "ms",
      time_window_seconds: 3600,
      confidence_threshold: 0.75,
      direction: :down,  # or :up for throughput, error_rate
      bot: "gtd",
      version: "0.7.160"
    }

  Success criteria:
    - Actual value moves toward target in right direction
    - Change magnitude significant (>5% unless specified)
    - High confidence that change is real (not noise)
  """

  @enforce_keys [:metric, :baseline, :target, :bot, :version]
  defstruct metric: nil,
            baseline: nil,
            target: nil,
            unit: "",
            direction: :down,
            time_window_seconds: 3600,
            confidence_threshold: 0.75,
            bot: nil,
            version: nil,
            deployment_time: nil,
            measurement_start: nil,
            measurement_end: nil,
            description: nil

  @type t :: %__MODULE__{
          metric: atom(),
          baseline: float(),
          target: float(),
          unit: String.t(),
          direction: :up | :down,
          time_window_seconds: pos_integer(),
          confidence_threshold: float(),
          bot: String.t(),
          version: String.t(),
          deployment_time: DateTime.t() | nil,
          measurement_start: DateTime.t() | nil,
          measurement_end: DateTime.t() | nil,
          description: String.t() | nil
        }

  def new(attrs) when is_map(attrs) do
    struct(__MODULE__, attrs)
  end

  def from_query(query) when is_map(query) do
    %__MODULE__{
      bot: Map.get(query, "bot"),
      version: Map.get(query, "version"),
      metric: parse_metric(Map.get(query, "metric", "latency")),
      baseline: Map.get(query, "baseline", 0.0) |> to_float(),
      target: Map.get(query, "target", 0.0) |> to_float(),
      unit: Map.get(query, "unit", "ms"),
      direction: parse_direction(Map.get(query, "direction", "down")),
      time_window_seconds: Map.get(query, "time_window_seconds", 3600),
      confidence_threshold: Map.get(query, "confidence_threshold", 0.75) |> to_float(),
      description: Map.get(query, "description")
    }
  end

  def with_deployment_time(definition, time \\ DateTime.utc_now()) do
    %{definition | deployment_time: time}
  end

  def set_measurement_window(definition, start, end_time) do
    %{definition | measurement_start: start, measurement_end: end_time}
  end

  def expected_improvement(definition) do
    case definition.direction do
      :down -> definition.baseline - definition.target
      :up -> definition.target - definition.baseline
    end
  end

  def min_improvement_threshold(definition) do
    case definition.direction do
      :down -> definition.baseline * 0.95
      :up -> definition.baseline * 1.05
    end
  end

  def to_map(definition) do
    %{
      "bot" => definition.bot,
      "version" => definition.version,
      "metric" => definition.metric |> to_string(),
      "baseline" => definition.baseline,
      "target" => definition.target,
      "unit" => definition.unit,
      "direction" => definition.direction |> to_string(),
      "time_window_seconds" => definition.time_window_seconds,
      "confidence_threshold" => definition.confidence_threshold,
      "description" => definition.description,
      "expected_improvement" => expected_improvement(definition),
      "min_threshold" => min_improvement_threshold(definition)
    }
  end

  defp parse_metric(metric) when is_atom(metric), do: metric

  defp parse_metric(metric) when is_binary(metric) do
    metric
    |> String.downcase()
    |> String.to_atom()
  end

  defp parse_metric(nil), do: :unknown
  defp parse_metric(_), do: :unknown

  defp parse_direction("down"), do: :down
  defp parse_direction("up"), do: :up
  defp parse_direction(:down), do: :down
  defp parse_direction(:up), do: :up
  defp parse_direction(_), do: :down

  defp to_float(value) when is_float(value), do: value
  defp to_float(value) when is_integer(value), do: value / 1
  defp to_float(value) when is_binary(value), do: String.to_float(value)
  defp to_float(_), do: 0.0
end
