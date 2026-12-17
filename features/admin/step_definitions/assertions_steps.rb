# frozen_string_literal: true

Then('{light} is in "{state}" state') do |light, state|
  mention(light)
  expect(find_light(light).state).to eq(state)
end

Then(/^its color is (?:still )?(red|yellow|green)$/) do |color|
  expect(find_light(mentioned_light).color).to eq(color)
end

Then("{light} is unchanged") do |light|
  expect(state_of(light)).to eq(remembered_state_of(light))
end

Then("its stored metrics and state are gone") do
  light = mentioned_light
  config = removed_config_of(light)
  storage = system_for(light).__stoplight__storage

  expect(storage.state_snapshot(config).color).to eq(Stoplight::Color::GREEN)
  expect(storage.metrics_snapshot(config)).to have_attributes(consecutive_errors: 0, last_error: nil)
  expect(storage.recovery_metrics_snapshot(config)).to have_attributes(consecutive_errors: 0, consecutive_successes: 0, last_error: nil)
end

Then("the request succeeds") do
  expect(last_response).to be_ok
end

Then("the request fails with status {int}") do |status|
  expect(last_response.status).to eq(status)
end

Then("I am redirected to {light}") do |light|
  expect(last_response.status).to eq(303)
  expect(URI(last_response.location).path).to eq(light_path(light))
end

Then("I am redirected to the lights page for system {string}") do |system_name|
  expect(last_response).to be_redirect
  expect(URI(last_response.location).path).to eq(lights_path(system_named(system_name)))
end

Then("I am redirected to the lights page for the default system") do
  pending
end

Then("the configuration fails with error:") do |table|
  pending
end

Then(/^read-only mode is (on|off)$/) do |mode|
  pending
end

Then("I am told to check that the admin uses the same data store as the application") do
  expect(document.text).to include("uses the same data store as your application")
end

Then("I am told the panel is running in read-only mode") do
  expect(last_response.body).to include("running in read-only mode")
end

Then("I am told to configure a different data store") do
  pending
end

Then("I am told {string}") do |message|
  expect(last_response.body).to include(message)
end
