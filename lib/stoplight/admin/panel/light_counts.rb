# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      LightCounts = Data.define(:color, :count, :percentage)

      class LightCounts
        COLORS = [
          Stoplight::Color::RED,
          Stoplight::Color::YELLOW,
          Stoplight::Color::GREEN
        ].freeze

        class << self
          def for(lights)
            return [] if lights.empty?

            COLORS.map { |color| count_for(color, lights) }
          end

          private def count_for(color, lights)
            count = lights.count { |light| light.color == color }

            new(color: color, count: count, percentage: (100 * count.fdiv(lights.size)).ceil)
          end
        end
      end
    end
  end
end
