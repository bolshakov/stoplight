# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      module Actions
        class LightList
          COLORS = [
            Stoplight::Color::GREEN,
            Stoplight::Color::YELLOW,
            Stoplight::Color::RED
          ].freeze

          def initialize(config_registry:, storage:)
            @config_registry = config_registry
            @storage = storage
          end

          def call
            @config_registry.all.map { |config| build_light(config) }.sort_by { |light| sort_key(light) }
          end

          private def build_light(config)
            state_snapshot = @storage.state_snapshot(config)

            LightSummary.new(
              id: config.id,
              name: config.name,
              color: state_snapshot.color,
              lock_state: state_snapshot.locked_state,
              recovery_scheduled_after: state_snapshot.recovery_scheduled_after,
              recovery_started_at: state_snapshot.recovery_started_at
            )
          end

          private def sort_key(light)
            [-COLORS.index(light.color).to_i, light.name]
          end
        end
      end
    end
  end
end
