# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::LightCounts do
  subject(:call) { described_class.for(lights) }

  def light(color)
    Stoplight::Admin::Panel::LightSummary.new(id: color.to_s, name: color.to_s, color: color, lock_state: Stoplight::State::UNLOCKED, recovery_scheduled_after: nil, recovery_started_at: nil)
  end

  context "when there are no lights" do
    let(:lights) { [] }

    it "returns no counts" do
      expect(call).to eq([])
    end
  end

  context "when there are lights" do
    let(:lights) do
      [
        light(Stoplight::Color::RED),
        light(Stoplight::Color::YELLOW),
        light(Stoplight::Color::GREEN),
        light(Stoplight::Color::GREEN)
      ]
    end

    it "counts and rounds up the percentage for every color" do
      expect(call).to contain_exactly(
        have_attributes(color: Stoplight::Color::RED, count: 1, percentage: 25),
        have_attributes(color: Stoplight::Color::YELLOW, count: 1, percentage: 25),
        have_attributes(color: Stoplight::Color::GREEN, count: 2, percentage: 50)
      )
    end
  end

  context "when a single light would otherwise round down to zero percent" do
    let(:lights) { Array.new(200) { light(Stoplight::Color::GREEN) } << light(Stoplight::Color::RED) }

    it "still reports at least one percent" do
      expect(call).to include(have_attributes(color: Stoplight::Color::RED, count: 1, percentage: 1))
    end
  end

  context "when the exact percentage is not representable in floating point" do
    let(:lights) { Array.new(7) { light(Stoplight::Color::RED) } + Array.new(93) { light(Stoplight::Color::GREEN) } }

    it "rounds up from the exact fraction rather than overshooting" do
      expect(call).to include(have_attributes(color: Stoplight::Color::RED, count: 7, percentage: 7))
    end
  end
end
