# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::Actions::Unlock do
  let(:action) { described_class.new(storage:) }
  let(:storage) { instance_double(Stoplight::Wiring::System::Storage, unlock: nil) }
  let(:config) { instance_double(Stoplight::Domain::Config) }

  it "unlocks the light" do
    action.call(config)

    expect(storage).to have_received(:unlock).with(config)
  end
end
