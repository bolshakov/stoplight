# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::LightDetail do
  def light_detail(**overrides)
    described_class.new(
      id: "checkout", name: "checkout", color: Stoplight::Color::GREEN, lock_state: Stoplight::State::UNLOCKED,
      last_error: nil, recovery_scheduled_after: nil, consecutive_successes: 0, recovery_threshold: 1,
      traffic_control_name: Stoplight::Domain::TrafficControl::ConsecutiveErrors::NAME.to_s,
      consecutive_errors: 0, errors: nil, requests: nil, last_check_at: nil,
      **overrides
    )
  end

  describe "#error_percentage" do
    subject(:error_percentage) { light_detail(errors:, requests:).error_percentage }

    context "with a non-zero number of requests" do
      let(:errors) { 4 }
      let(:requests) { 412 }

      it "computes the error rate as a percentage" do
        expect(error_percentage).to eq(100.0 * 4.fdiv(412))
      end
    end

    context "with no requests recorded yet" do
      let(:errors) { 0 }
      let(:requests) { 0 }

      it "reports a zero percentage instead of dividing by zero" do
        expect(error_percentage).to eq(0.0)
      end
    end

    context "when errors and requests are unavailable" do
      let(:errors) { nil }
      let(:requests) { nil }

      it "reports nothing rather than crash" do
        expect(error_percentage).to be_nil
      end
    end
  end

  describe "#last_check_in_seconds" do
    subject(:last_check_in_seconds) { light_detail(last_check_at:).last_check_in_seconds }

    context "with a recorded last check" do
      let(:last_check_at) { Time.now.utc - 30.004 }

      it "floors the elapsed time instead of rounding up" do
        expect(last_check_in_seconds).to eq(30)
      end
    end

    context "with no recorded last check" do
      let(:last_check_at) { nil }

      it "reports nothing rather than crash" do
        expect(last_check_in_seconds).to be_nil
      end
    end

    context "with a last check in the future due to clock skew" do
      let(:last_check_at) { Time.now.utc + 5 }

      it "clamps to zero instead of reporting negative seconds" do
        expect(last_check_in_seconds).to eq(0)
      end
    end
  end
end
