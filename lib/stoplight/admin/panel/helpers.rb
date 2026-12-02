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

        def dependencies
          Dependencies.new(system: current_system)
        end

        def selected_light(lights)
          lights.first
        end

        def light_counts(lights)
          LightCounts.for(lights)
        end

        def find_light(lights, light_id)
          lights.find(-> { halt 404 }) { |light| light.id == light_id }
        end

        def state_template_for(light, part)
          :"#{STATE_TEMPLATES.fetch([light.color, light.lock_state])}/_#{part}"
        end

        def traffic_metric_for(light)
          TRAFFIC_METRICS.fetch(light.traffic_control_name).call(light)
        end

        def last_check_tile_for(light)
          seconds = light.last_check_in_seconds
          if seconds
            StatTile.new(label: "Last check", value: format_duration(seconds), note: "ago", live_seconds: seconds)
          else
            StatTile.new(label: "Last check", value: "never", note: "no check recorded yet")
          end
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
      end
    end
  end
end
