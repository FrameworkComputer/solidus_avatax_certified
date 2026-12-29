# frozen_string_literal: true

require 'spec_helper'

RSpec.describe TaxSvc, :avatax_stubs do
  let(:taxsvc) { described_class.new }

  it 'pings without raising when AvaTax is unreachable' do
    stub_request(:get, /avatax/).to_timeout

    expect(taxsvc.ping).not_to be_success
  end

  it 'fails the address validation when AvaTax is unreachable', :aggregate_failures do
    stub_request(:get, /avatax/).to_timeout
    response = taxsvc.validate_address(build(:address_hash))

    expect(response).to be_failed
    expect(response.summary_messages).to eq(['The address could not be validated. Please try again later.'])
  end

  it 'fails the address validation when AvaTax answers with an HTML error page' do
    stub_request(:get, /avatax/).to_return(status: 502, body: '<h1>502 Bad Gateway</h1>')

    expect(taxsvc.validate_address(build(:address_hash))).to be_failed
  end
end
