# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::LightDetail do
  def light_detail(**overrides)
    described_class.new(
      id: "checkout", name: "checkout", color: Stoplight::Color::GREEN, lock_state: Stoplight::State::UNLOCKED,
      last_error: nil, recovery_scheduled_after: nil, consecutive_successes: 0, recovery_threshold: 1,
      traffic_control_name: Stoplight::Domain::TrafficControl::ConsecutiveErrors::NAME.to_s,
      consecutive_errors: 0, errors: nil, requests: nil,
      **overrides
    )
  end

  describe "#traffic_metric" do
    context "when the light uses the consecutive errors strategy" do
      subject(:traffic_metric) do
        light_detail(traffic_control_name: Stoplight::Domain::TrafficControl::ConsecutiveErrors::NAME.to_s, consecutive_errors: 3).traffic_metric
      end

      it "reports a bare count" do
        expect(traffic_metric).to eq("Consecutive failures: 3")
      end
    end

    context "when the light uses the error rate strategy" do
      subject(:traffic_metric) do
        light_detail(traffic_control_name: Stoplight::Domain::TrafficControl::ErrorRate::NAME.to_s, errors:, requests:).traffic_metric
      end

      context "with a rate that is not an exact percentage" do
        let(:errors) { 4 }
        let(:requests) { 412 }

        it "rounds the percentage to one decimal place" do
          expect(traffic_metric).to eq("Errors: 4 / 412 requests (1.0%)")
        end
      end

      context "with a rate that does not round to a whole tenth" do
        let(:errors) { 1 }
        let(:requests) { 3 }

        it "rounds the percentage to one decimal place" do
          expect(traffic_metric).to eq("Errors: 1 / 3 requests (33.3%)")
        end
      end

      context "with no requests recorded yet" do
        let(:errors) { 0 }
        let(:requests) { 0 }

        it "reports a zero percentage instead of dividing by zero" do
          expect(traffic_metric).to eq("Errors: 0 / 0 requests (0.0%)")
        end
      end

      context "when errors and requests are unavailable" do
        let(:errors) { nil }
        let(:requests) { nil }

        it "reports nothing rather than crash" do
          expect(traffic_metric).to be_nil
        end
      end
    end
  end
end
