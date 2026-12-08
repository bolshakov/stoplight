# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      module Actions
        class Lock
          def initialize(storage:)
            @storage = storage
          end

          def call(config, color)
            @storage.lock(config, color)
          end
        end
      end
    end
  end
end
