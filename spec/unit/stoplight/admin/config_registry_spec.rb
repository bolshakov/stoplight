# frozen_string_literal: true

RSpec.describe Stoplight::Admin::ConfigRegistry, :redis do
  subject(:repository) { described_class.new(registry:, system_config: system.config) }

  let(:system) { Stoplight.register_system(SecureRandom.uuid, data_store: data_store_config) }
  let(:registry) do
    Stoplight::Infrastructure::Redis::Storage::Registry.new(
      redis:,
      key_space: data_store_config.key_space.join(system.config.id),
      clock: Stoplight::Infrastructure::SystemClock.new,
      config_serializer: Stoplight::Infrastructure::ConfigSerializer
    )
  end
  let(:data_store_config) { Stoplight::DataStore::Redis.new(redis) }

  describe "#find_by_id" do
    subject(:config) { repository.find_by_id(id) }

    let(:name) { "lights-repository" }
    let(:id) { Stoplight::Domain::Id.for(name) }
    let(:register_options) { {} }

    before { system.register(name, **register_options) }

    context "when the light exists" do
      it "loads the light config" do
        expect(config).to have_attributes(name:)
      end
    end

    context "when the light was never registered on this system" do
      let(:id) { SecureRandom.uuid }

      it "returns nil" do
        expect(config).to be_nil
      end
    end

    context "when the light was registered with a non-default traffic control strategy" do
      let(:register_options) { {traffic_control: :error_rate, window_size: 60, threshold: 0.5} }

      it "preserves the traffic control strategy" do
        expect(config.traffic_control).to eq(Stoplight::Domain::TrafficControl::ErrorRate.new)
      end
    end
  end

  describe "#all" do
    subject(:configs) { repository.all }

    context "when the light exists" do
      let(:name1) { SecureRandom.uuid }
      let(:id1) { Stoplight::Domain::Id.for(name1) }
      let(:name2) { SecureRandom.uuid }
      let(:id2) { Stoplight::Domain::Id.for(name2) }

      before do
        system.register(name1)
        system.register(name2)
      end

      it "loads the light config" do
        expect(configs).to contain_exactly(
          have_attributes(id: id1, name: name1),
          have_attributes(id: id2, name: name2)
        )
      end
    end

    context "when no light was ever registered on this system" do
      it "returns an empty array" do
        expect(configs).to be_empty
      end
    end
  end
end
