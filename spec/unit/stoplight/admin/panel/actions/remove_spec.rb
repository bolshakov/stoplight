# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::Actions::Remove do
  let(:action) { described_class.new(storage:, registry:) }
  let(:storage) { instance_double(Stoplight::Wiring::System::Storage, delete: nil) }
  let(:registry) { instance_double(Stoplight::Infrastructure::Redis::Storage::Registry, unregister: nil) }
  let(:config) { instance_double(Stoplight::Domain::Config, id: "light-id") }

  it "discards the light's data and forgets its registration" do
    action.call(config)

    expect(storage).to have_received(:delete).with(config)
    expect(registry).to have_received(:unregister).with("light-id")
  end

  it "keeps the registration when discarding the data fails" do
    allow(storage).to receive(:delete).and_raise(Redis::CannotConnectError)

    expect { action.call(config) }.to raise_error(Redis::CannotConnectError)
    expect(registry).not_to have_received(:unregister)
  end
end
