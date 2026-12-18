# frozen_string_literal: true

Then("I see {string}") do |text|
  expect(document.text).to include(text)
end

Then("I see {light}") do |light|
  expect(listed_light_names).to include(light.name)
end

Then("I do not see {light}") do |light|
  expect(listed_light_names).not_to include(light.name)
end

Then("I see no color counts") do
  expect(document.css('[data-role="color-count"]')).to be_empty
end

Then("I see no distribution") do
  expect(document.at_css('[data-role="distribution"]')).to be_nil
end

Then("the distribution shows:") do |table|
  segments = document.css('[data-role="distribution"] [data-role="distribution-segment"]')
  widths = segments.map { |segment| [segment["data-color"], segment["style"].to_s[/\Awidth: (\d+)%\z/, 1]] }
  expect(widths).to eq(table.raw)
end

Then("the lights are listed in this order:") do |table|
  expect(listed_light_names).to eq(table.raw.map(&:first))
end

Then("no lights are listed") do
  expect(listed_light_names).to be_empty
end

Then("the {color} filter is active") do |color|
  expect(active_filters).to eq([color.to_s])
end

Then("no color filter is active") do
  expect(active_filters).to eq(["all"])
end

Then("the detail pane shows {light}") do |light|
  expect(light_detail(light)).not_to be_nil
end

Then("the detail screen shows position {string}") do |position|
  expect(document.at_css('[data-screen="detail"] [data-role="light-position"]')&.text&.strip).to eq(position)
end

Then("the detail screen shows no position") do
  expect(document.at_css('[data-screen="detail"]')).not_to be_nil
  expect(document.at_css('[data-role="light-position"]')).to be_nil
end

Then("I am on the list screen") do
  expect(document.at_css('[data-screen="list"]')).not_to be_nil
  expect(document.at_css('[data-role="back-to-lights"]')).to be_nil
end

Then("no light is marked current") do
  current_rows = document.css('[data-role="light-row"]').select { |row| row.at_css("a[aria-current]") }
  expect(current_rows.map { |row| row["data-light"] }).to be_empty
end

Then("the counts are:") do |table|
  table.raw.each do |color, count|
    expect(color_count(color)["data-count"]).to eq(count)
  end
end

Then("the color chips read:") do |table|
  chips = document.css('[data-role="color-counts"] [data-color]')
  actual = [table.headers] + chips.map do |chip|
    screen_reader = chip.css(".sr-only").text
    label = chip.text.sub(screen_reader, "").split.join(" ")
    [chip["data-color"], label, chip["title"].to_s, screen_reader]
  end
  table.diff!(actual)
end

Then("the {color} percentage is {int}") do |color, percentage|
  expect(color_count(color.to_s)["title"]).to eq("#{percentage}% of lights")
end

Then("the header says the panel is read-only") do
  expect(document.at_css('header [data-role="read-only-badge"]')&.text&.strip).to eq("Read-only")
end

Then("no system switcher is shown") do
  pending
end

Then("the system switcher offers systems {string} and {string}") do |first_system_name, second_system_name|
  pending
end

Then("the system switcher does not offer the default system") do
  pending
end

Then("the row for {light} reads {string}") do |light, note|
  expect(light_row(light).at_css('[data-role="subline"]')&.text&.strip).to eq(note)
end

Then("the row for {light} has no note") do |light|
  expect(light_row(light).at_css('[data-role="subline"]')).to be_nil
end

Then("the card for {light} is titled {string}") do |light, title|
  expect(light_detail(light).at_css('[data-role="title"]').text).to eq(title)
end

Then("its message is {string}") do |message|
  expect(document.at_css('[data-role="message"]').text).to eq(message)
end

Then("its comment is {string}") do |comment|
  expect(document.at_css('[data-role="comment"]').text).to eq(comment)
end

Then("the card for {light} shows {string}") do |light, text|
  expect(light_detail(light).text).to include(text)
end

Then("the card for {light} reports {int} consecutive failures") do |light, failures|
  traffic_metric = light_detail(light).at_css('[data-role="traffic-metric"]')
  expect(traffic_metric.at_css('[data-role="stat-value"]').text.strip).to eq(failures.to_s)
end

Then("the card for {light} reports an error rate of {string} from {int} errors out of {int} requests") do |light, rate, errors, requests|
  traffic_metric = light_detail(light).at_css('[data-role="traffic-metric"]')
  expect(traffic_metric.at_css('[data-role="stat-value"]').text.strip).to eq(rate)
  expect(traffic_metric.text).to include("#{errors} of #{requests} requests")
end

Then("the card for {light} reports no error rate yet") do |light|
  traffic_metric = light_detail(light).at_css('[data-role="traffic-metric"]')
  expect(traffic_metric.at_css('[data-role="stat-value"]').text.strip).to eq("—")
end

Then("the card for {light} reports its traffic as not measured while recovering") do |light|
  traffic_metric = light_detail(light).at_css('[data-role="traffic-metric"]')
  expect(traffic_metric.at_css('[data-role="stat-value"]').text.strip).to eq("—")
  expect(traffic_metric.text).to include("not measured while recovering")
end

Then("the card for {light} shows a threshold of {int}") do |light, threshold|
  pending
end

Then("it shows a window size of {int} seconds") do |seconds|
  pending
end

Then("the card for {light} shows a last check of {string}") do |light, last_check|
  last_check_tile = light_detail(light).at_css('[data-role="last-check"]')
  expect(last_check_tile.at_css('[data-role="stat-value"]').text.strip).to eq(last_check)
end

Then("the card for {light} shows recovery in {string}") do |light, recovery_in|
  recovery_tile = light_detail(light).at_css('[data-role="recovery"]')
  expect(recovery_tile.at_css('[data-role="stat-value"]').text.strip).to eq(recovery_in)
end

Then("the card for {light} reports {int} of {int} probes") do |light, successes, needed|
  probes_tile = light_detail(light).at_css('[data-role="probes"]')
  expect(probes_tile.at_css('[data-role="stat-value"]').text.strip).to eq("#{successes} of #{needed}")
end

Then("the card for {light} shows the lock as {string}") do |light, lock|
  lock_tile = light_detail(light).at_css('[data-role="lock"]')
  expect(lock_tile.at_css('[data-role="stat-value"]').text.strip).to eq(lock)
end

Then("the {string} control is disabled") do |control|
  @checked_control = action_control(control)
  expect(checked_control["disabled"]).not_to be_nil
end

Then("it is marked as disabled to assistive technology") do
  expect(checked_control["aria-disabled"]).to eq("true")
end

Then("it is titled {string}") do |title|
  expect(checked_control["title"]).to eq(title)
end

Then("the {string} control asks for confirmation") do |control|
  expect(action_control(control)["data-action"]).to eq("light-actions#confirmRemoval")

  dialog = opened_actions.at_css('[data-light-actions-target="removal"]')
  expect(dialog).not_to be_nil, "expected a removal dialog next to the #{control} control"
  expect(dialog.text).to include(opened_light.name)
  form = dialog.at_css('[data-role="removal-form"]')
  expect(form).not_to be_nil, "expected a removal form in the dialog"
  expect(form["method"]).to eq("delete")
  expect(form["action"]).to eq(light_path(opened_light))
end

Then("the {string} control does not ask for confirmation") do |control|
  expect(action_control(control)["data-action"]).to be_nil
  expect(action_control(control)["type"]).to eq("submit")
end

Then("I see the toast {string}") do |message|
  follow_redirect! if last_response.redirect?
  expect(toast&.text&.strip).to eq(message)
  expect(toast["data-tone"]).to eq("success")
end

Then("I see the error toast {string}") do |message|
  follow_redirect! if last_response.redirect?
  expect(toast&.text&.strip).to eq(message)
  expect(toast["data-tone"]).to eq("error")
end
