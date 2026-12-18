# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::Actions::LockAll do
  let(:action) { described_class.new(config_registry:, storage:) }
  let(:config_registry) { instance_double(Stoplight::Admin::ConfigRegistry, all: configs.values) }
  let(:storage) { instance_double(Stoplight::Wiring::System::Storage, lock: nil) }
  let(:snapshots) do
    {
      red: [Stoplight::Color::RED, Stoplight::State::UNLOCKED],
      yellow: [Stoplight::Color::YELLOW, Stoplight::State::UNLOCKED],
      green: [Stoplight::Color::GREEN, Stoplight::State::UNLOCKED],
      locked_red: [Stoplight::Color::RED, Stoplight::State::LOCKED_RED],
      locked_green: [Stoplight::Color::GREEN, Stoplight::State::LOCKED_GREEN]
    }
  end
  let(:configs) do
    snapshots.keys.to_h { |name| [name, instance_double(Stoplight::Domain::Config, "#{name} config")] }
  end

  before do
    snapshots.each do |name, (color, locked_state)|
      allow(storage).to receive(:state_snapshot).with(configs.fetch(name))
        .and_return(instance_double(Stoplight::Domain::StateSnapshot, color:, locked_state:))
    end
  end

  it "locks unlocked red and yellow lights green" do
    action.call

    expect(storage).to have_received(:lock).with(configs.fetch(:red), Stoplight::Color::GREEN)
    expect(storage).to have_received(:lock).with(configs.fetch(:yellow), Stoplight::Color::GREEN)
  end

  it "leaves green and manually locked lights alone" do
    action.call

    %i[green locked_red locked_green].each do |name|
      expect(storage).not_to have_received(:lock).with(configs.fetch(name), anything)
    end
  end

  it "returns how many lights it locked" do
    expect(action.call).to eq(2)
  end
end
