# frozen_string_literal: true

require "rack/test"
require "redis"
require "database_cleaner/redis"
require "nokogiri"

module AdminWorld
  include Rack::Test::Methods

  def app = Stoplight::Admin::Panel

  def default_host = "localhost"

  def reset!
    Stoplight.__stoplight__reset!
    Stoplight::Admin.__stoplight__reset_systems!
    Stoplight::Admin.configure { |config| config.read_only = false }
    DatabaseCleaner[:redis].db = redis
    DatabaseCleaner.clean_with(:deletion)
  end

  def redis
    @redis ||= Redis.new(url: ENV.fetch("STOPLIGHT_REDIS_URL", "redis://127.0.0.1:6379/0"))
  end

  def configure_system(name)
    system = Stoplight.register_system(name, data_store: BackdatableRedisDataStore.new(redis))
    Stoplight::Admin.add_system(system)
    configured_systems[name] = system
  end

  def system_named(name)
    configured_systems.fetch(name)
  end

  def configured_systems
    @configured_systems ||= {}
  end

  def system_for(light_reference)
    return Stoplight.__stoplight__default_system unless light_reference.system_name

    system_named(light_reference.system_name)
  end

  def find_light(light_reference)
    system_for(light_reference).light(light_reference.name)
  end

  def config_registry_for(system)
    Stoplight::Admin::ConfigRegistry.new(registry: system.__stoplight__registry, system_config: system.config)
  end

  def sole_light
    names = config_registry_for(Stoplight.__stoplight__default_system).all.map(&:name)
    raise "expected exactly one light, but found #{names.inspect}" unless names.one?

    LightReference.new(name: names.first, system_name: nil)
  end

  def lights_in(system)
    system_name = configured_systems.key(system)

    config_registry_for(system).all.map { |config| LightReference.new(name: config.name, system_name:) }
  end

  def lock_all_lights(system, color)
    lights_in(system).each { |light| remember_state_of(light) }
    patch lock_all_path(system), color: color.to_s
  end

  def remove_light(light_reference)
    mention(light_reference)
    removed_configs[light_reference] = config_registry_for(system_for(light_reference)).find_by_id(Stoplight::Domain::Id.for(light_reference.name))

    delete light_path(light_reference)
  end

  def removed_config_of(light_reference)
    removed_configs[light_reference] || raise("#{light_reference.name.inspect} was not registered when it was removed")
  end

  def removed_configs
    @removed_configs ||= {}
  end

  def mention(light_reference)
    @mentioned_light = light_reference
  end

  def mentioned_light
    @mentioned_light || raise("no light has been mentioned yet")
  end

  def state_of(light_reference)
    light = find_light(light_reference)
    {color: light.color, state: light.state}
  end

  def remember_state_of(light_reference)
    remembered_states[light_reference] = state_of(light_reference)
  end

  def remembered_state_of(light_reference)
    remembered_states.fetch(light_reference) { raise "no state was remembered for #{light_reference.name.inspect}" }
  end

  def remembered_states
    @remembered_states ||= {}
  end

  def light_path(light_reference, suffix = "")
    system_id = system_for(light_reference).config.id
    light_id = Stoplight::Domain::Id.for(light_reference.name)

    "/systems/#{system_id}/lights/#{light_id}#{suffix}"
  end

  def document
    Nokogiri::HTML5(last_response.body)
  end

  def lights_path(system)
    "/systems/#{system.config.id}/lights"
  end

  def lock_all_path(system)
    "#{lights_path(system)}/lock-all"
  end

  def listed_light_names
    document.css('[data-role="light-row"]').map { |row| row["data-light"] }
  end

  def light_row(light_reference)
    document.at_css(%([data-role="light-row"][data-light="#{light_reference.name}"]))
  end

  def light_detail(light_reference)
    document.at_css(%([data-role="light-detail"][data-light="#{light_reference.name}"]))
  end

  def toast
    document.at_css('[data-role="toast"]')
  end

  def color_count(color)
    document.at_css(%([data-role="color-count"][data-color="#{color}"]))
  end

  def open_actions(light_reference)
    @opened_light = light_reference
    @opened_actions = light_detail(light_reference)&.at_css('[data-role="actions"]')
    expect(@opened_actions).not_to be_nil, "expected an actions menu for #{light_reference.name.inspect}"
  end

  def opened_light
    @opened_light || raise("no actions have been opened yet")
  end

  def opened_actions
    @opened_actions || raise("no actions have been opened yet")
  end

  def checked_control
    @checked_control || raise("no control has been checked yet")
  end

  def action_control(label)
    control = opened_actions.at_css(%([data-control="#{label}"]))
    expect(control).not_to be_nil, "expected a #{label.inspect} control in the actions"
    control
  end

  def follow(link, description)
    expect(link).not_to be_nil, "expected a #{description} on the page"
    get link["href"]
  end

  def active_filters
    document.css('[data-role="color-counts"] [aria-current="true"]').map { |chip| chip["data-color"] }
  end

  def fail_request(light, message = "Service unavailable")
    light.run { raise message }
  rescue RuntimeError, Stoplight::Error::RedLight
    nil
  end

  def config_for(light_reference)
    config_registry_for(system_for(light_reference)).find_by_id(Stoplight::Domain::Id.for(light_reference.name)) ||
      raise("no config registered for #{light_reference.name.inspect}")
  end

  YELLOW_COOL_OFF_TIME = 1
  MAX_BREACH_ATTEMPTS = 5
  YELLOW_WAIT_TIMEOUT = 10

  def register_lights(system, table)
    rows = table.hashes

    lights = rows.map { |row| [row, system.register(row.fetch("Name"), **registration_options(row))] }
    lights.each { |row, light| breach_light(light) unless row.fetch("Color") == "green" }

    yellow_lights = lights.select { |row, _| row.fetch("Color") == "yellow" }.map { |_, light| light }
    wait_until_yellow(yellow_lights) unless yellow_lights.empty?

    lights.each { |row, light| verify_color(light, row.fetch("Color")) }
  end

  def registration_options(row)
    (row.fetch("Color") == "yellow") ? {cool_off_time: YELLOW_COOL_OFF_TIME} : {}
  end

  def breach_light(light, message = "Service unavailable")
    MAX_BREACH_ATTEMPTS.times do
      break if light.color == Stoplight::Color::RED

      fail_request(light, message)
    end
  end

  def wait_until_yellow(lights)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + YELLOW_WAIT_TIMEOUT
    until lights.all? { |light| light.color == Stoplight::Color::YELLOW }
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        raise "expected #{lights.map(&:name)} to turn yellow within #{YELLOW_WAIT_TIMEOUT}s, " \
          "but their colors are #{lights.map(&:color)}"
      end
      sleep(0.1)
    end
  end

  def verify_color(light, expected_color)
    actual_color = light.color.to_s
    raise "expected #{light.name.inspect} to be #{expected_color}, but it is #{actual_color}" if actual_color != expected_color
  end

  DURATION_UNITS = {"s" => 1, "m" => 60, "h" => 3600, "d" => 86400}.freeze

  def time_ago(value)
    return nil if value == "-"

    amount, unit = value.match(/\A(\d+)(s|m|h|d) ago\z/).captures
    Time.now - (amount.to_i * DURATION_UNITS.fetch(unit))
  end
end
