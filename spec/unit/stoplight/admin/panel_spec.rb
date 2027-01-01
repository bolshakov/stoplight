# frozen_string_literal: true

RSpec.describe Stoplight::Admin::Panel, :redis, type: %i[request] do
  let(:data_store) { Stoplight::DataStore::Redis.new(redis) }
  let(:system) { Stoplight.register_system(SecureRandom.uuid, data_store:) }
  let(:system_id) { system.config.id }

  before do
    Stoplight.configure(trust_me_im_an_engineer: true) do |config|
      config.data_store = data_store
    end
    Stoplight::Admin.add_system(system)
  end

  after do
    Stoplight::Admin.__stoplight__reset_systems!
  end

  describe "GET /" do
    it "keeps the mount prefix when redirecting to the first system" do
      get "/", {}, "SCRIPT_NAME" => "/stoplights"

      expect(last_response).to be_redirect
      expect(URI(last_response.location).path).to eq("/stoplights/systems/#{system_id}/lights")
    end
  end

  describe "GET /systems/:system_id/lights" do
    it "responds with 404 for a system that is not configured" do
      get "/systems/unknown/lights"

      expect(last_response.status).to eq(404)
    end

    it "lists registered lights by name instead of the empty state" do
      system.register("checkout")

      get "/systems/#{system_id}/lights"

      expect(document.css('[data-role="light-row"]').map { |row| row["data-light"] }).to eq(["checkout"])
      expect(document.css('[data-role="empty-state"]')).to be_empty
    end

    it "does not mark the header as read-only when changes are allowed" do
      get "/systems/#{system_id}/lights"

      expect(document.at_css('header [data-role="read-only-badge"]')).to be_nil
    end

    it "marks a green row" do
      system.register("checkout")

      get "/systems/#{system_id}/lights"

      expect(document.at_css('[data-role="light-row"]')["data-color"]).to eq("green")
    end

    it "marks a red row" do
      light = system.register("checkout", threshold: 1)

      begin
        light.run { raise "boom" }
      rescue
        nil
      end

      get "/systems/#{system_id}/lights"

      expect(document.at_css('[data-role="light-row"]')["data-color"]).to eq("red")
    end

    it "marks a yellow row" do
      allow(Stoplight::Infrastructure::Redis::Storage::Scripting)
        .to receive(:default_scripts_path).and_return(Stoplight::TimeTravel.scripts_path)
      light = system.register("checkout", cool_off_time: 1)

      3.times do
        light.run { raise "boom" }
      rescue
        nil
      end

      Stoplight::TimeTravel.freeze(Time.now + 2) do
        get "/systems/#{system_id}/lights"

        expect(document.at_css('[data-role="light-row"]')["data-color"]).to eq("yellow")
      end
    end

    it "names each row's color for screen readers" do
      system.register("checkout")

      get "/systems/#{system_id}/lights"

      expect(document.at_css('[data-role="light-row"] [role="img"]')["aria-label"]).to eq("green")
    end

    it "puts the light list in a navigation landmark" do
      system.register("checkout")

      get "/systems/#{system_id}/lights"

      expect(document.at_css('nav[aria-label="Lights"] [data-role="light-row"]')).not_to be_nil
    end

    it "marks a locked row" do
      light = system.register("checkout")
      light.lock(Stoplight::Color::GREEN)

      get "/systems/#{system_id}/lights"

      expect(document.at_css('[data-role="light-row"]')["data-locked"]).to eq("true")
    end

    it "shows a lock icon only for a locked row" do
      system.register("checkout").lock(Stoplight::Color::GREEN)
      system.register("reporting")

      get "/systems/#{system_id}/lights"

      expect(document.at_css('[data-role="light-row"][data-light="checkout"] [data-role="lock-icon"]')).not_to be_nil
      expect(document.at_css('[data-role="light-row"][data-light="reporting"] [data-role="lock-icon"]')).to be_nil
    end

    it "shows the first (worst) light in the detail pane" do
      system.register("alpha")
      zulu = system.register("zulu", threshold: 1)

      begin
        zulu.run { raise "boom" }
      rescue
        nil
      end

      get "/systems/#{system_id}/lights"

      expect(document.at_css('[data-role="light-detail"]')["data-light"]).to eq("zulu")
    end

    it "lists only the lights of the requested system" do
      other_system = Stoplight.register_system(SecureRandom.uuid, data_store: data_store)
      Stoplight::Admin.add_system(other_system)
      other_system.register("reporting")
      system.register("checkout")

      get "/systems/#{other_system.config.id}/lights"

      expect(document.css('[data-role="light-row"]').map { |row| row["data-light"] }).to eq(["reporting"])
    end

    it "escapes light names" do
      system.register("<b>checkout</b>")

      get "/systems/#{system_id}/lights"

      expect(last_response.body).not_to include("<b>checkout</b>")
      expect(document.at_css('[data-role="light-row"]').text.strip).to eq("<b>checkout</b>")
    end

    context "when no middleware vets the forwarded host" do
      let(:app) { described_class.new! }

      it "keeps a forwarded host out of the page" do
        get "/systems/#{system_id}/lights", {}, "HTTP_X_FORWARDED_HOST" => %(evil.example"><svg/onload=alert(1)>)

        expect(last_response).to be_ok
        expect(last_response.body).not_to include("onload")
      end
    end

    it "serves every stylesheet and script the page links to" do
      get "/systems/#{system_id}/lights"

      asset_urls = document.css("link[rel=stylesheet]").map { |link| link["href"] } +
        document.css("script[src]").map { |script| script["src"] }

      expect(asset_urls).not_to be_empty
      asset_urls.each do |asset_url|
        uri = URI(asset_url)
        get "#{uri.path}?#{uri.query}"

        expect(last_response.status).to eq(200), "#{asset_url} responded with #{last_response.status}"
      end
    end

    it "keeps Turbo from restoring a cached snapshot with stale live durations on Back" do
      get "/systems/#{system_id}/lights"

      expect(document.at_css('meta[name="turbo-cache-control"]')["content"]).to eq("no-cache")
    end

    it "serves every module the import map names" do
      get "/systems/#{system_id}/lights"

      imports = JSON.parse(document.at_css('script[type="importmap"]').text).fetch("imports")

      expect(imports.keys).to include("@hotwired/stimulus")
      imports.each_value do |module_url|
        uri = URI(module_url)
        get "#{uri.path}?#{uri.query}"

        expect(last_response.status).to eq(200), "#{module_url} responded with #{last_response.status}"
      end
    end

    it "hands a red row's remaining cool-off seconds to the page so its retry keeps counting down" do
      light = system.register("checkout", threshold: 1, cool_off_time: 600)
      begin
        light.run { raise "boom" }
      rescue
        nil
      end

      get "/systems/#{system_id}/lights"

      countdown = document.at_css('[data-role="light-row"] [data-role="subline"] [data-controller="live-duration"]')
      expect(countdown["data-live-duration-seconds-value"].to_i).to be_within(1).of(600)
      expect(countdown["data-live-duration-direction-value"]).to eq("until")
      expect(countdown["data-live-duration-format-value"]).to eq("countdown")
    end

    it "hands a yellow row's elapsed recovery seconds to the page so its probing time keeps counting up" do
      allow(Stoplight::Infrastructure::Redis::Storage::Scripting)
        .to receive(:default_scripts_path).and_return(Stoplight::TimeTravel.scripts_path)
      light = system.register("checkout", threshold: 1, cool_off_time: 10)
      begin
        light.run { raise "boom" }
      rescue
        nil
      end

      Stoplight::TimeTravel.freeze(Time.now + 40) do
        get "/systems/#{system_id}/lights"
      end

      elapsed = document.at_css('[data-role="light-row"] [data-role="subline"] [data-controller="live-duration"]')
      expect(elapsed["data-live-duration-seconds-value"].to_i).to be_within(1).of(30)
      expect(elapsed["data-live-duration-direction-value"]).to eq("since")
      expect(elapsed["data-live-duration-format-value"]).to eq("compact")
    end

    it "marks the list screen inside the frame for a Turbo-Frame request" do
      system.register("beta")

      get "/systems/#{system_id}/lights", {}, "HTTP_TURBO_FRAME" => "light-detail"

      expect(document.at_css('turbo-frame#light-detail [data-screen="list"]')).not_to be_nil
    end
  end

  describe "GET /systems/:system_id/lights/:light_id" do
    it "selects the named light for the detail pane" do
      system.register("alpha")
      system.register("beta")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("beta")}"

      expect(document.at_css('[data-role="light-detail"]')["data-light"]).to eq("beta")
    end

    it "responds with 404 for a light that is not registered" do
      system.register("alpha")

      get "/systems/#{system_id}/lights/unknown"

      expect(last_response.status).to eq(404)
    end

    it "marks the selected light's row as current, and no other row" do
      system.register("alpha")
      system.register("beta")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("beta")}"

      rows = document.css('[data-role="light-row"] a')
      expect(rows.map { |row| row["aria-current"] }).to eq([nil, "page"])
    end

    it "renders only the light-detail frame content, without the page layout, for a Turbo-Frame request" do
      system.register("beta")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("beta")}", {}, "HTTP_TURBO_FRAME" => "light-detail"

      expect(document.at_css('[data-role="light-detail"]')["data-light"]).to eq("beta")
      expect(document.at_css("header")).to be_nil
      expect(document.css("link[rel=stylesheet]")).to be_empty
    end

    it "marks the detail screen and carries its back link inside the frame for a Turbo-Frame request" do
      system.register("beta")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("beta")}", {}, "HTTP_TURBO_FRAME" => "light-detail"

      expect(document.at_css('turbo-frame#light-detail [data-screen="detail"] [data-role="back-to-lights"]')).not_to be_nil
    end

    it "hands the last check's elapsed seconds to the page so it keeps counting up" do
      system.register("checkout").run { :ok }

      Timecop.travel(Time.now + 45) do
        get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"
      end

      value = document.at_css('[data-role="last-check"] [data-role="stat-value"] [data-controller="live-duration"]')
      expect(value["data-live-duration-seconds-value"]).to eq("45")
      expect(value["data-live-duration-direction-value"]).to eq("since")
      expect(value["data-live-duration-format-value"]).to eq("compact")
    end

    it "hands a red light's remaining cool-off seconds to the page so it keeps counting down" do
      light = system.register("checkout", threshold: 1, cool_off_time: 600)
      begin
        light.run { raise "boom" }
      rescue
        nil
      end

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"

      countdown = document.at_css('[data-role="recovery"] [data-role="stat-value"] [data-controller="live-duration"]')
      expect(countdown["data-live-duration-seconds-value"].to_i).to be_within(1).of(600)
      expect(countdown["data-live-duration-direction-value"]).to eq("until")
      expect(countdown["data-live-duration-format-value"]).to eq("countdown")
    end

    it "leaves a last check of never static" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"

      value = document.at_css('[data-role="last-check"] [data-role="stat-value"]')
      expect(value["data-controller"]).to be_nil
      expect(value.at_css("[data-controller]")).to be_nil
    end

    it "describes a green light in Stoplight's own vocabulary, not circuit-breaker terms" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"

      expect(document.at_css(".light-detail-status").text).to include("Green")
      expect(last_response.body).not_to match(/Closed|Circuit/)
    end

    it "describes a locked green light in Stoplight's own vocabulary, not circuit-breaker terms" do
      light = system.register("checkout")
      light.lock(Stoplight::Color::GREEN)

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"

      expect(document.at_css(".light-detail-status").text).to include("Green")
      expect(document.at_css('[data-role="message"]').text).to eq("Light manually locked to green")
      expect(last_response.body).not_to match(/Closed|Circuit/)
    end
  end

  describe "the toast on a light's page" do
    def toast
      document.at_css('[data-role="toast"]')
    end

    def visit_light(name, query)
      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for(name)}", query
    end

    {
      "locked-green" => [Stoplight::Color::GREEN, "checkout locked green"],
      "locked-red" => [Stoplight::Color::RED, "checkout locked red"],
      "unlocked" => [nil, "checkout unlocked"]
    }.each do |code, (lock_color, message)|
      it "says #{message.inspect} for #{code}" do
        light = system.register("checkout")
        light.lock(lock_color) if lock_color

        visit_light("checkout", done: code)

        expect(toast.text.strip).to eq(message)
        expect(toast["role"]).to eq("status")
        expect(toast["data-tone"]).to eq("success")
      end
    end

    it "lets the page script hide it" do
      system.register("checkout")

      visit_light("checkout", done: "unlocked")

      expect(toast["data-controller"]).to eq("toast")
    end

    it "tells the page script which URL params carry it, so it can drop them" do
      system.register("checkout")

      visit_light("checkout", done: "unlocked")

      expect(JSON.parse(toast["data-toast-params-value"])).to eq(%w[done error light])
    end

    it "lets a confirmation hide itself, with nothing to dismiss" do
      system.register("checkout")

      visit_light("checkout", done: "unlocked")

      expect(toast["data-toast-auto-hide-value"]).to eq("true")
      expect(toast.at_css("button")).to be_nil
    end

    it "wires the toast to dismiss itself when the light's frame loads another light" do
      system.register("checkout").lock(Stoplight::Color::GREEN)

      visit_light("checkout", error: "removal-refused")

      expect(toast["data-action"]).to eq("turbo:frame-load@document->toast#dismiss")
    end

    it "keeps an error up until it is dismissed" do
      system.register("checkout").lock(Stoplight::Color::GREEN)

      visit_light("checkout", error: "removal-refused")

      expect(toast["data-toast-auto-hide-value"]).to eq("false")
      dismiss = toast.at_css("button")
      expect(dismiss["type"]).to eq("button")
      expect(dismiss["aria-label"]).to eq("Dismiss")
      expect(dismiss["data-action"]).to eq("toast#dismiss")
    end

    it "renders nothing without a code" do
      system.register("checkout")

      visit_light("checkout", {})

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end

    ["deleted", "<script>alert(1)</script>", "locked-yellow", ""].each do |code|
      it "renders nothing for the unknown code #{code.inspect}" do
        system.register("checkout")

        visit_light("checkout", done: code)

        expect(last_response).to be_ok
        expect(toast).to be_nil
      end
    end

    {
      "locked-green" => nil,
      "locked-red" => Stoplight::Color::GREEN,
      "unlocked" => Stoplight::Color::RED
    }.each do |code, lock_color|
      it "renders nothing for #{code} when the light is #{lock_color ? "locked #{lock_color}" : "unlocked"}" do
        light = system.register("checkout")
        light.lock(lock_color) if lock_color

        visit_light("checkout", done: code)

        expect(last_response).to be_ok
        expect(toast).to be_nil
      end
    end

    it "renders nothing for a code that is not a string" do
      system.register("checkout")

      visit_light("checkout", done: ["unlocked"])

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end

    it "escapes the light's name" do
      system.register("<b>checkout</b>")

      visit_light("<b>checkout</b>", done: "unlocked")

      expect(toast.text.strip).to eq("<b>checkout</b> unlocked")
      expect(toast.at_css("b")).to be_nil
    end

    it "explains in red why a removal was refused" do
      system.register("checkout").lock(Stoplight::Color::GREEN)

      visit_light("checkout", error: "removal-refused")

      expect(toast.text.strip).to eq("Locked lights can't be removed. Unlock it first.")
      expect(toast["role"]).to eq("alert")
      expect(toast["data-tone"]).to eq("error")
    end

    it "explains a refusal from the light's current state, not from when it was refused" do
      allow(Stoplight::Infrastructure::Redis::Storage::Scripting)
        .to receive(:default_scripts_path).and_return(Stoplight::TimeTravel.scripts_path)
      Stoplight::TimeTravel.freeze(Time.now - 300) do
        system.register("checkout").run { :ok }
      end

      visit_light("checkout", error: "removal-refused")

      expect(toast.text.strip).to eq("Ran 5m ago. Remove only lights your code no longer uses.")
    end

    it "renders nothing for a refused removal that would no longer be refused" do
      system.register("checkout")

      visit_light("checkout", error: "removal-refused")

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end

    it "renders no read-only explanation on a light's page once the panel accepts changes" do
      system.register("checkout")

      visit_light("checkout", error: "read-only")

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end

    it "is left out of a Turbo-Frame response" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}", {done: "unlocked"}, "HTTP_TURBO_FRAME" => "light-detail"

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end
  end

  describe "the toast on the lights page" do
    def toast
      document.at_css('[data-role="toast"]')
    end

    it "says a light was removed once it is gone" do
      system.register("payments")

      get "/systems/#{system_id}/lights", done: "removed", light: Stoplight::Domain::Id.for("checkout")

      expect(toast.text.strip).to eq("Light removed")
      expect(toast["data-tone"]).to eq("success")
    end

    it "says a light was removed even when no lights are left" do
      get "/systems/#{system_id}/lights", done: "removed", light: Stoplight::Domain::Id.for("checkout")

      expect(document.at_css('[data-role="empty-state"]')).not_to be_nil
      expect(toast.text.strip).to eq("Light removed")
    end

    it "renders nothing for a removal of a light that is still registered" do
      system.register("payments")

      get "/systems/#{system_id}/lights", done: "removed", light: Stoplight::Domain::Id.for("payments")

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end

    [nil, "", ["abc"]].each do |light|
      it "renders nothing for a removal with the light #{light.inspect}" do
        get "/systems/#{system_id}/lights", {done: "removed", light:}.compact

        expect(last_response).to be_ok
        expect(toast).to be_nil
      end
    end

    def register_red(name)
      system.register(name, threshold: 1).tap do |light|
        light.run { raise "boom" }
      rescue
        nil
      end
    end

    it "says broken lights were locked green once none is left" do
      register_red("payments").lock(Stoplight::Color::GREEN)
      register_red("billing").lock(Stoplight::Color::RED)

      get "/systems/#{system_id}/lights", done: "locked-all"

      expect(toast.text.strip).to eq("Broken lights locked green")
      expect(toast["data-tone"]).to eq("success")
    end

    it "renders nothing for locked-all when no light is locked green" do
      system.register("payments")

      get "/systems/#{system_id}/lights", done: "locked-all"

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end

    it "says when no light needed locking" do
      system.register("payments")

      get "/systems/#{system_id}/lights", done: "nothing-to-lock"

      expect(toast.text.strip).to eq("No lights needed locking")
    end

    %w[locked-all nothing-to-lock].each do |code|
      it "renders nothing for #{code} while a broken light is still unlocked" do
        register_red("payments")

        get "/systems/#{system_id}/lights", done: code

        expect(last_response).to be_ok
        expect(toast).to be_nil
      end
    end

    it "renders no read-only explanation once the panel accepts changes" do
      get "/systems/#{system_id}/lights", error: "read-only"

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end

    it "renders nothing for a code that belongs to a light's page" do
      system.register("checkout")

      get "/systems/#{system_id}/lights", done: "unlocked"

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end

    it "renders nothing for a removal shown on a light's page" do
      system.register("payments")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("payments")}", done: "removed", light: Stoplight::Domain::Id.for("checkout")

      expect(last_response).to be_ok
      expect(toast).to be_nil
    end
  end

  describe "the actions menu" do
    let(:light_id) { Stoplight::Domain::Id.for("checkout") }

    def actions
      document.at_css('[data-role="light-detail"] [data-role="actions"]')
    end

    def control_labels
      actions.css("[data-control]").map { |control| control["data-control"] }
    end

    def control_form(label)
      actions.at_css(%([data-control="#{label}"])).ancestors("form").first
    end

    def control(label)
      actions.at_css(%([data-control="#{label}"]))
    end

    def submit(button)
      form = button.ancestors("form").first
      fields = form.css("input[name]").to_h { |input| [input["name"], input["value"]] }
      method = button["formmethod"] || form["method"]
      return if method == "dialog"

      public_send(method, form["action"], fields)
    end

    def availability
      actions.css("[data-control]").to_h do |control|
        [control["data-control"], control.to_h.slice("disabled", "aria-disabled", "title")]
      end
    end

    it "lists every action in a fixed order, whatever the light's lock" do
      system.register("checkout")
      system.register("payments").lock(Stoplight::Color::GREEN)
      system.register("search").lock(Stoplight::Color::RED)

      orders = %w[checkout payments search].map do |name|
        get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for(name)}"
        control_labels
      end

      expect(orders).to all(eq(["Unlock", "Lock Red", "Lock Green", "Remove"]))
    end

    it "disables Unlock on an unlocked light and says why" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{light_id}"

      expect(availability).to eq(
        "Unlock" => {"disabled" => "", "aria-disabled" => "true", "title" => "Not locked"},
        "Lock Red" => {},
        "Lock Green" => {},
        "Remove" => {}
      )
    end

    it "disables Lock Green on a light locked green and says why" do
      system.register("checkout").lock(Stoplight::Color::GREEN)

      get "/systems/#{system_id}/lights/#{light_id}"

      expect(availability.slice("Unlock", "Lock Red", "Lock Green")).to eq(
        "Unlock" => {},
        "Lock Red" => {},
        "Lock Green" => {"disabled" => "", "aria-disabled" => "true", "title" => "Already locked green"}
      )
    end

    it "disables Lock Red on a light locked red and says why" do
      system.register("checkout").lock(Stoplight::Color::RED)

      get "/systems/#{system_id}/lights/#{light_id}"

      expect(availability.slice("Unlock", "Lock Red", "Lock Green")).to eq(
        "Unlock" => {},
        "Lock Red" => {"disabled" => "", "aria-disabled" => "true", "title" => "Already locked red"},
        "Lock Green" => {}
      )
    end

    it "shows a decorative icon in every control" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{light_id}"

      icons = actions.css("[data-control]").map { |control| control.at_css("svg") }
      expect(icons.size).to eq(4)
      expect(icons.map { |icon| icon&.[]("aria-hidden") }).to all(eq("true"))
    end

    it "locks the light green when Lock Green is clicked" do
      light = system.register("checkout")
      get "/systems/#{system_id}/lights/#{light_id}"

      submit(control("Lock Green"))

      expect(light.state).to eq(Stoplight::State::LOCKED_GREEN)
    end

    it "locks the light red when Lock Red is clicked" do
      light = system.register("checkout")
      get "/systems/#{system_id}/lights/#{light_id}"

      submit(control("Lock Red"))

      expect(light.state).to eq(Stoplight::State::LOCKED_RED)
    end

    it "unlocks the light when Unlock is clicked" do
      light = system.register("checkout")
      light.lock(Stoplight::Color::RED)
      get "/systems/#{system_id}/lights/#{light_id}"

      submit(control("Unlock"))

      expect(light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "navigates the whole page from every form" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{light_id}"

      forms = actions.css("form")
      expect(forms.size).to eq(4)
      expect(forms.map { |form| form["data-turbo-frame"] }).to all(eq("_top"))
    end

    it "keeps the mount prefix in its form actions" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{light_id}", {}, "SCRIPT_NAME" => "/stoplights"

      expect(control_form("Lock Green")["action"]).to eq("/stoplights/systems/#{system_id}/lights/#{light_id}/lock")
    end

    it "disables Remove on a light that ran in the last day and says why" do
      allow(Stoplight::Infrastructure::Redis::Storage::Scripting)
        .to receive(:default_scripts_path).and_return(Stoplight::TimeTravel.scripts_path)
      Stoplight::TimeTravel.freeze(Time.now - 180) { system.register("checkout").run { :ok } }

      get "/systems/#{system_id}/lights/#{light_id}"

      expect(control("Remove").to_h.slice("disabled", "aria-disabled", "title")).to eq(
        "disabled" => "", "aria-disabled" => "true", "title" => "Ran 3m ago. Remove only lights your code no longer uses."
      )
      expect(actions.at_css('[data-role="confirm-removal"]')["disabled"]).not_to be_nil
    end

    it "disables Remove on a locked light and says why" do
      system.register("checkout").lock(Stoplight::Color::GREEN)

      get "/systems/#{system_id}/lights/#{light_id}"

      expect(control("Remove").to_h.slice("disabled", "aria-disabled", "title")).to eq(
        "disabled" => "", "aria-disabled" => "true", "title" => "Locked lights can't be removed. Unlock it first."
      )
      expect(actions.at_css('[data-role="confirm-removal"]')["disabled"]).not_to be_nil
    end

    it "disables Remove on a red light whose cool-off has not ended and says why" do
      light = system.register("checkout", threshold: 1, cool_off_time: 2 * 86_400 + 3600)
      begin
        light.run { raise "boom" }
      rescue
        nil
      end

      get "/systems/#{system_id}/lights/#{light_id}"

      expect(control("Remove").to_h.slice("disabled", "aria-disabled", "title")).to eq(
        "disabled" => "", "aria-disabled" => "true", "title" => "Red for another 2d. Remove only lights your code no longer uses."
      )
      expect(actions.at_css('[data-role="confirm-removal"]')["disabled"]).not_to be_nil
    end

    it "enables Remove on a light idle for a day" do
      allow(Stoplight::Infrastructure::Redis::Storage::Scripting)
        .to receive(:default_scripts_path).and_return(Stoplight::TimeTravel.scripts_path)
      Stoplight::TimeTravel.freeze(Time.now - 86_400) { system.register("checkout").run { :ok } }

      get "/systems/#{system_id}/lights/#{light_id}"

      expect(control("Remove").to_h.slice("disabled", "aria-disabled", "title")).to be_empty
    end

    it "leaves every control but Unlock enabled on an unlocked light when changes are allowed" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{light_id}"

      controls = actions.css('[data-control]:not([data-control="Unlock"])') + actions.css('[data-role="confirm-removal"]')
      expect(controls.size).to eq(4)
      expect(controls.map { |control| control.to_h.slice("disabled", "aria-disabled", "title") }).to all(be_empty)
    end

    describe "removal" do
      def removal_dialog
        actions.at_css('[data-light-actions-target="removal"]')
      end

      it "opens the confirmation dialog instead of submitting" do
        system.register("checkout")

        get "/systems/#{system_id}/lights/#{light_id}"

        remove = actions.at_css('[data-control="Remove"]')
        expect(remove["type"]).to eq("button")
        expect(remove["data-action"]).to eq("light-actions#confirmRemoval")
        expect(removal_dialog.name).to eq("dialog")
      end

      it "wires the dialog's close event to focusing the menu toggle" do
        system.register("checkout")

        get "/systems/#{system_id}/lights/#{light_id}"

        expect(removal_dialog["data-action"]).to eq("close->light-actions#focusMenuToggle")
        expect(actions.at_css('[data-light-actions-target="menuToggle"]').name).to eq("summary")
      end

      it "removes the light when the removal is confirmed" do
        system.register("checkout")
        get "/systems/#{system_id}/lights/#{light_id}"

        submit(removal_dialog.at_css('[data-role="confirm-removal"]'))

        expect(system.__stoplight__registry.config_for(light_id)).to be_nil
      end

      it "keeps the light when the removal is cancelled" do
        system.register("checkout")
        get "/systems/#{system_id}/lights/#{light_id}"

        submit(removal_dialog.at_css('[data-role="removal-form"] button[formmethod="dialog"]'))

        expect(system.__stoplight__registry.config_for(light_id)).not_to be_nil
      end

      it "closes the dialog from every other button instead of sending the DELETE" do
        system.register("checkout")

        get "/systems/#{system_id}/lights/#{light_id}"

        other_buttons = removal_dialog.css('[data-role="removal-form"] button:not([data-role="confirm-removal"])')
        expect(other_buttons).not_to be_empty
        expect(other_buttons.map { |button| button["formmethod"] }).to all(eq("dialog"))
      end

      it "says removal is for lights the code no longer uses, and that they come back if registered again" do
        system.register("checkout")

        get "/systems/#{system_id}/lights/#{light_id}"

        expect(removal_dialog.at_css("p").text.strip).to eq(
          "For lights your code no longer uses. Its stored state and metrics are discarded. " \
          "If your code registers it again, it reappears with a clean history."
        )
      end

      it "names the light it will remove, escaped" do
        system.register("<b>checkout</b>")

        get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("<b>checkout</b>")}"

        expect(removal_dialog.text).to include("<b>checkout</b>")
        expect(last_response.body).not_to include("<b>checkout</b>")
      end

      it "lets a lock submit without confirmation" do
        system.register("checkout")

        get "/systems/#{system_id}/lights/#{light_id}"

        lock_red = actions.at_css('[data-control="Lock Red"]')
        expect(lock_red["type"]).to eq("submit")
        expect(lock_red["data-action"]).to be_nil
      end
    end
  end

  describe "filtering by color on a system with no lights" do
    it "explains that no lights exist rather than that none match" do
      get "/systems/#{system_id}/lights", color: "red"

      expect(last_response).to be_ok
      expect(last_response.body).to include("No lights found")
      expect(document.at_css('[data-role="no-match"]')).to be_nil
    end
  end

  describe "filtering by color" do
    def register_red(name)
      light = system.register(name, threshold: 1)
      light.run { raise "boom" }
    rescue
      light
    end

    def listed_names
      document.css('[data-role="light-row"]').map { |row| row["data-light"] }
    end

    before do
      system.register("alpha")
      register_red("zulu")
    end

    it "selects the first light of the filtered color" do
      get "/systems/#{system_id}/lights", color: "green"

      expect(listed_names).to eq(["alpha"])
      expect(document.at_css('[data-role="light-detail"]')["data-light"]).to eq("alpha")
    end

    it "still shows the first light in the detail pane when nothing matches" do
      get "/systems/#{system_id}/lights", color: "yellow"

      expect(listed_names).to be_empty
      expect(document.at_css('[data-role="no-match"]')).not_to be_nil
      expect(document.at_css('[data-role="light-detail"]')["data-light"]).to eq("zulu")
    end

    it "ignores a value that names no color, without echoing it" do
      get "/systems/#{system_id}/lights", color: "<script>alert(1)</script>"

      expect(last_response).to be_ok
      expect(last_response.body).not_to include("alert(1)")
      expect(listed_names).to eq(%w[zulu alpha])
      expect(document.at_css('[data-role="all-count"]')["aria-current"]).to eq("true")
    end

    it "ignores a value that is not a string" do
      get "/systems/#{system_id}/lights", color: ["red"]

      expect(last_response).to be_ok
      expect(listed_names).to eq(%w[zulu alpha])
    end
  end

  describe "PATCH /systems/:system_id/lights/:light_id/lock" do
    let!(:light) { system.register("checkout") }
    let(:light_id) { Stoplight::Domain::Id.for("checkout") }

    it "locks the light green and redirects back to the light, so it stays selected" do
      patch "/systems/#{system_id}/lights/#{light_id}/lock", color: "green"

      expect(light.state).to eq(Stoplight::State::LOCKED_GREEN)
      expect(last_response.status).to eq(303)
      expect(URI(last_response.location).path).to eq("/systems/#{system_id}/lights/#{light_id}")
    end

    it "keeps the mount prefix and carries only what was done, no color filter, when redirecting back to the light" do
      patch "/systems/#{system_id}/lights/#{light_id}/lock", {color: "green"}, "SCRIPT_NAME" => "/stoplights"

      location = URI(last_response.location)
      expect(location.path).to eq("/stoplights/systems/#{system_id}/lights/#{light_id}")
      expect(location.query).to eq("done=locked-green")
    end

    it "locks the light red" do
      patch "/systems/#{system_id}/lights/#{light_id}/lock", color: "red"

      expect(light.state).to eq(Stoplight::State::LOCKED_RED)
    end

    it "says the light was locked red when redirecting back to it" do
      patch "/systems/#{system_id}/lights/#{light_id}/lock", color: "red"

      expect(URI(last_response.location).query).to eq("done=locked-red")
    end

    it "refuses yellow with 400 and leaves the light unlocked" do
      patch "/systems/#{system_id}/lights/#{light_id}/lock", color: "yellow"

      expect(last_response.status).to eq(400)
      expect(light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "refuses a missing color with 400" do
      patch "/systems/#{system_id}/lights/#{light_id}/lock"

      expect(last_response.status).to eq(400)
      expect(light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "refuses a color that is not a string with 400" do
      patch "/systems/#{system_id}/lights/#{light_id}/lock", color: ["red"]

      expect(last_response.status).to eq(400)
      expect(light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "responds with 404 for a light that does not exist" do
      patch "/systems/#{system_id}/lights/does-not-exist/lock", color: "green"

      expect(last_response.status).to eq(404)
    end

    it "responds with 404 for a system that is not configured" do
      patch "/systems/unknown/lights/#{light_id}/lock", color: "green"

      expect(last_response.status).to eq(404)
    end

    it "responds with 404 for a light that does not exist even when the color is invalid" do
      patch "/systems/#{system_id}/lights/does-not-exist/lock", color: "yellow"

      expect(last_response.status).to eq(404)
    end

    it "responds with 404 for a system that is not configured even when the color is invalid" do
      patch "/systems/unknown/lights/#{light_id}/lock", color: "yellow"

      expect(last_response.status).to eq(404)
    end

    it "cannot lock a light through another system" do
      other_system = Stoplight.register_system(SecureRandom.uuid, data_store: data_store)
      Stoplight::Admin.add_system(other_system)

      patch "/systems/#{other_system.config.id}/lights/#{light_id}/lock", color: "green"

      expect(last_response.status).to eq(404)
      expect(light.state).to eq(Stoplight::State::UNLOCKED)
    end
  end

  describe "PATCH /systems/:system_id/lights/:light_id/unlock" do
    let!(:light) { system.register("checkout") }
    let(:light_id) { Stoplight::Domain::Id.for("checkout") }

    it "unlocks the light and redirects back to the light, so it stays selected" do
      light.lock(Stoplight::Color::RED)

      patch "/systems/#{system_id}/lights/#{light_id}/unlock"

      expect(light.state).to eq(Stoplight::State::UNLOCKED)
      expect(last_response.status).to eq(303)
      expect(URI(last_response.location).path).to eq("/systems/#{system_id}/lights/#{light_id}")
    end

    it "keeps the mount prefix and carries only what was done, no color filter, when redirecting back to the light" do
      light.lock(Stoplight::Color::RED)

      patch "/systems/#{system_id}/lights/#{light_id}/unlock", {}, "SCRIPT_NAME" => "/stoplights"

      location = URI(last_response.location)
      expect(location.path).to eq("/stoplights/systems/#{system_id}/lights/#{light_id}")
      expect(location.query).to eq("done=unlocked")
    end

    it "responds with 404 for a light that does not exist" do
      patch "/systems/#{system_id}/lights/does-not-exist/unlock"

      expect(last_response.status).to eq(404)
    end

    it "cannot unlock a light through another system" do
      other_system = Stoplight.register_system(SecureRandom.uuid, data_store: data_store)
      Stoplight::Admin.add_system(other_system)
      light.lock(Stoplight::Color::RED)

      patch "/systems/#{other_system.config.id}/lights/#{light_id}/unlock"

      expect(last_response.status).to eq(404)
      expect(light.state).to eq(Stoplight::State::LOCKED_RED)
    end

    it "responds with 404 for a system that is not configured" do
      patch "/systems/unknown/lights/#{light_id}/unlock"

      expect(last_response.status).to eq(404)
    end
  end

  describe "PATCH /systems/:system_id/lights/lock-all" do
    def register_red(name, in_system: system)
      in_system.register(name, threshold: 1).tap do |light|
        light.run { raise "boom" }
      rescue
        nil
      end
    end

    before do
      allow(Stoplight::Infrastructure::Redis::Storage::Scripting)
        .to receive(:default_scripts_path).and_return(Stoplight::TimeTravel.scripts_path)
    end

    let!(:red_light) { register_red("payments") }

    it "locks a red light green and redirects to the lights page" do
      patch "/systems/#{system_id}/lights/lock-all", color: "green"

      expect(red_light.state).to eq(Stoplight::State::LOCKED_GREEN)
      expect(last_response.status).to eq(303)
      expect(URI(last_response.location).path).to eq("/systems/#{system_id}/lights")
    end

    it "says it locked broken lights when redirecting" do
      patch "/systems/#{system_id}/lights/lock-all", color: "green"

      expect(URI(last_response.location).query).to eq("done=locked-all")
    end

    it "says it locked none when no light is red or yellow" do
      red_light.lock(Stoplight::Color::GREEN)

      patch "/systems/#{system_id}/lights/lock-all", color: "green"

      expect(URI(last_response.location).query).to eq("done=nothing-to-lock")
    end

    it "locks a yellow light green" do
      yellow_light = system.register("search", threshold: 1, cool_off_time: 1)
      begin
        yellow_light.run { raise "boom" }
      rescue
        nil
      end

      Stoplight::TimeTravel.freeze(Time.now + 2) do
        expect(yellow_light.color).to eq(Stoplight::Color::YELLOW)

        patch "/systems/#{system_id}/lights/lock-all", color: "green"
      end

      expect(yellow_light.state).to eq(Stoplight::State::LOCKED_GREEN)
    end

    it "leaves a green light unlocked" do
      green_light = system.register("reporting")

      patch "/systems/#{system_id}/lights/lock-all", color: "green"

      expect(green_light.state).to eq(Stoplight::State::UNLOCKED)
      expect(red_light.state).to eq(Stoplight::State::LOCKED_GREEN)
    end

    it "leaves a light locked red as it is" do
      locked_light = system.register("billing")
      locked_light.lock(Stoplight::Color::RED)

      patch "/systems/#{system_id}/lights/lock-all", color: "green"

      expect(locked_light.state).to eq(Stoplight::State::LOCKED_RED)
      expect(red_light.state).to eq(Stoplight::State::LOCKED_GREEN)
    end

    it "leaves a light locked green as it is" do
      locked_light = system.register("billing")
      locked_light.lock(Stoplight::Color::GREEN)

      patch "/systems/#{system_id}/lights/lock-all", color: "green"

      expect(locked_light.state).to eq(Stoplight::State::LOCKED_GREEN)
      expect(red_light.state).to eq(Stoplight::State::LOCKED_GREEN)
    end

    it "refuses red with 400 and changes nothing" do
      patch "/systems/#{system_id}/lights/lock-all", color: "red"

      expect(last_response.status).to eq(400)
      expect(red_light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "refuses yellow with 400 and changes nothing" do
      patch "/systems/#{system_id}/lights/lock-all", color: "yellow"

      expect(last_response.status).to eq(400)
      expect(red_light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "refuses a missing color with 400 and changes nothing" do
      patch "/systems/#{system_id}/lights/lock-all"

      expect(last_response.status).to eq(400)
      expect(red_light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "refuses a color that is not a string with 400 and changes nothing" do
      patch "/systems/#{system_id}/lights/lock-all", color: ["green"]

      expect(last_response.status).to eq(400)
      expect(red_light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "responds with 404 for a system that is not configured" do
      patch "/systems/unknown/lights/lock-all", color: "green"

      expect(last_response.status).to eq(404)
    end

    it "responds with 404 for a system that is not configured even when the color is invalid" do
      patch "/systems/unknown/lights/lock-all", color: "red"

      expect(last_response.status).to eq(404)
    end

    it "leaves a red light in another system unlocked" do
      other_system = Stoplight.register_system(SecureRandom.uuid, data_store: data_store)
      Stoplight::Admin.add_system(other_system)
      other_red_light = register_red("payments", in_system: other_system)

      patch "/systems/#{system_id}/lights/lock-all", color: "green"

      expect(red_light.state).to eq(Stoplight::State::LOCKED_GREEN)
      expect(other_red_light.state).to eq(Stoplight::State::UNLOCKED)
      expect(other_red_light.color).to eq(Stoplight::Color::RED)
    end
  end

  describe "DELETE /systems/:system_id/lights/:light_id" do
    let!(:light) do
      allow(Stoplight::Infrastructure::Redis::Storage::Scripting)
        .to receive(:default_scripts_path).and_return(Stoplight::TimeTravel.scripts_path)

      Stoplight::TimeTravel.freeze(Time.now - last_ran_ago) do
        system.register("checkout", threshold: 1, cool_off_time:).tap do |light|
          light.run { raise "boom" }
        rescue
          nil
        end
      end
    end
    let(:last_ran_ago) { 86_400 }
    let(:cool_off_time) { 60 }
    let(:light_id) { Stoplight::Domain::Id.for("checkout") }

    it "redirects to the lights page" do
      delete "/systems/#{system_id}/lights/#{light_id}"

      expect(last_response.status).to eq(303)
      expect(URI(last_response.location).path).to eq("/systems/#{system_id}/lights")
    end

    it "says a light was removed in the redirect" do
      delete "/systems/#{system_id}/lights/#{light_id}"

      expect(URI(last_response.location).query).to eq("done=removed&light=#{light_id}")
    end

    it "leaves other lights alone" do
      other_light = system.register("payments", threshold: 1)
      begin
        other_light.run { raise "boom" }
      rescue
        nil
      end

      delete "/systems/#{system_id}/lights/#{light_id}"

      expect(last_response.status).to eq(303)
      expect(system.__stoplight__registry.config_for(light_id)).to be_nil

      other_config = Stoplight::Admin::ConfigRegistry.new(registry: system.__stoplight__registry, system_config: system.config).find_by_id(Stoplight::Domain::Id.for("payments"))
      expect(other_config).not_to be_nil
      expect(other_light.color).to eq(Stoplight::Color::RED)
      expect(system.__stoplight__storage.metrics_snapshot(other_config)).to have_attributes(consecutive_errors: 1)
    end

    it "unregisters the light" do
      delete "/systems/#{system_id}/lights/#{light_id}"

      expect(system.__stoplight__registry.config_for(light_id)).to be_nil
    end

    it "discards the light's stored state and metrics" do
      stored_config = Stoplight::Admin::ConfigRegistry.new(registry: system.__stoplight__registry, system_config: system.config).find_by_id(light_id)

      delete "/systems/#{system_id}/lights/#{light_id}"

      storage = system.__stoplight__storage
      expect(storage.state_snapshot(stored_config).color).to eq(Stoplight::Color::GREEN)
      expect(storage.metrics_snapshot(stored_config)).to have_attributes(consecutive_errors: 0, last_error: nil)
    end

    it "refuses a locked light with 409, says why, and keeps the lock" do
      light.lock(Stoplight::Color::RED)

      delete "/systems/#{system_id}/lights/#{light_id}"

      expect(last_response.status).to eq(409)
      expect(last_response.body).to eq("Locked lights can't be removed. Unlock it first.")
      expect(system.__stoplight__registry.config_for(light_id)).not_to be_nil
      expect(light.state).to eq(Stoplight::State::LOCKED_RED)
    end

    it "forgets a light that was registered but never run" do
      system.register("reporting")

      delete "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("reporting")}"

      expect(last_response.status).to eq(303)
      expect(system.__stoplight__registry.config_for(Stoplight::Domain::Id.for("reporting"))).to be_nil
    end

    it "responds with 404 for a light that does not exist" do
      delete "/systems/#{system_id}/lights/does-not-exist"

      expect(last_response.status).to eq(404)
    end

    it "responds with 404 for a system that is not configured" do
      delete "/systems/unknown/lights/#{light_id}"

      expect(last_response.status).to eq(404)
    end

    it "cannot remove a light through another system" do
      other_system = Stoplight.register_system(SecureRandom.uuid, data_store: data_store)
      Stoplight::Admin.add_system(other_system)

      delete "/systems/#{other_system.config.id}/lights/#{light_id}"

      expect(last_response.status).to eq(404)
      expect(system.__stoplight__registry.config_for(light_id)).not_to be_nil
      expect(light.color).to eq(Stoplight::Color::YELLOW)
    end

    context "with a locked light, from a browser" do
      before { light.lock(Stoplight::Color::RED) }

      it "sends the browser back to the light to say why, and keeps the light" do
        delete "/systems/#{system_id}/lights/#{light_id}", {}, "HTTP_ACCEPT" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml"

        expect(last_response.status).to eq(303)
        location = URI(last_response.location)
        expect(location.path).to eq("/systems/#{system_id}/lights/#{light_id}")
        expect(location.query).to eq("error=removal-refused")
        expect(system.__stoplight__registry.config_for(light_id)).not_to be_nil
        expect(light.state).to eq(Stoplight::State::LOCKED_RED)
      end

      it "answers a client that accepts anything with the plain 409" do
        delete "/systems/#{system_id}/lights/#{light_id}", {}, "HTTP_ACCEPT" => "*/*"

        expect(last_response.status).to eq(409)
        expect(last_response.body).to eq("Locked lights can't be removed. Unlock it first.")
      end
    end

    context "with a red light whose cool-off has not ended" do
      let(:cool_off_time) { 2 * 86_400 + 3600 }

      it "refuses with 409, says why, and keeps the light" do
        delete "/systems/#{system_id}/lights/#{light_id}"

        expect(last_response.status).to eq(409)
        expect(last_response.body).to eq("Red for another 1d. Remove only lights your code no longer uses.")
        expect(system.__stoplight__registry.config_for(light_id)).not_to be_nil
        expect(light.color).to eq(Stoplight::Color::RED)
      end
    end

    context "with a light that ran in the last day" do
      let(:last_ran_ago) { 180 }

      it "refuses with 409 and says why" do
        delete "/systems/#{system_id}/lights/#{light_id}"

        expect(last_response.status).to eq(409)
        expect(last_response.body).to eq("Ran 3m ago. Remove only lights your code no longer uses.")
      end

      it "keeps the light's registration and data" do
        stored_config = Stoplight::Admin::ConfigRegistry.new(registry: system.__stoplight__registry, system_config: system.config).find_by_id(light_id)

        delete "/systems/#{system_id}/lights/#{light_id}"

        expect(system.__stoplight__registry.config_for(light_id)).not_to be_nil
        expect(light.color).to eq(Stoplight::Color::YELLOW)
        expect(system.__stoplight__storage.metrics_snapshot(stored_config)).to have_attributes(consecutive_errors: 1)
      end
    end
  end

  describe "read-only mode" do
    around do |example|
      Stoplight::Admin.configure { |config| config.read_only = true }
      example.run
      Stoplight::Admin.configure { |config| config.read_only = false }
    end

    %i[post put patch delete].each do |verb|
      it "refuses #{verb.upcase} even on paths it does not route" do
        public_send(verb, "/systems/#{system_id}/lights")

        expect(last_response.status).to eq(403)
      end
    end

    it "read-only refuses before any removal blocker" do
      system.register("checkout").run { :ok }

      delete "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"

      expect(last_response.status).to eq(403)
      expect(last_response.body).to include("running in read-only mode")
    end

    it "refuses to lock a light and says the panel is read-only" do
      light = system.register("checkout")

      patch "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}/lock", color: "green"

      expect(last_response.status).to eq(403)
      expect(last_response.body).to include("running in read-only mode")
      expect(light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "refuses to unlock a light" do
      light = system.register("checkout")
      light.lock(Stoplight::Color::RED)

      patch "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}/unlock"

      expect(last_response.status).to eq(403)
      expect(light.state).to eq(Stoplight::State::LOCKED_RED)
    end

    it "refuses to lock all lights" do
      light = system.register("checkout", threshold: 1)
      begin
        light.run { raise "boom" }
      rescue
        nil
      end

      patch "/systems/#{system_id}/lights/lock-all", color: "green"

      expect(last_response.status).to eq(403)
      expect(light.state).to eq(Stoplight::State::UNLOCKED)
    end

    it "refuses to remove a light" do
      light = system.register("checkout", threshold: 1)
      begin
        light.run { raise "boom" }
      rescue
        nil
      end

      delete "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"

      expect(last_response.status).to eq(403)
      expect(system.__stoplight__registry.config_for(Stoplight::Domain::Id.for("checkout"))).not_to be_nil
      expect(light.color).to eq(Stoplight::Color::RED)
    end

    context "from a browser" do
      let(:browser) { {"HTTP_ACCEPT" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml"} }
      let(:light_id) { Stoplight::Domain::Id.for("checkout") }
      let(:light_page) { "http://localhost/systems/#{system_id}/lights/#{light_id}" }

      def toast
        document.at_css('[data-role="toast"]')
      end

      def lock_from(referer, env = {})
        patch "/systems/#{system_id}/lights/#{light_id}/lock", {color: "green"}, browser.merge("HTTP_REFERER" => referer).merge(env)
      end

      it "sends a write back to the page it came from to say why" do
        light = system.register("checkout")

        lock_from("#{light_page}?color=red")

        expect(last_response.status).to eq(303)
        expect(last_response.location).to eq("#{light_page}?color=red&error=read-only")
        expect(light.state).to eq(Stoplight::State::UNLOCKED)
      end

      it "drops a toast the page was already showing" do
        lock_from("#{light_page}?done=unlocked&light=abc&error=removal-refused")

        expect(last_response.location).to eq("#{light_page}?error=read-only")
      end

      it "sends a write back to a page under the mount path" do
        lock_from("http://localhost/stoplights/systems/#{system_id}/lights", "SCRIPT_NAME" => "/stoplights")

        expect(last_response.status).to eq(303)
        expect(last_response.location).to eq("http://localhost/stoplights/systems/#{system_id}/lights?error=read-only")
      end

      it "sends a write to a light that does not exist back to the page it came from" do
        patch "/systems/#{system_id}/lights/does-not-exist/lock", {color: "green"}, browser.merge("HTTP_REFERER" => light_page)

        expect(last_response.status).to eq(303)
        expect(last_response.location).to eq("#{light_page}?error=read-only")
      end

      {
        "another host" => "http://elsewhere.example/stoplights/systems/x/lights",
        "another port" => "http://localhost:8080/stoplights/systems/x/lights",
        "another scheme" => "https://localhost/stoplights/systems/x/lights",
        "a page outside the mount path" => "http://localhost/admin/systems/x/lights",
        "a page whose path only starts like the mount path" => "http://localhost/stoplightsx/systems/x/lights",
        "something that is not a URL" => "http://exa mple.org/%%",
        "a URL with a raw backslash in its path" => "http://localhost/\\elsewhere.example/lights",
        "a URL whose query cannot be parsed" => "http://localhost/stoplights/systems/x/lights?a=%",
        "a relative URL" => "/stoplights/systems/x/lights"
      }.each do |description, referer|
        it "refuses a write from #{description} with a plain 403" do
          lock_from(referer, "SCRIPT_NAME" => "/stoplights")

          expect(last_response.status).to eq(403)
          expect(last_response.body).to eq("Stoplight Admin is running in read-only mode.")
        end
      end

      it "refuses a write from a page whose path could be read as another host with a plain 403" do
        lock_from("http://localhost//elsewhere.example/lights")

        expect(last_response.status).to eq(403)
      end

      it "refuses a write with no page to go back to with a plain 403" do
        patch "/systems/#{system_id}/lights/#{light_id}/lock", {color: "green"}, browser

        expect(last_response.status).to eq(403)
        expect(last_response.body).to eq("Stoplight Admin is running in read-only mode.")
      end

      it "refuses a client that is not a browser with a plain 403, even from a panel page" do
        patch "/systems/#{system_id}/lights/#{light_id}/lock", {color: "green"}, "HTTP_ACCEPT" => "*/*", "HTTP_REFERER" => light_page

        expect(last_response.status).to eq(403)
      end

      it "explains in red on the light's page that the panel is read-only" do
        system.register("checkout")

        get "/systems/#{system_id}/lights/#{light_id}", error: "read-only"

        expect(toast.text.strip).to eq("Stoplight Admin is running in read-only mode.")
        expect(toast["role"]).to eq("alert")
        expect(toast["data-tone"]).to eq("error")
      end

      it "explains in red on the lights page that the panel is read-only" do
        get "/systems/#{system_id}/lights", error: "read-only"

        expect(toast.text.strip).to eq("Stoplight Admin is running in read-only mode.")
        expect(toast["data-tone"]).to eq("error")
      end
    end

    it "refuses a write to a light that does not exist with a plain 403" do
      patch "/systems/#{system_id}/lights/does-not-exist/lock", color: "green"

      expect(last_response.status).to eq(403)
    end

    it "answers a client that accepts anything with the plain 403" do
      system.register("checkout")

      patch "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}/lock", {color: "green"}, "HTTP_ACCEPT" => "*/*"

      expect(last_response.status).to eq(403)
      expect(last_response.body).to eq("Stoplight Admin is running in read-only mode.")
    end

    it "still serves reads" do
      get "/systems/#{system_id}/lights"

      expect(last_response.status).to eq(200)
    end

    it "marks the header as read-only" do
      get "/systems/#{system_id}/lights"

      expect(document.at_css('header [data-role="read-only-badge"]')&.text&.strip).to eq("Read-only")
    end

    {
      "an unlocked light" => nil,
      "a light locked green" => Stoplight::Color::GREEN,
      "a light locked red" => Stoplight::Color::RED
    }.each do |description, lock_color|
      it "renders the same action controls in place, disabled and explained, for #{description}" do
        light = system.register("checkout")
        light.lock(lock_color) if lock_color

        get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"

        controls = document.css('[data-role="actions"] [data-control]')
        expect(controls.map { |control| control["data-control"] }).to eq(["Unlock", "Lock Red", "Lock Green", "Remove"])
        controls.each do |control|
          expect(control["disabled"]).not_to be_nil, "#{control["data-control"]} is not disabled"
          expect(control["aria-disabled"]).to eq("true")
          expect(control["title"]).to eq("Disabled in read-only mode")
        end
      end
    end

    it "disables the removal dialog's confirm button too" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"

      expect(document.at_css('[data-role="confirm-removal"]')["disabled"]).not_to be_nil
    end

    it "still lets the removal dialog be dismissed" do
      system.register("checkout")

      get "/systems/#{system_id}/lights/#{Stoplight::Domain::Id.for("checkout")}"

      dismiss_buttons = document.css('[data-role="removal-form"] button[formmethod="dialog"]')
      expect(dismiss_buttons).not_to be_empty
      expect(dismiss_buttons.map { |button| button["disabled"] }).to all(be_nil)
    end

    it "still answers HEAD requests" do
      head "/systems/#{system_id}/lights"

      expect(last_response.status).to eq(200)
    end
  end
end
