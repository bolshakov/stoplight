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
            broken = @config_registry.all.select do |config|
              snapshot = @storage.state_snapshot(config)
              snapshot.locked_state == Stoplight::State::UNLOCKED && BROKEN_COLORS.include?(snapshot.color)
            end
            broken.each { |config| @storage.lock(config, Stoplight::Color::GREEN) }
            broken.size
          end
        end
      end
    end
  end
end
