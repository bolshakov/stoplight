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

    context "with the consecutive errors strategy while yellow" do
      let(:light) do
        light_detail(
          color: Stoplight::Color::YELLOW,
          traffic_control_name: Stoplight::Domain::TrafficControl::ConsecutiveErrors::NAME.to_s,
          consecutive_errors: 3
        )
      end

      it "reports the failures as not measured" do
        expect(traffic_metric).to eq(
          Stoplight::Admin::Panel::StatTile.new(label: "Failures", value: "—", note: "not measured while recovering")
        )
      end
    end

    context "with the error rate strategy while yellow" do
      let(:light) do
        light_detail(
          color: Stoplight::Color::YELLOW,
          traffic_control_name: Stoplight::Domain::TrafficControl::ErrorRate::NAME.to_s,
          errors: 4, requests: 412
        )
      end

      it "reports the error rate as not measured" do
        expect(traffic_metric).to eq(
          Stoplight::Admin::Panel::StatTile.new(label: "Error rate", value: "—", note: "not measured while recovering")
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
            Stoplight::Admin::Panel::StatTile.new(label: "Last check", value: "45s", note: "ago",
              live: Stoplight::Admin::Panel::LiveDuration.new(seconds: 45, direction: "since", format: "compact"))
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

  describe "#recovery_tile_for" do
    subject(:tile) { helper.recovery_tile_for(light) }

    context "while the cool-off is still running" do
      let(:light) { light_detail(color: Stoplight::Color::RED, recovery_scheduled_after: Time.now.utc + 63) }

      it "counts down to the next probe" do
        Timecop.freeze do
          expect(tile).to eq(
            Stoplight::Admin::Panel::StatTile.new(label: "Recovery in", value: "1m 03s", note: "then one probe is allowed",
              live: Stoplight::Admin::Panel::LiveDuration.new(seconds: 63, direction: "until", format: "countdown"))
          )
        end
      end
    end

    context "once the cool-off has run out" do
      let(:light) { light_detail(color: Stoplight::Color::RED, recovery_scheduled_after: Time.now.utc - 1) }

      it "reports the probe as due without counting" do
        expect(tile).to eq(
          Stoplight::Admin::Panel::StatTile.new(label: "Recovery in", value: "due", note: "next call probes the service")
        )
      end
    end

    context "with no recovery scheduled" do
      let(:light) { light_detail(color: Stoplight::Color::RED, recovery_scheduled_after: nil) }

      it "reports the probe as due without counting" do
        expect(tile).to eq(
          Stoplight::Admin::Panel::StatTile.new(label: "Recovery in", value: "due", note: "next call probes the service")
        )
      end
    end
  end

  describe "#recovery_countdown_for" do
    subject(:countdown) { helper.recovery_countdown_for(light) }

    context "while the cool-off is still running" do
      let(:light) { light_detail(color: Stoplight::Color::RED, recovery_scheduled_after: Time.now.utc + 63) }

      it "counts down the remaining seconds" do
        Timecop.freeze do
          expect(countdown).to eq(Stoplight::Admin::Panel::LiveDuration.new(seconds: 63, direction: "until", format: "countdown"))
        end
      end
    end

    context "once the cool-off has run out" do
      let(:light) { light_detail(color: Stoplight::Color::RED, recovery_scheduled_after: Time.now.utc - 1) }

      it "has nothing left to count down" do
        expect(countdown).to be_nil
      end
    end

    context "with no recovery scheduled" do
      let(:light) { light_detail(color: Stoplight::Color::RED, recovery_scheduled_after: nil) }

      it "has nothing to count down" do
        expect(countdown).to be_nil
      end
    end
  end

  describe "#format_countdown" do
    it "pads seconds under a minute behind a zero minute as 0m 05s" do
      expect(helper.format_countdown(5)).to eq("0m 05s")
    end

    it "formats just under the minute boundary as 0m 59s" do
      expect(helper.format_countdown(59)).to eq("0m 59s")
    end

    it "formats at the minute boundary as 1m 00s" do
      expect(helper.format_countdown(60)).to eq("1m 00s")
    end

    it "formats minutes and seconds as 1m 03s" do
      expect(helper.format_countdown(63)).to eq("1m 03s")
    end

    it "keeps counting in minutes past the hour as 60m 00s" do
      expect(helper.format_countdown(3600)).to eq("60m 00s")
    end
  end

  describe "#removal_refusal_for" do
    subject(:refusal) { helper.removal_refusal_for(light, blocker) }

    context "with a light that ran in the last day" do
      let(:light) { light_detail(last_check_at: Time.now.utc - 180) }
      let(:blocker) { :ran_recently }

      it "says how long ago it ran and what removal is for" do
        expect(refusal).to eq("Ran 3m ago. Remove only lights your code no longer uses.")
      end
    end

    context "with a locked light" do
      let(:light) { light_detail(lock_state: Stoplight::State::LOCKED_GREEN) }
      let(:blocker) { :locked }

      it "asks to unlock it first" do
        expect(refusal).to eq("Locked lights can't be removed. Unlock it first.")
      end
    end

    context "with a red light cooling off" do
      let(:light) do
        light_detail(color: Stoplight::Color::RED, recovery_scheduled_after: Time.now.utc + 86_400 + 600)
      end
      let(:blocker) { :cooling_off }

      it "says how long it stays red and what removal is for" do
        expect(refusal).to eq("Red for another 1d. Remove only lights your code no longer uses.")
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

  describe "#with_query" do
    it "adds the params as a query" do
      expect(helper.with_query("/systems/a/lights", done: "unlocked")).to eq("/systems/a/lights?done=unlocked")
    end

    it "merges the params into a query the URL already has" do
      expect(helper.with_query("/systems/a/lights?color=red", done: "unlocked")).to eq("/systems/a/lights?color=red&done=unlocked")
    end

    it "escapes the params" do
      expect(helper.with_query("/systems/a/lights", done: "a&b=c")).to eq("/systems/a/lights?done=a%26b%3Dc")
    end
  end
end
