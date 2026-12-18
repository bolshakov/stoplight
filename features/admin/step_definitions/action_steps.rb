# frozen_string_literal: true

When("I visit the admin root") do
  get "/"
end

When("I visit the lights page") do
  get lights_path(app.settings.systems.first)
end

When("I visit the lights page for system {string}") do |system_name|
  get lights_path(system_named(system_name))
end

When("I filter the lights by {color}") do |color|
  follow(color_count(color.to_s), "#{color} filter chip")
end

When("I show all lights") do
  follow(document.at_css('[data-role="all-count"]'), "All chip")
end

When("I clear the filters") do
  follow(document.at_css('[data-role="no-match"] a'), "Clear filters link")
end

When("I select {light}") do |light|
  follow(light_row(light)&.at_css("a"), "row link for #{light.name}")
end

When("I go back to the lights") do
  follow(document.at_css('[data-role="back-to-lights"]'), "back link")
end

When("I open the actions for {light}") do |light|
  get light_path(light)
  open_actions(light)
end

When("I lock {light} to {color}") do |light, color|
  patch light_path(light, "/lock"), {color: color.to_s}, "HTTP_REFERER" => "http://#{default_host}#{light_path(light)}"
end

When("I unlock {light}") do |light|
  patch light_path(light, "/unlock")
end

When("I remove {light}") do |light|
  remove_light(light)
end

When("I lock all lights to {color}") do |color|
  lock_all_lights(app.settings.systems.first, color)
end

When("I lock all lights in system {string} to {color}") do |system_name, color|
  lock_all_lights(system_named(system_name), color)
end

When("{int} request(s) is/are made to {light}") do |count, light|
  entity = find_light(light)
  count.times { entity.run { "ok" } }
end

When("I request the lights JSON") do
  pending
end

When("I request the lights JSON twice") do
  pending
end

When("I request the lights JSON for system {string}") do |system_name|
  pending
end

When("I request the unscoped stats JSON") do
  pending
end

When(/^I send a (PATCH|DELETE) request to the (lock|unlock|lock-all|remove) endpoint$/) do |verb, endpoint|
  light = sole_light
  remember_state_of(light)

  case endpoint
  when "lock" then patch light_path(light, "/lock"), color: Stoplight::Color::GREEN.to_s
  when "unlock" then patch light_path(light, "/unlock")
  when "lock-all" then patch lock_all_path(system_for(light)), color: Stoplight::Color::GREEN.to_s
  when "remove" then delete light_path(light)
  end
end

When(/^I send a (GET|HEAD) request to the lights page$/) do |verb|
  public_send(verb.downcase, lights_path(app.settings.systems.first))
end

When("I configure a system with a non-persistent data store") do
  pending
end

When("the standalone panel boots") do
  pending
end

When("the application restarts and registers {light} again") do |light|
  Stoplight.__stoplight__reset!
  step "an admin panel backed by a persistent data store"
  system_for(light).register(light.name)
end
