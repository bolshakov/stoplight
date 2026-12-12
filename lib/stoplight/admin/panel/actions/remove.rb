# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      module Actions
        class Remove
          def initialize(storage:, registry:)
            @storage = storage
            @registry = registry
          end

          def call(config)
            @storage.delete(config)
            @registry.unregister(config.id)
          end
        end
      end
    end
  end
end
