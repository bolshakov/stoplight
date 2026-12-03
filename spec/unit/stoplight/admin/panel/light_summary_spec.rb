# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::LightSummary do
  def light_summary(**overrides)
    described_class.new(
      id: "checkout", name: "checkout", color: Stoplight::Color::RED, lock_state: Stoplight::State::UNLOCKED,
      recovery_scheduled_after: nil, recovery_started_at: nil,
      **overrides
    )
  end

  describe "#recovery_in_seconds" do
    subject(:recovery_in_seconds) { light_summary(recovery_scheduled_after:).recovery_in_seconds }

    context "while the cool-off is still running" do
      let(:recovery_scheduled_after) { Time.now.utc + 54.2 }

      it "rounds the remaining time up so the countdown never reads zero early" do
        Timecop.freeze do
          expect(recovery_in_seconds).to eq(55)
        end
      end
    end

    context "once the cool-off has run out" do
      let(:recovery_scheduled_after) { Time.now.utc - 3 }

      it "reports zero instead of a negative countdown" do
        expect(recovery_in_seconds).to eq(0)
      end
    end

    context "with no recovery scheduled" do
      let(:recovery_scheduled_after) { nil }

      it "reports nothing rather than crash" do
        expect(recovery_in_seconds).to be_nil
      end
    end
  end

  describe "#recovering_for_seconds" do
    subject(:recovering_for_seconds) do
      light_summary(color: Stoplight::Color::YELLOW, recovery_scheduled_after:, recovery_started_at:).recovering_for_seconds
    end

    context "after a call has started the recovery" do
      let(:recovery_scheduled_after) { Time.now.utc - 90 }
      let(:recovery_started_at) { Time.now.utc - 30.9 }

      it "counts from the start of the recovery and floors the elapsed time" do
        Timecop.freeze do
          expect(recovering_for_seconds).to eq(30)
        end
      end
    end

    context "when the cool-off has run out but no call has started the recovery yet" do
      let(:recovery_scheduled_after) { Time.now.utc - 45.9 }
      let(:recovery_started_at) { nil }

      it "counts from the end of the cool-off, when the light turned yellow" do
        Timecop.freeze do
          expect(recovering_for_seconds).to eq(45)
        end
      end
    end

    context "with neither time recorded" do
      let(:recovery_scheduled_after) { nil }
      let(:recovery_started_at) { nil }

      it "reports nothing rather than crash" do
        expect(recovering_for_seconds).to be_nil
      end
    end
  end
end
