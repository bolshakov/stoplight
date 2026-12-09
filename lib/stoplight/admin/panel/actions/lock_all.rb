# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      module Actions
        class LockAll
          BROKEN_COLORS = [Stoplight::Color::RED, Stoplight::Color::YELLOW].freeze

          def initialize(config_registry:, storage:)
            @config_registry = config_registry
            @storage = storage
          end

          def call
            @config_registry.all.each do |config|
              snapshot = @storage.state_snapshot(config)
              next unless snapshot.locked_state == Stoplight::State::UNLOCKED
              next unless BROKEN_COLORS.include?(snapshot.color)

              @storage.lock(config, Stoplight::Color::GREEN)
            end
          end
        end
      end
    end
  end
end
