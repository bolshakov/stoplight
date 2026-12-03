# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      StatTile = Data.define(:label, :value, :note, :live)

      class StatTile
        def initialize(label:, value:, note:, live: nil) = super
      end
    end
  end
end
