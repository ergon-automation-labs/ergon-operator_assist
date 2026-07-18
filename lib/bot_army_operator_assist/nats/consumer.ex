defmodule BotArmyOperatorAssist.NATS.Consumer do
  @moduledoc """
  NATS consumer for operator decision support and system state queries.
  Exposes bridge subjects for unified operator perspective.
  """

  use GenServer
  require Logger

  alias BotArmyOperatorAssist.Handlers.{
    SystemStateHandler,
    DeploymentReadinessHandler,
    ProactiveHandler,
    OutcomeHandler,
    UnifiedPerspectiveHandler
  }

  @reconnect_delay_ms 5_000
  @version Mix.Project.config()[:version]
  @registry_heartbeat_ms 20_000
  @health_subject "system.health.operator_assist"
  @health_interval_ms 30_000

  @query_subject "bridge.operator.query"
  @readiness_subject "bridge.operator.readiness"
  @decision_subject "bridge.operator.decision"
  @outcome_define_subject "bridge.operator.outcome.define"
  @outcome_measure_subject "bridge.operator.outcome.measure"
  @outcome_analyze_subject "bridge.operator.outcome.analyze"
  @outcome_feedback_subject "bridge.operator.outcome.feedback"
  @unified_perspective_subject "bridge.operator.unified_perspective"

  @subjects [
    %{
      subject: @query_subject,
      type: :request_reply,
      description: "Query system state, deployments, outcomes, and signals"
    },
    %{
      subject: @readiness_subject,
      type: :request_reply,
      description: "Check if a bot version is safe to deploy (baseline metrics, recent changes)"
    },
    %{
      subject: @decision_subject,
      type: :request_reply,
      description:
        "Proactive decision support: analyze intent, fetch relevant context, surface recommendations"
    },
    %{
      subject: @outcome_define_subject,
      type: :request_reply,
      description: "Define success metrics for a deployment (Phase 3)"
    },
    %{
      subject: @outcome_measure_subject,
      type: :request_reply,
      description: "Measure actual outcomes post-deployment (Phase 3)"
    },
    %{
      subject: @outcome_analyze_subject,
      type: :request_reply,
      description: "Analyze actual vs expected outcomes and recommend action (Phase 3)"
    },
    %{
      subject: @outcome_feedback_subject,
      type: :request_reply,
      description: "Query learning from past deployment outcomes (Phase 3)"
    },
    %{
      subject: @unified_perspective_subject,
      type: :request_reply,
      description:
        "Unified operator perspective: root cause + timeline + impact + action (Phase 4)"
    },
    %{
      subject: @health_subject,
      type: :publish,
      description: "Operator assist health pulse"
    }
  ]

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts) do
    {:ok, %{subscriptions: []}, {:continue, :connect}}
  end

  @impl true
  def handle_continue(:connect, state) do
    case GenServer.call(BotArmyLibraryRuntime.NATS.Connection, :get_connection, 5_000) do
      {:ok, conn} ->
        BotArmyLibraryRuntime.NATS.Connection.subscribe_to_status()

        subjects_to_sub = [
          @query_subject,
          @readiness_subject,
          @decision_subject,
          @outcome_define_subject,
          @outcome_measure_subject,
          @outcome_analyze_subject,
          @outcome_feedback_subject,
          @unified_perspective_subject
        ]

        case subscribe_all(conn, self(), subjects_to_sub, []) do
          {:ok, subs} ->
            deployment_status =
              Application.get_env(:bot_army_operator_assist, :deployment_status, "deployed")

            BotArmyLibraryRuntime.Registry.register(
              "operator_assist",
              @subjects,
              @version,
              deployment_status
            )

            Process.send_after(self(), :registry_heartbeat, @registry_heartbeat_ms)
            Logger.info("[OperatorAssist] Subscribed to operator query subjects")
            Process.send_after(self(), :publish_health, 1_000)
            {:noreply, %{state | subscriptions: subs}}

          {:error, reason} ->
            Logger.error("[OperatorAssist] Subscribe failed: #{inspect(reason)}")
            Process.send_after(self(), :reconnect, @reconnect_delay_ms)
            {:noreply, state}
        end

      {:error, _} ->
        Process.send_after(self(), :reconnect, @reconnect_delay_ms)
        {:noreply, state}
    end
  end

  defp subscribe_all(_conn, _pid, [], subs), do: {:ok, Enum.reverse(subs)}

  defp subscribe_all(conn, pid, [subject | rest], subs) do
    case Gnat.sub(conn, pid, subject) do
      {:ok, sub} ->
        subscribe_all(conn, pid, rest, [sub | subs])

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  def handle_info(:reconnect, state) do
    {:noreply, state, {:continue, :connect}}
  end

  @impl true
  def handle_info(:publish_health, state) do
    _ = build_health_payload() |> publish_json(@health_subject)
    Process.send_after(self(), :publish_health, @health_interval_ms)
    {:noreply, state}
  end

  @impl true
  def handle_info({:msg, msg}, state) do
    BotArmyLibraryRuntime.Tracing.with_consumer_span(msg.topic, Map.get(msg, :headers, []), fn ->
      try do
        query = Jason.decode!(msg.body)
        Logger.debug("[OperatorAssist] #{msg.topic}: #{inspect(query)}")

        response =
          case msg.topic do
            @query_subject -> SystemStateHandler.handle(query)
            @readiness_subject -> DeploymentReadinessHandler.handle(query)
            @decision_subject -> ProactiveHandler.handle(query)
            @outcome_define_subject -> OutcomeHandler.handle_define(query)
            @outcome_measure_subject -> OutcomeHandler.handle_measure(query)
            @outcome_analyze_subject -> OutcomeHandler.handle_analyze(query)
            @outcome_feedback_subject -> OutcomeHandler.handle_feedback(query)
            @unified_perspective_subject -> UnifiedPerspectiveHandler.handle(query)
            _ -> %{"error" => "unknown_subject"}
          end

        Logger.debug("[OperatorAssist] Response: #{inspect(response)}")

        case msg.reply_to do
          nil ->
            Logger.warning("[OperatorAssist] No reply_to for #{msg.topic}")

          reply_to ->
            _ = publish_json(response, reply_to)
        end
      rescue
        e ->
          Logger.warning("[OperatorAssist] Query failed: #{inspect(e)}")

          case msg.reply_to do
            nil ->
              :ok

            reply_to ->
              publish_json(%{"error" => "query_failed", "reason" => inspect(e)}, reply_to)
          end
      end
    end)

    {:noreply, state}
  end

  @impl true
  def handle_info(:registry_heartbeat, state) do
    if state.subscriptions != [] do
      BotArmyLibraryRuntime.Registry.register("operator_assist", @subjects, @version)
      Process.send_after(self(), :registry_heartbeat, @registry_heartbeat_ms)
    end

    {:noreply, state}
  end

  defp build_health_payload do
    %{
      service: "operator_assist",
      status: "ok",
      timestamp: DateTime.utc_now() |> DateTime.to_iso8601()
    }
  end

  defp publish_json(payload, subject) do
    with {:ok, conn} <-
           GenServer.call(BotArmyLibraryRuntime.NATS.Connection, :get_connection, 5_000) do
      Gnat.pub(conn, subject, Jason.encode!(payload))
    end
  end
end

defmodule BotArmyOperatorAssist.NATS.ConsumerTemplate do
  @moduledoc """
  Template for handling NATS consumer subscription patterns.
  Extends consumer_spec from template – add subjects here.
  """

  use GenServer
  require Logger

  @reconnect_delay_ms 5000
  @version Mix.Project.config()[:version]

  # Register subjects with their metadata for runtime discovery
  @subjects [
    # Add your subjects here:
    # %{subject: "example.task.list", type: :request_reply, description: "List tasks"},
    # %{subject: "example.event.>", type: :subscribe, description: "Example events"}
  ]

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(opts) do
    Logger.info("Starting NATS consumer")

    state = %{
      subscriptions: [],
      conn: nil,
      opts: opts
    }

    {:ok, state, {:continue, :connect}}
  end

  @impl true
  def handle_continue(:connect, state) do
    case GenServer.call(BotArmyLibraryRuntime.NATS.Connection, :get_connection, 5000) do
      {:ok, conn} ->
        BotArmyLibraryRuntime.NATS.Connection.subscribe_to_status()
        Logger.info("Connected to NATS, subscribing to topics")

        subscriptions =
          [
            # Add your subjects here
          ]
          |> Enum.map(fn subject ->
            case Gnat.sub(conn, self(), subject) do
              {:ok, sub} ->
                Logger.info("Subscribed to #{subject}")
                sub

              {:error, reason} ->
                Logger.error("Failed to subscribe to #{subject}: #{inspect(reason)}")
                nil
            end
          end)
          |> Enum.filter(&(not is_nil(&1)))

        # Register subjects for runtime discovery
        BotArmyLibraryRuntime.Registry.register("operator_assist", @subjects, @version)

        {:noreply, %{state | subscriptions: subscriptions, conn: conn}}

      {:error, _reason} ->
        Logger.warning("NATS connection not ready, will retry")
        Process.send_after(self(), :connect_retry, @reconnect_delay_ms)
        {:noreply, state}
    end
  end

  @impl true
  def handle_info(:connect_retry, state) do
    {:noreply, state, {:continue, :connect}}
  end

  @impl true
  def handle_info({:msg, msg}, state) do
    BotArmyLibraryRuntime.Tracing.with_consumer_span(msg.topic, Map.get(msg, :headers), fn ->
      Logger.debug("Received NATS message on subject: #{msg.topic}")

      # Handle request/reply patterns
      if msg.reply_to do
        case msg.topic do
          # Add your request/reply handlers here
          # "example.task.list" ->
          #   handle_task_list(msg, state)
          _ ->
            Logger.debug("Unknown request/reply subject: #{msg.topic}")
        end
      else
        # Handle pub/sub messages
        case BotArmyLibraryCore.NATS.Decoder.decode(msg.body) do
          {:ok, decoded_message} ->
            route_message(decoded_message, msg.topic)

          {:error, reason} ->
            Logger.warning("Failed to decode message from #{msg.topic}: #{inspect(reason)}")
        end
      end
    end)

    {:noreply, state}
  end

  @impl true
  def handle_info({:nats, :disconnected}, state) do
    Logger.warning("Disconnected from NATS, will reconnect")
    Process.send_after(self(), :connect_retry, @reconnect_delay_ms)
    {:noreply, %{state | subscriptions: [], conn: nil}}
  end

  @impl true
  def handle_info({:nats, :connected}, state) do
    Logger.info("Reconnected to NATS, re-subscribing")
    {:noreply, state, {:continue, :connect}}
  end

  @impl true
  def handle_info(:reconnect, state) do
    {:noreply, state, {:continue, :connect}}
  end

  # Message routing
  defp route_message(message, topic) do
    # Route decoded messages to appropriate handlers
    Logger.debug("Routing message from #{topic}")
  end

  # Request/reply handlers
  # defp handle_task_list(msg, state) do
  #   response =
  #     case get_tasks() do
  #       {:ok, tasks} ->
  #         BotArmyLibraryRuntime.NATS.Reply.ok(%{"tasks" => tasks})
  #
  #       {:error, reason} ->
  #         BotArmyLibraryRuntime.NATS.Reply.error(inspect(reason), :list_failed)
  #     end
  #
  #   if state.conn do
  #     Gnat.pub(state.conn, msg.reply_to, response)
  #   end
  # end
end
