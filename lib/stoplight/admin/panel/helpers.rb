# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      module Helpers
        STATE_TEMPLATES = {
          [Stoplight::Color::GREEN, Stoplight::State::UNLOCKED] => "states/green",
          [Stoplight::Color::GREEN, Stoplight::State::LOCKED_GREEN] => "states/locked_green",
          [Stoplight::Color::YELLOW, Stoplight::State::UNLOCKED] => "states/yellow",
          [Stoplight::Color::RED, Stoplight::State::UNLOCKED] => "states/red",
          [Stoplight::Color::RED, Stoplight::State::LOCKED_RED] => "states/locked_red"
        }.freeze

        TRAFFIC_METRICS = {
          Stoplight::Domain::TrafficControl::ConsecutiveErrors::NAME.to_s => ->(light) {
            StatTile.new(label: "Failures", value: light.consecutive_errors.to_s, note: nil)
          },
          Stoplight::Domain::TrafficControl::ErrorRate::NAME.to_s => ->(light) {
            if (percentage = light.error_percentage)
              StatTile.new(
                label: "Error rate",
                value: "#{format("%.1f", percentage)}%",
                note: "#{light.errors} of #{light.requests} requests"
              )
            else
              StatTile.new(label: "Error rate", value: "—", note: "no requests yet")
            end
          }
        }.freeze

        LOCK_COLORS = {
          "green" => Stoplight::Color::GREEN,
          "red" => Stoplight::Color::RED
        }.freeze

        TOAST_PARAMS = %w[done error light].freeze

        READ_ONLY_REFUSAL = "Stoplight Admin is running in read-only mode."

        LIGHT_OUTCOMES = {
          "locked-green" => Stoplight::State::LOCKED_GREEN,
          "locked-red" => Stoplight::State::LOCKED_RED,
          "unlocked" => Stoplight::State::UNLOCKED
        }.freeze

        LIGHT_OUTCOME_MESSAGES = {
          Stoplight::State::LOCKED_GREEN => "locked green",
          Stoplight::State::LOCKED_RED => "locked red",
          Stoplight::State::UNLOCKED => "unlocked"
        }.freeze

        def dependencies
          @dependencies ||= Dependencies.new(system: current_system)
        end

        def selected_light(lights)
          lights.first
        end

        def light_counts(lights)
          LightCounts.for(lights)
        end

        def color_filter
          ColorFilter.parse(params[:color])
        end

        def light_url_for(light_id, filter)
          system_url(current_system_id, "/lights/#{light_id}#{filter.query_string}")
        end

        def filter_url_for(chosen_light_id, filter)
          if chosen_light_id
            light_url_for(chosen_light_id, filter)
          else
            system_url(current_system_id, "/lights#{filter.query_string}")
          end
        end

        def light_position(lights, light_id)
          index = lights.index { |light| light.id == light_id }
          index && index + 1
        end

        def find_light(lights, light_id)
          lights.find(-> { halt 404 }) { |light| light.id == light_id }
        end

        def lock_color
          LOCK_COLORS.fetch(params[:color]) { halt 400 }
        end

        def state_template_for(light, part)
          :"#{STATE_TEMPLATES.fetch([light.color, light.lock_state])}/_#{part}"
        end

        def traffic_metric_for(light)
          tile = TRAFFIC_METRICS.fetch(light.traffic_control_name).call(light)
          return tile unless light.color == Stoplight::Color::YELLOW

          tile.with(value: "—", note: "not measured while recovering")
        end

        def last_check_tile_for(light)
          seconds = light.last_check_in_seconds
          if seconds
            StatTile.new(label: "Last check", value: format_duration(seconds), note: "ago", live: LiveDuration.new(seconds: seconds, direction: "since", format: "compact"))
          else
            StatTile.new(label: "Last check", value: "never", note: "no check recorded yet")
          end
        end

        def removal_refusal_for(light, blocker)
          case blocker
          when :locked
            "Locked lights can't be removed. Unlock it first."
          when :cooling_off
            "Red for another #{format_duration(T.must(light.recovery_in_seconds))}. Remove only lights your code no longer uses."
          when :ran_recently
            "Ran #{format_duration(T.must(light.last_check_in_seconds))} ago. Remove only lights your code no longer uses."
          else
            raise T.absurd(blocker)
          end
        end

        def light_toast(light)
          light_outcome_toast(light) || removal_refusal_toast(light) || read_only_toast
        end

        def light_outcome_toast(light)
          state = LIGHT_OUTCOMES[params[:done]]
          Toast.new(message: "#{light.name} #{LIGHT_OUTCOME_MESSAGES.fetch(state)}", tone: :success) if state && light.lock_state == state
        end

        def removal_refusal_toast(light)
          return nil unless params[:error] == "removal-refused"

          blocker = light.removal_blocker
          blocker && Toast.new(message: removal_refusal_for(light, blocker), tone: :error)
        end

        def lights_toast(lights)
          lights_outcome_toast(lights) || read_only_toast
        end

        def lights_outcome_toast(lights)
          case params[:done]
          when "removed"
            removed_id = params[:light]
            if removed_id.is_a?(String) && !removed_id.empty? && lights.none? { |light| light.id == removed_id }
              Toast.new(message: "Light removed", tone: :success)
            end
          when "locked-all"
            if lights.none? { |light| unlocked_and_broken?(light) } && lights.any? { |light| light.lock_state == Stoplight::State::LOCKED_GREEN }
              Toast.new(message: "Broken lights locked green", tone: :success)
            end
          when "nothing-to-lock"
            Toast.new(message: "No lights needed locking", tone: :success) if lights.none? { |light| unlocked_and_broken?(light) }
          end
        end

        def unlocked_and_broken?(light)
          !light.locked? && Actions::LockAll::BROKEN_COLORS.include?(light.color)
        end

        def read_only_toast
          Toast.new(message: READ_ONLY_REFUSAL, tone: :error) if params[:error] == "read-only" && settings.read_only?
        end

        def read_only_return_url
          referer = URI.parse(request.referer.to_s)
          return nil unless referer.is_a?(URI::HTTP)
          return nil unless [referer.scheme, referer.host, referer.port] == [request.scheme, request.host, request.port]
          path = referer.path.to_s
          return nil if path.start_with?("//")
          return nil unless "#{path}/".start_with?("#{request.script_name}/")

          with_query(path, Rack::Utils.parse_query(referer.query).except(*TOAST_PARAMS).merge("error" => "read-only"))
        rescue URI::InvalidURIError, Rack::Utils::InvalidParameterError, Rack::Utils::ParameterTypeError, Rack::QueryParser::QueryLimitError
          nil
        end

        def recovery_tile_for(light)
          if (countdown = recovery_countdown_for(light))
            StatTile.new(label: "Recovery in", value: format_countdown(countdown.seconds), note: "then one probe is allowed",
              live: countdown)
          else
            StatTile.new(label: "Recovery in", value: "due", note: "next call probes the service")
          end
        end

        def recovery_countdown_for(light)
          seconds = light.recovery_in_seconds
          return nil unless seconds&.positive?

          LiveDuration.new(seconds: seconds, direction: "until", format: "countdown")
        end

        def format_countdown(seconds)
          "#{seconds / 60}m #{format("%02d", seconds % 60)}s"
        end

        def format_duration(seconds)
          if seconds < 60
            "#{seconds}s"
          elsif seconds < 3600
            "#{seconds / 60}m"
          elsif seconds < 86400
            "#{seconds / 3600}h"
          else
            "#{seconds / 86400}d"
          end
        end

        def with_query(url, query)
          path, existing = url.split("?", 2)
          merged = Rack::Utils.parse_query(existing).merge(query.transform_keys(&:to_s))
          "#{path}?#{Rack::Utils.build_query(merged)}"
        end

        def system_url(system_id, path)
          url("/systems/#{system_id}#{path}", false)
        end

        def asset_path(name)
          url("/#{name}?v=#{ASSET_DIGESTS.fetch(name)}", false)
        end

        def find_system(system_id)
          settings.systems.find(-> { halt 404 }) do |system|
            system.config.id == system_id
          end
        end

        def current_system_id
          T.must(params[:system_id])
        end

        def current_system
          find_system(current_system_id)
        end

        def turbo_frame_request?
          !!request.env["HTTP_TURBO_FRAME"]
        end

        def browser_request?
          request.env["HTTP_ACCEPT"].to_s.include?("text/html")
        end
      end
    end
  end
end
