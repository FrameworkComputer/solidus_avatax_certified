# frozen_string_literal: true

require 'spec_helper'
require 'rails/generators'
require 'generators/solidus_avatax_certified/install/install_generator'

RSpec.describe SolidusAvataxCertified::Generators::InstallGenerator do
  it 'adds the backend JavaScript when the app has no frontend JavaScript' do
    Dir.mktmpdir do |app_path|
      backend_js = File.join(app_path, 'vendor/assets/javascripts/spree/backend/all.js')
      FileUtils.mkdir_p(File.dirname(backend_js))
      File.write(backend_js, "//= require spree/backend\n")

      described_class.new([], { quiet: true }, { destination_root: app_path }).add_javascripts

      expect(File.read(backend_js)).to end_with("//= require spree/backend/solidus_avatax_certified\n")
    end
  end
end
