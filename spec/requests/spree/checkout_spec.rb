# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Checkout address step', :avatax_stubs do
  it 'renders the address form with the validation button' do
    sign_in_with_order_at_address

    get '/checkout/address'

    expect(response.body).to include('Validate Ship Address')
  end

  it 'returns the messages of a failed address validation' do
    sign_in_with_order_at_address
    stub_request(:get, /avatax/).to_timeout

    get '/checkout/validate_address.json', params: { address: { line1: '915 S Jackson St' } }

    expect(response.parsed_body['errorMessages']).to eq(['The address could not be validated. Please try again later.'])
  end

  def sign_in_with_order_at_address
    order = create(:order_with_line_items, state: 'address')
    allow_any_instance_of(Spree::CheckoutController).to receive_messages(current_order: order, spree_current_user: order.user) # rubocop:disable RSpec/AnyInstance -- the session belongs to solidus_auth_devise
  end
end
