# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Spree::Admin::AvalaraEntityUseCodesController do
  let(:avalara_entity_use_code) { create(:avalara_entity_use_code) }

  render_views

  stub_authorization!

  before do
    DatabaseCleaner.clean
  end

  describe '#index' do
    subject { get :index }

    before { avalara_entity_use_code }

    it { is_expected.to be_successful }

    it 'renders the use code row with its edit link' do
      subject

      expect(response.body).to include("/admin/avalara_entity_use_codes/#{avalara_entity_use_code.id}/edit")
    end
  end

  describe '#index as JSON' do
    before { Spree::AvalaraEntityUseCode.delete_all }

    it 'returns the use code with the requested id' do
      avalara_entity_use_code
      resale = create(:avalara_entity_use_code, use_code: 'G', use_code_description: 'Resale')

      get :index, params: { ids: resale.id }, format: :json

      expect(response.parsed_body.pluck('use_code')).to eq(['G'])
    end

    it 'searches the code and the description' do
      avalara_entity_use_code
      create(:avalara_entity_use_code, use_code: 'G', use_code_description: 'Resale')

      get :index, params: { q: 'resa' }, format: :json

      expect(response.parsed_body.pluck('use_code')).to eq(['G'])
    end
  end

  describe '#new' do
    subject { get :new }

    it { is_expected.to be_successful }
  end

  describe '#edit' do
    subject { get :edit, params: { id: avalara_entity_use_code.id } }

    it { is_expected.to be_successful }
  end

  describe '#update' do
    subject { put :update, params: params }

    let(:params) do
      {
        id: avalara_entity_use_code.to_param,
        avalara_entity_use_code: {
          use_code: '55'
        }
      }
    end

    it { is_expected.to redirect_to(spree.admin_avalara_entity_use_codes_path) }

    it 'updates use_code' do
      expect { subject }.to change { avalara_entity_use_code.reload.use_code }.from('A').to('55')
    end
  end
end
