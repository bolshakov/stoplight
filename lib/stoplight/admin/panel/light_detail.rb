# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      LightDetail = Data.define(
        :id, :name, :color, :lock_state, :last_error, :recovery_scheduled_after, :consecutive_successes,
        :recovery_threshold, :traffic_control_name, :consecutive_errors, :errors, :requests
      )

      class LightDetail
        def locked? = lock_state != Stoplight::State::UNLOCKED

        def recovery_in_seconds
          return nil unless recovery_scheduled_after

          [0, (recovery_scheduled_after - Time.now.utc).ceil].max
        end

        def traffic_metric
          case traffic_control_name
          when Domain::TrafficControl::ConsecutiveErrors::NAME.to_s
            "Consecutive failures: #{consecutive_errors}"
          when Domain::TrafficControl::ErrorRate::NAME.to_s
            return unless errors && requests

            percentage = requests.zero? ? 0.0 : 100.0 * errors.fdiv(requests)
            "Errors: #{errors} / #{requests} requests (#{format("%.1f", percentage)}%)"
          end
        end
      end
    end
  end
end
