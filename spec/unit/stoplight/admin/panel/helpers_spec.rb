# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::Helpers do
  subject(:helper) { Class.new { include Stoplight::Admin::Panel::Helpers }.new }

  def light_detail(**overrides)
    Stoplight::Admin::Panel::LightDetail.new(
      id: "checkout", name: "checkout", color: Stoplight::Color::GREEN, lock_state: Stoplight::State::UNLOCKED,
      last_error: nil, recovery_scheduled_after: nil, consecutive_successes: 0, recovery_threshold: 1,
      traffic_control_name: Stoplight::Domain::TrafficControl::ConsecutiveErrors::NAME.to_s,
      consecutive_errors: 0, errors: nil, requests: nil, last_check_at: nil,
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

  describe "#last_check_for" do
    subject(:last_check) { helper.last_check_for(light) }

    context "with no recorded last check" do
      let(:light) { light_detail(last_check_at: nil) }

      it "reports nothing" do
        expect(last_check).to be_nil
      end
    end

    context "less than a minute ago" do
      let(:light) { light_detail(last_check_at: Time.now.utc - 45) }

      it "reports it in seconds" do
        expect(last_check).to eq("45s")
      end
    end

    context "less than an hour ago" do
      let(:light) { light_detail(last_check_at: Time.now.utc - (10 * 60)) }

      it "reports it in minutes" do
        expect(last_check).to eq("10m")
      end
    end

    context "less than a day ago" do
      let(:light) { light_detail(last_check_at: Time.now.utc - (3 * 3600)) }

      it "reports it in hours" do
        expect(last_check).to eq("3h")
      end
    end

    context "a day or more ago" do
      let(:light) { light_detail(last_check_at: Time.now.utc - (2 * 86400)) }

      it "reports it in days" do
        expect(last_check).to eq("2d")
      end
    end

    context "just under the minute boundary" do
      let(:light) { light_detail(last_check_at: Time.now.utc - 59) }

      it "reports it in seconds, not minutes" do
        Timecop.freeze { expect(last_check).to eq("59s") }
      end
    end

    context "at the minute boundary" do
      let(:light) { light_detail(last_check_at: Time.now.utc - 60) }

      it "reports it in minutes, not seconds" do
        Timecop.freeze { expect(last_check).to eq("1m") }
      end
    end

    context "just under the hour boundary" do
      let(:light) { light_detail(last_check_at: Time.now.utc - 3599) }

      it "reports it in minutes, not hours" do
        Timecop.freeze { expect(last_check).to eq("59m") }
      end
    end

    context "at the hour boundary" do
      let(:light) { light_detail(last_check_at: Time.now.utc - 3600) }

      it "reports it in hours, not minutes" do
        Timecop.freeze { expect(last_check).to eq("1h") }
      end
    end

    context "just under the day boundary" do
      let(:light) { light_detail(last_check_at: Time.now.utc - 86399) }

      it "reports it in hours, not days" do
        Timecop.freeze { expect(last_check).to eq("23h") }
      end
    end

    context "at the day boundary" do
      let(:light) { light_detail(last_check_at: Time.now.utc - 86400) }

      it "reports it in days, not hours" do
        Timecop.freeze { expect(last_check).to eq("1d") }
      end
    end
  end
end
