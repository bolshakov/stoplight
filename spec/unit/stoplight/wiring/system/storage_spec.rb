# frozen_string_literal: true

RSpec.describe Stoplight::Wiring::System::Storage do
  let(:system) { Stoplight.register_system(SecureRandom.uuid.to_sym) }

  subject(:storage) { system.__stoplight__storage }

  describe "#state_snapshot" do
    it "returns default state for a light with no history" do
      snapshot = storage.state_snapshot(Stoplight::Wiring::DefaultConfig.with(name: "stripe"))

      expect(snapshot.color).to eq(Stoplight::Color::GREEN)
      expect(snapshot.locked_state).to eq(Stoplight::State::UNLOCKED)
    end
  end

  describe "#metrics_snapshot" do
    it "returns empty metrics for a light with no history" do
      snapshot = storage.metrics_snapshot(Stoplight::Wiring::DefaultConfig.with(name: "stripe"))

      expect(snapshot.consecutive_errors).to eq(0)
      expect(snapshot.last_error).to be_nil
    end
  end

  describe "#delete", :redis do
    let(:system) { Stoplight.register_system(SecureRandom.uuid, data_store: Stoplight::DataStore::Redis.new(redis)) }
    let(:config) { system.config.with(name: "stripe") }
    let(:light_factory) do
      Stoplight::Wiring::LightFactory.new(
        system_id: system.config.id,
        system_name: system.name,
        config:,
        failover_system: Stoplight::Wiring::System.new(
          config: Stoplight::Wiring::FailSafeConfig.with(name: SecureRandom.uuid),
          failover_system: nil,
          registry: Stoplight::Infrastructure::Memory::Storage::Registry.new
        ),
        telemetry: Stoplight::Domain::Telemetry::Bus.new(error_notifier: ->(error) { raise error })
      )
    end

    it "clears recovery probe errors" do
      light_factory.recovery_metrics_store.record_failure(StandardError.new("probe failed"))
      expect(storage.recovery_metrics_snapshot(config).consecutive_errors).to eq(1)

      storage.delete(config)

      expect(storage.recovery_metrics_snapshot(config)).to have_attributes(consecutive_errors: 0, last_error: nil)
    end

    it "clears recovery probe successes" do
      light_factory.recovery_metrics_store.record_success
      expect(storage.recovery_metrics_snapshot(config).consecutive_successes).to eq(1)

      storage.delete(config)

      expect(storage.recovery_metrics_snapshot(config)).to have_attributes(consecutive_successes: 0, last_success_at: nil)
    end
  end
end
