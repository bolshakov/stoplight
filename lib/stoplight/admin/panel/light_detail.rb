# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      LightDetail = Data.define(
        :id, :name, :color, :lock_state, :last_error, :recovery_scheduled_after, :consecutive_successes,
        :recovery_threshold, :traffic_control_name, :consecutive_errors, :errors, :requests, :last_check_at
      )

      class LightDetail
        RECENT_RUN_WINDOW_SECONDS = 86_400

        def locked? = lock_state != Stoplight::State::UNLOCKED

        def removal_blocker
          if locked?
            :locked
          elsif cooling_off?
            :cooling_off
          elsif ran_recently?
            :ran_recently
          end
        end

        def recovery_in_seconds
          return nil unless recovery_scheduled_after

          [0, (recovery_scheduled_after - Time.now.utc).ceil].max
        end

        def error_percentage
          return nil unless errors && requests
          return nil if requests.zero?

          100.0 * errors.fdiv(requests)
        end

        def last_check_in_seconds
          return nil unless last_check_at

          [0, (Time.now.utc - last_check_at).to_i].max
        end

        private

        def cooling_off?
          color == Stoplight::Color::RED && !!recovery_in_seconds&.positive?
        end

        def ran_recently?
          seconds = last_check_in_seconds
          !seconds.nil? && seconds < RECENT_RUN_WINDOW_SECONDS
        end
      end
    end
  end
end
