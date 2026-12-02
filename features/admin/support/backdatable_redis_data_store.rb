# frozen_string_literal: true

require "timecop"
require_relative "../../../spec/support/time_travel"

# Lets admin feature steps backdate Redis-stamped timestamps (last success, breach) by
# freezing the Lua "now" that Stoplight::TimeTravel controls, instead of sleeping.
class BackdatableRedisDataStore < Stoplight::DataStore::Redis
  def __stoplight__scripting
    @scripting ||= Stoplight::Infrastructure::Redis::Storage::Scripting.new(
      redis:, scripts_path: Stoplight::TimeTravel.scripts_path
    )
  end
end
