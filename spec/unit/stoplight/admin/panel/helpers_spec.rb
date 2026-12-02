# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::Helpers do
  subject(:helper) { Class.new { include Stoplight::Admin::Panel::Helpers }.new }

  def light_detail(**overrides)
    Stoplight::Admin::Panel::LightDetail.new(
      id: "checkout", name: "checkout", color: Stoplight::Color::GREEN, lock_state: Stoplight::State::UNLOCKED,
      last_error: nil, recovery_scheduled_after: nil, consecutive_successes: 0, recovery_threshold: 1,
      traffic_control_name: Stoplight::Domain::TrafficControl::ConsecutiveErrors::NAME.to_s,
      consecutive_errors: 0, errors: nil, requests: nil,
      **overrides
    )
  end

  describe "#traffic_metric_for" do
    subject(:traffic_metric) { helper.traffic_metric_for(light) }

    context "with the consecutive errors strategy" do
      let(:light) do
        light_detail(
          traffic_control_name: Stoplight::Domain::TrafficControl::ConsecutiveErrors::NAME.to_s,
          consecutive_errors: 3
        )
      end

      it "reports the consecutive failure count" do
        expect(traffic_metric).to eq("Consecutive failures: 3")
      end
    end

    context "with the error rate strategy and recorded requests" do
      let(:light) do
        light_detail(
          traffic_control_name: Stoplight::Domain::TrafficControl::ErrorRate::NAME.to_s,
          errors: 4, requests: 412
        )
      end

      it "reports the error rate as a percentage" do
        expect(traffic_metric).to eq("Errors: 4 / 412 requests (1.0%)")
      end
    end

    context "with the error rate strategy and no recorded requests yet" do
      let(:light) do
        light_detail(
          traffic_control_name: Stoplight::Domain::TrafficControl::ErrorRate::NAME.to_s,
          errors: nil, requests: nil
        )
      end

      it "reports nothing" do
        expect(traffic_metric).to be_nil
      end
    end

    context "with an unrecognized traffic control strategy" do
      let(:light) { light_detail(traffic_control_name: "made_up") }

      it "raises rather than silently showing no metric" do
        expect { traffic_metric }.to raise_error(KeyError)
      end
    end
  end
end
