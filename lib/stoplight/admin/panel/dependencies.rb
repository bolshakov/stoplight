# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      class Dependencies
        def initialize(system:)
          @system = system
          @storage = @system.__stoplight__storage
        end

        def config_registry
          ConfigRegistry.new(
            registry: @system.__stoplight__registry,
            system_config: @system.config
          )
        end

        def light_list_action
          Actions::LightList.new(
            config_registry: config_registry,
            storage: @storage
          )
        end

        def light_detail_action
          Actions::LightDetail.new(
            config_registry: config_registry,
            storage: @storage
          )
        end

        def lock_action
          Actions::Lock.new(storage: @storage)
        end

        def unlock_action
          Actions::Unlock.new(storage: @storage)
        end

        def remove_action
          Actions::Remove.new(
            storage: @storage,
            registry: @system.__stoplight__registry
          )
        end

        def lock_all_action
          Actions::LockAll.new(
            config_registry: config_registry,
            storage: @storage
          )
        end
      end
    end
  end
end
