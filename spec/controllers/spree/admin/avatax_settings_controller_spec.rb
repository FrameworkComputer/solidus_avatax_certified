# frozen_string_literal: true

require 'spec_helper'

describe Spree::Admin::AvataxSettingsController do
  stub_authorization!

  describe '/avatax_settings' do
    subject { get :show }

    render_views

    it { is_expected.to be_successful }

    it 'shows only the end of the license key' do
      Spree::Avatax::Config.license_key = 'SECRET-KEY-6789'
      subject

      expect(response.body).to include('6789')
      expect(response.body).not_to include('SECRET-KEY')
    end

    it 'clears the log with a DELETE request' do
      subject

      expect(Capybara.string(response.body)).to have_link('Clear Data', href: '/admin/avatax_settings/erase_data') { |link| link['data-method'] == 'delete' }
    end
  end

  describe '/avatax_settings/validate_address', :vcr do
    it 'returns the validated address' do
      address = create(:valid_address)
      stub_address_validation(build(:address_validation_success))

      get :validate_address, params: {
        address: { line1: address.address1, city: address.city, country: address.country_id, region: address.state_id }
      }, format: :json

      expect(response.parsed_body['validatedAddresses'].first['city']).to eq('DOVER')
    end

    it 'answers bad request when there is no address' do
      expect { get :validate_address, format: :json }.to raise_error(ActionController::ParameterMissing)
    end
  end

  describe '/avatax_settings/download_avatax_log' do
    subject { get :download_avatax_log }

    before { File.new(Rails.root.join('log/avatax.log').to_s, 'w') }

    after { File.delete(Rails.root.join('log/avatax.log').to_s) }

    it { is_expected.to be_successful }
  end

  describe '/avatax_settings/download_avatax_log without a log file' do
    it 'goes back to the settings page with an error' do
      FileUtils.rm_f(Rails.root.join('log/avatax.log'))

      get :download_avatax_log

      expect(response).to redirect_to(spree.admin_avatax_settings_path)
      expect(flash[:error]).to eq('There is no log file to download')
    end
  end

  describe '/avatax_settings/erase_data' do
    it 'erases the log' do
      log_path = Rails.root.join('log/avatax.log')
      File.write(log_path, 'Hyah!')

      delete :erase_data

      expect(File.read(log_path)).to eq('')
    end
  end

  describe '/avatax_settings/ping_my_service' do
    subject do
      VCR.use_cassette('ping', allow_playback_repeats: true) do
        get :ping_my_service
      end
    end

    it 'flashes message' do
      subject
      expect(response).to be_successful
      expect(flash).not_to be_nil
    end
  end

  def stub_address_validation(body)
    response = SolidusAvataxCertified::Response::AddressValidation.new(nil)
    response.result = body
    allow(TaxSvc).to receive(:new).and_return(instance_double(TaxSvc, validate_address: response))
  end
end
