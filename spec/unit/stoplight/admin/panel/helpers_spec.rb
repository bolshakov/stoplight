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
        expect(traffic_metric).to eq(Stoplight::Admin::Panel::StatTile.new(label: "Failures", value: "3", note: nil))
      end
    end

    context "with the error rate strategy and recorded requests" do
      let(:light) do
        light_detail(
          traffic_control_name: Stoplight::Domain::TrafficControl::ErrorRate::NAME.to_s,
          errors: 4, requests: 412
        )
      end

      it "reports the error rate as a percentage of the recorded requests" do
        expect(traffic_metric).to eq(
          Stoplight::Admin::Panel::StatTile.new(label: "Error rate", value: "1.0%", note: "4 of 412 requests")
        )
      end
    end

    context "with the error rate strategy and no recorded requests yet" do
      let(:light) do
        light_detail(
          traffic_control_name: Stoplight::Domain::TrafficControl::ErrorRate::NAME.to_s,
          errors: nil, requests: nil
        )
      end

      it "reports that there is no rate yet" do
        expect(traffic_metric).to eq(
          Stoplight::Admin::Panel::StatTile.new(label: "Error rate", value: "—", note: "no requests yet")
        )
      end
    end

    context "with an unrecognized traffic control strategy" do
      let(:light) { light_detail(traffic_control_name: "made_up") }

      it "raises rather than silently showing no metric" do
        expect { traffic_metric }.to raise_error(KeyError)
      end
    end
  end

  describe "#last_check_tile_for" do
    subject(:tile) { helper.last_check_tile_for(light) }

    context "with a recorded last check" do
      let(:light) { light_detail(last_check_at: Time.now.utc - 45) }

      it "reports how long ago it was" do
        Timecop.freeze do
          expect(tile).to eq(
            Stoplight::Admin::Panel::StatTile.new(label: "Last check", value: "45s", note: "ago", live_seconds: 45)
          )
        end
      end
    end

    context "with no recorded last check" do
      let(:light) { light_detail(last_check_at: nil) }

      it "reports that there is nothing recorded yet" do
        expect(tile).to eq(
          Stoplight::Admin::Panel::StatTile.new(label: "Last check", value: "never", note: "no check recorded yet")
        )
      end
    end
  end

  describe "#format_duration" do
    it "formats under a minute as 45s" do
      expect(helper.format_duration(45)).to eq("45s")
    end

    it "formats just under the minute boundary as 59s" do
      expect(helper.format_duration(59)).to eq("59s")
    end

    it "formats at the minute boundary as 1m" do
      expect(helper.format_duration(60)).to eq("1m")
    end

    it "formats under an hour as 10m" do
      expect(helper.format_duration(600)).to eq("10m")
    end

    it "formats just under the hour boundary as 59m" do
      expect(helper.format_duration(3599)).to eq("59m")
    end

    it "formats at the hour boundary as 1h" do
      expect(helper.format_duration(3600)).to eq("1h")
    end

    it "formats under a day as 3h" do
      expect(helper.format_duration(10800)).to eq("3h")
    end

    it "formats just under the day boundary as 23h" do
      expect(helper.format_duration(86399)).to eq("23h")
    end

    it "formats at the day boundary as 1d" do
      expect(helper.format_duration(86400)).to eq("1d")
    end

    it "formats over a day as 2d" do
      expect(helper.format_duration(172800)).to eq("2d")
    end
  end
end
