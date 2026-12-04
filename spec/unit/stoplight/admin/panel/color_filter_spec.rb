# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel::ColorFilter do
  def light(name, color)
    Stoplight::Admin::Panel::LightSummary.new(id: name, name: name, color: color, lock_state: Stoplight::State::UNLOCKED, recovery_scheduled_after: nil, recovery_started_at: nil)
  end

  let(:red) { light("payments", Stoplight::Color::RED) }
  let(:green) { light("cache", Stoplight::Color::GREEN) }

  describe ".parse" do
    it "picks the color a param names" do
      expect(described_class.parse("red").color).to eq(Stoplight::Color::RED)
    end

    it "ignores a missing param" do
      expect(described_class.parse(nil).color).to be_nil
    end

    it "ignores a param that names no color" do
      expect(described_class.parse("<script>").color).to be_nil
    end

    it "ignores a param that is not a string" do
      expect(described_class.parse(["red"]).color).to be_nil
    end
  end

  describe "#apply" do
    it "keeps only lights of the filtered color" do
      expect(described_class.parse("green").apply([red, green])).to eq([green])
    end

    it "keeps every light when no color is filtered" do
      expect(described_class.parse(nil).apply([red, green])).to eq([red, green])
    end
  end

  describe "#toggle" do
    it "filters by a color that is not active" do
      expect(described_class.parse(nil).toggle(Stoplight::Color::RED).color).to eq(Stoplight::Color::RED)
    end

    it "clears the filter when the color is already active" do
      expect(described_class.parse("red").toggle(Stoplight::Color::RED).color).to be_nil
    end
  end

  describe "#query_string" do
    it "names the filtered color" do
      expect(described_class.parse("yellow").query_string).to eq("?color=yellow")
    end

    it "is empty when no color is filtered" do
      expect(described_class.parse(nil).query_string).to eq("")
    end
  end
end
