# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      LightSummary = Data.define(:id, :name, :color, :lock_state, :recovery_scheduled_after, :recovery_started_at)

      class LightSummary
        def locked? = lock_state != Stoplight::State::UNLOCKED

        def recovery_in_seconds
          return nil unless recovery_scheduled_after

          [0, (recovery_scheduled_after - Time.now.utc).ceil].max
        end

        def recovering_for_seconds
          turned_yellow_at = recovery_started_at || recovery_scheduled_after
          return nil unless turned_yellow_at

          [0, (Time.now.utc - turned_yellow_at).to_i].max
        end
      end
    end
  end
end
