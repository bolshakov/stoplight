# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      ColorFilter = Data.define(:color)

      class ColorFilter
        NONE = new(color: nil)

        class << self
          def parse(value)
            new(color: LightCounts::COLORS.find { |color| color.to_s == value })
          end
        end

        def apply(lights)
          return lights unless color

          lights.select { |light| light.color == color }
        end

        def toggle(other)
          with(color: (color == other) ? nil : other)
        end

        def query_string
          color ? "?color=#{color}" : ""
        end
      end
    end
  end
end
