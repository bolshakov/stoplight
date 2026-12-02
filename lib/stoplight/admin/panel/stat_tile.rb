# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      StatTile = Data.define(:label, :value, :note, :live_seconds)

      class StatTile
        def initialize(label:, value:, note:, live_seconds: nil) = super
      end
    end
  end
end
