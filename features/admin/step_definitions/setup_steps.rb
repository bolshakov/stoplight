# frozen_string_literal: true

Given("an admin panel backed by a persistent data store") do
  data_store = BackdatableRedisDataStore.new(redis)
  Stoplight.configure(trust_me_im_an_engineer: true) do |config|
    config.data_store = data_store
    config.notifiers = []
  end
end

Given("an admin panel in read-only mode") do
  step "an admin panel backed by a persistent data store"
  Stoplight::Admin.configure { |config| config.read_only = true }
end

Given("STOPLIGHT_ADMIN_READ_ONLY is set to {string}") do |value|
  pending
end

Given("no systems are configured") do
  pending
end

Given("a system {string} is configured") do |system_name|
  configure_system(system_name)
end

Given("the following systems are configured:") do |table|
  table.hashes.each { |row| configure_system(row.fetch("Name")) }
end

Given("a system {string} configured with:") do |system_name, table|
  pending
end

Given("a {light} exists") do |light|
  system_for(light).register(light.name)
end

Given("a {color} {light} exists") do |color, light|
  cool_off_time = (color == Stoplight::Color::YELLOW) ? AdminWorld::YELLOW_COOL_OFF_TIME : nil
  entity = system_for(light).register(light.name, **(cool_off_time ? {cool_off_time:} : {}))

  breach_light(entity) unless color == Stoplight::Color::GREEN
  wait_until_yellow([entity]) if color == Stoplight::Color::YELLOW
  verify_color(entity, color.to_s)
end

Given("a {light} configured with:") do |light, table|
  options = {cool_off_time: AdminWorld::YELLOW_COOL_OFF_TIME}

  table.rows_hash.each do |key, value|
    case key
    when "Cool Off Time"
      options[:cool_off_time] = value.to_i
    when "Recovery Threshold"
      options[:recovery_threshold] = value.to_i
    when "Traffic Control"
      case value
      when "Consecutive Errors"
        options[:traffic_control] = Stoplight::Domain::TrafficControl::ConsecutiveErrors::NAME
      when "Error Rate"
        options[:traffic_control] = Stoplight::Domain::TrafficControl::ErrorRate::NAME
        options[:window_size] = 3600
        options[:threshold] = 0.5
      else
        raise "unsupported traffic control strategy: #{value.inspect}"
      end
    else
      raise "unsupported configuration key: #{key.inspect}"
    end
  end

  system_for(light).register(light.name, **options)
end

Given("the following lights exist:") do |table|
  register_lights(Stoplight.__stoplight__default_system, table)
end

Given("the following lights in system {string} exist:") do |system_name, table|
  register_lights(system_named(system_name), table)
end

Given("no lights exist") do
end

Given("no lights in system {string} exist") do |_system_name|
end

Given("{int} {color} lights exist") do |count, color|
  cool_off_time = (color == Stoplight::Color::YELLOW) ? AdminWorld::YELLOW_COOL_OFF_TIME : nil
  system = Stoplight.__stoplight__default_system

  entities = Array.new(count) do |i|
    system.register("#{color} light #{i}", **(cool_off_time ? {cool_off_time:} : {}))
  end

  entities.each { |entity| breach_light(entity) } unless color == Stoplight::Color::GREEN
  wait_until_yellow(entities) if color == Stoplight::Color::YELLOW
  entities.each { |entity| verify_color(entity, color.to_s) }
end

Given("{light} enters {color} state") do |light, color|
  entity = find_light(light)
  if color == Stoplight::Color::GREEN
    verify_color(entity, color.to_s)
  else
    fail_request(entity) until entity.color == Stoplight::Color::RED
    wait_until_yellow([entity]) if color == Stoplight::Color::YELLOW
  end
end

Given("{light} entered red state {word} ago") do |light, duration|
  entity = find_light(light)

  Stoplight::TimeTravel.freeze(time_ago("#{duration} ago")) do
    fail_request(entity) until entity.color == Stoplight::Color::RED
  end
end

Given("{light} is locked to {color}") do |light, color|
  find_light(light).lock(color)
end

Given("{light} last failed with {string}") do |light, error_message|
  config = config_for(light)
  storage = system_for(light).__stoplight__storage
  entity = find_light(light)

  case entity.color
  when Stoplight::Color::RED
    storage.delete(config)
    breach_light(entity, error_message)
  when Stoplight::Color::YELLOW
    storage.send(:recovery_metrics_store, config).record_failure(RuntimeError.new(error_message))
  else
    raise "#{light.name.inspect} must be red or yellow before recording a last error, got #{entity.color}"
  end
end

Given("a request to {light} fails") do |light|
  fail_request(find_light(light))
end

Given("{light} has recorded {int} consecutive error(s)") do |light, count|
  metrics_store = system_for(light).__stoplight__storage.send(:metrics_store, config_for(light))

  count.times { metrics_store.record_failure(RuntimeError.new("Service unavailable")) }
end

Given("{light} has recorded {int} error(s) out of {int} request(s)") do |light, errors, requests|
  metrics_store = system_for(light).__stoplight__storage.send(:metrics_store, config_for(light))

  errors.times { metrics_store.record_failure(RuntimeError.new("Service unavailable")) }
  (requests - errors).times { metrics_store.record_success }
end

Given("{light} has recorded:") do |light, table|
  config = config_for(light)
  storage = system_for(light).__stoplight__storage

  table.rows_hash.each do |field, value|
    time = time_ago(value)
    next unless time

    case field
    when "Last Error At"
      Stoplight::TimeTravel.freeze(time) do
        storage.send(:metrics_store, config).record_failure(RuntimeError.new("Service unavailable"))
      end
    when "Last Success At"
      Stoplight::TimeTravel.freeze(time) { storage.send(:metrics_store, config).record_success }
    when "Recovery Last Success At"
      Stoplight::TimeTravel.freeze(time) { storage.send(:recovery_metrics_store, config).record_success }
    when "Breached At"
      Stoplight::TimeTravel.freeze(time) { storage.send(:state_store, config).transition_to_color(Stoplight::Color::RED) }
    else
      raise "unsupported field: #{field.inspect}"
    end
  end
end

Given("{light} has never been called") do |light|
end

Given("{light} has been removed") do |light|
  remove_light(light)
  expect(last_response.status).to eq(303)
end

Given("I use the panel from a browser") do
  header "Accept", "text/vnd.turbo-stream.html, text/html, application/xhtml+xml"
end
