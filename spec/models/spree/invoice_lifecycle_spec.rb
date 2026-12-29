# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'AvaTax documents of an order', :avatax_stubs do
  include ActiveSupport::Testing::TimeHelpers

  it 'posts the invoice once when a payment is captured after checkout' do
    order, payment = completed_order_with_pending_payment

    travel(6.minutes) do
      payment.complete!
      order.reload.recalculate
    end

    expect(posted_documents).to eq(['SalesInvoice'])
  end

  it 'tries again when the recalculation could not post the invoice', :aggregate_failures do
    order, payment = completed_order_with_pending_payment
    stub_request(:post, /createoradjust/).to_return(status: 500, body: '{}').then.to_return(avatax_json('totalTax' => 0.0))

    travel(6.minutes) { payment.complete! }

    expect(posted_documents).to eq(['SalesInvoice', 'SalesInvoice'])
    expect(order.reload.avalara_transaction).to be_present
  end

  it 'posts the invoice again when an order is paid again after its payment was voided', :aggregate_failures do
    order, payment = completed_order_with_pending_payment
    payment.complete!
    payment.void!

    create_payment(order.reload).complete!

    expect(posted_documents.count('SalesInvoice')).to eq(2)
    expect(void_requests).to have_been_made.once
  end

  it 'keeps the invoice when a voided payment leaves another completed payment' do
    order, payment = completed_order_with_pending_payment
    payment.complete!
    other_payment = create_payment(order)

    other_payment.void!

    expect(void_requests).not_to have_been_made
  end

  it 'voids the invoice once when canceling an order voids its payment', :aggregate_failures do
    order, payment = completed_order_with_pending_payment
    payment.complete!
    accept_payment_voids

    order.reload.cancel!

    expect(payment.reload.state).to eq('void')
    expect(void_requests).to have_been_made.once
    expect(posted_documents).not_to include('ReturnInvoice')
  end

  it 'posts no return invoice for a refund that belongs to a voided invoice', :aggregate_failures do
    order, payment = completed_order_with_pending_payment
    payment.complete!
    refuse_payment_voids

    order.reload.cancel!

    expect(order.refunds.sum(:amount)).to eq(order.total)
    expect(void_requests).to have_been_made.once
    expect(posted_documents).to eq(['SalesInvoice'])
  end

  it 'keeps the invoice and returns the rest when canceling a partially refunded order', :aggregate_failures do
    order, payment = completed_order_with_pending_payment
    payment.complete!
    refuse_payment_voids
    create(:refund, payment: payment, amount: 1)

    order.reload.cancel!

    expect(void_requests).not_to have_been_made
    expect(posted_documents.count('ReturnInvoice')).to eq(2)
  end

  it 'stops the cancellation when the connection fails while voiding the invoice', :aggregate_failures do
    order, payment = completed_order_with_pending_payment
    payment.complete!
    stub_request(:post, %r{/void}).to_timeout

    expect { order.reload.cancel! }.to raise_error(SolidusAvataxCertified::RequestError)

    expect(order.reload.state).to eq('complete')
    expect(payment.reload.state).to eq('completed')
  end

  it 'voids the invoice with the payment when AvaTax rejected the first void', :aggregate_failures do
    order, payment = completed_order_with_pending_payment
    payment.complete!
    accept_payment_voids
    stub_request(:post, %r{/void}).to_return(status: 500, body: '{}').then.to_return(avatax_json('status' => 'Cancelled'))

    order.reload.cancel!

    expect(order.avalara_transaction).to be_voided
    expect(void_requests).to have_been_made.twice
  end

  it 'returns a voided payment when canceling a partially refunded order', :aggregate_failures do
    order, refunded_payment = completed_order_with_pending_payment
    refunded_payment.update!(amount: 10)
    refunded_payment.complete!
    create_payment(order, amount: 5).complete!
    accept_payment_voids(except: refunded_payment)
    create(:refund, payment: refunded_payment, amount: 1)

    order.reload.cancel!

    expect(void_requests).not_to have_been_made
    expect(returned_amounts).to contain_exactly(-1.0, -9.0, -5.0)
  end

  it 'returns nothing for a voided payment that the invoice does not include', :aggregate_failures do
    order, extra_payment = completed_order_with_pending_payment
    payment = create_payment(order).tap(&:complete!)
    accept_payment_voids(except: payment)
    create(:refund, payment: payment, amount: 1)

    order.reload.cancel!

    expect(extra_payment.reload.state).to eq('void')
    expect(returned_amounts.sum).to eq(-15.0)
  end

  it 'returns no more than the invoice when canceling voids several payments' do
    order, refunded_payment = completed_order_with_pending_payment
    refunded_payment.update!(amount: 10)
    refunded_payment.complete!
    create_payment(order, amount: 5).complete!
    create_payment(order, amount: 5)
    accept_payment_voids(except: refunded_payment)
    create(:refund, payment: refunded_payment, amount: 1)

    order.reload.cancel!

    expect(returned_amounts).to contain_exactly(-1.0, -9.0, -5.0)
  end

  it 'returns the refunds of an order that was invoiced again after a void', :aggregate_failures do
    order, voided_payment = completed_order_with_pending_payment
    voided_payment.complete!
    voided_payment.void!
    payment = create_payment(order).tap(&:complete!)
    refuse_payment_voids
    create(:refund, payment: payment, amount: 1)
    order.association(:payments).reset
    order.association(:refunds).reset

    order.cancel!

    expect(void_requests).to have_been_made.once
    expect(returned_amounts).to contain_exactly(-1.0, -14.0)
  end

  def completed_order_with_pending_payment
    order = create(:avalara_order)
    order.update_columns(state: 'complete', completed_at: Time.current)
    payment = create_payment(order)
    WebMock.reset_executed_requests!
    [order, payment]
  end

  def create_payment(order, amount: order.total)
    create(:credit_card_payment, order: order, amount: amount, state: 'pending')
  end

  def refuse_payment_voids
    refusal = ActiveMerchant::Billing::Response.new(false, 'Already settled')
    allow_any_instance_of(Spree::PaymentMethod::BogusCreditCard).to receive(:void).and_return(refusal)
  end

  def accept_payment_voids(except: nil)
    allow_any_instance_of(Spree::PaymentMethod::BogusCreditCard).to receive(:void) do |*, options|
      ActiveMerchant::Billing::Response.new(options[:originator] != except, 'Void')
    end
  end
end
