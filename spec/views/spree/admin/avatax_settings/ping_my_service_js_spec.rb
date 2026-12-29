# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'spree/admin/avatax_settings/ping_my_service' do
  it 'passes the flash messages as JavaScript strings', :aggregate_failures do
    flash.update(success: %q(It's "up"), error: %q(It's "down"))

    render template: 'spree/admin/avatax_settings/ping_my_service', formats: [:js]

    expect(rendered).to include(%q(show_flash('success', "It's \"up\"")))
    expect(rendered).to include(%q(show_flash('error', "It's \"down\"")))
  end
end
