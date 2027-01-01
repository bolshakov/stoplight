# frozen_string_literal: true

module Stoplight
  class Admin
    class Panel
      Toast = Data.define(:message, :tone)

      class Toast
        def error? = tone == :error
      end
    end
  end
end
