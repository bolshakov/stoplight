# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::Actions::Lock do
  let(:action) { described_class.new(storage:) }
  let(:storage) { instance_double(Stoplight::Wiring::System::Storage, lock: nil) }
  let(:config) { instance_double(Stoplight::Domain::Config) }

  it "locks the light to the given color" do
    action.call(config, Stoplight::Color::RED)

    expect(storage).to have_received(:lock).with(config, Stoplight::Color::RED)
  end
end
