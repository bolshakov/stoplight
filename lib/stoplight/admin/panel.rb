# frozen_string_literal: true

module Stoplight
  class Admin
    # A Sinatra dashboard listing every light of a configured system and its state.
    #
    # It reads its systems and its +read_only+ setting from +Stoplight::Admin+, so a host
    # configures them there and mounts either app.
    #
    # @example Mounting in Rails
    #   Payments = Stoplight.register_system("Payments", data_store:)
    #
    #   Stoplight::Admin.configure do |config|
    #     config.add_system Payments
    #   end
    #
    #   mount Stoplight::Admin::Panel => "/stoplights"
    #
    class Panel < Sinatra::Base
      helpers Helpers

      set :systems, proc { Admin.settings.systems }
      set :read_only, proc { Admin.settings.read_only? }
      set :views, File.join(T.must(__dir__), "panel", "views")
      set :nonce, proc { |request| }
      set :public_folder, ASSETS_PATH
      set :static_cache_control, [:public, max_age: ONE_YEAR_IN_SECONDS, immutable: true]

      before do
        if settings.read_only? && !request.get? && !request.head?
          return_url = browser_request? && read_only_return_url
          redirect return_url, 303 if return_url
          halt 403, READ_ONLY_REFUSAL
        end
      end

      get "/" do
        system = settings.systems.first

        redirect system_url(system.config.id, "/lights")
      end

      get "/systems/:system_id/lights" do
        lights = dependencies.light_list_action.call
        filter = color_filter
        listed_lights = filter.apply(lights)
        summary = selected_light(listed_lights) || selected_light(lights)
        detail = summary && (dependencies.light_detail_action.call(summary.id) || halt(404))

        erb :lights, layout: !turbo_frame_request?, locals: {lights:, listed_lights:, filter:, selected_light: detail, chosen_light_id: nil, toast: lights_toast(lights)}
      end

      patch "/systems/:system_id/lights/lock-all" do
        lock_all = dependencies.lock_all_action
        halt 400 unless params[:color] == Stoplight::Color::GREEN.to_s
        locked = lock_all.call

        redirect with_query(system_url(current_system_id, "/lights"), done: locked.zero? ? "nothing-to-lock" : "locked-all"), 303
      end

      get "/systems/:system_id/lights/:light_id" do
        lights = dependencies.light_list_action.call
        filter = color_filter
        listed_lights = filter.apply(lights)
        summary = find_light(lights, params[:light_id])
        detail = dependencies.light_detail_action.call(summary.id) || halt(404)

        erb :lights, layout: !turbo_frame_request?, locals: {lights:, listed_lights:, filter:, selected_light: detail, chosen_light_id: summary.id, toast: light_toast(detail)}
      end

      patch "/systems/:system_id/lights/:light_id/lock" do
        config = dependencies.config_registry.find_by_id(T.must(params[:light_id])) || halt(404)
        color = lock_color
        dependencies.lock_action.call(config, color)

        redirect with_query(light_url_for(config.id, ColorFilter::NONE), done: "locked-#{color}"), 303
      end

      patch "/systems/:system_id/lights/:light_id/unlock" do
        config = dependencies.config_registry.find_by_id(T.must(params[:light_id])) || halt(404)
        dependencies.unlock_action.call(config)

        redirect with_query(light_url_for(config.id, ColorFilter::NONE), done: "unlocked"), 303
      end

      delete "/systems/:system_id/lights/:light_id" do
        config = dependencies.config_registry.find_by_id(T.must(params[:light_id])) || halt(404)
        detail = dependencies.light_detail_action.detail_for(config)
        blocker = detail.removal_blocker
        if blocker
          redirect with_query(light_url_for(config.id, ColorFilter::NONE), error: "removal-refused"), 303 if browser_request?
          halt 409, removal_refusal_for(detail, blocker)
        end
        dependencies.remove_action.call(config)

        redirect with_query(system_url(current_system_id, "/lights"), done: "removed", light: config.id), 303
      end
    end
  end
end
