# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      module Actions
        class Unlock
          def initialize(storage:)
            @storage = storage
          end

          def call(config)
            @storage.unlock(config)
          end
        end
      end
    end
  end
end
