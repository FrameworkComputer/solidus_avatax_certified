# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Spree::Calculator::AvalaraTransaction, :avatax_stubs do
  include ActiveSupport::Testing::TimeHelpers

  let(:order) { create(:avalara_order) }
  let(:line_item) { order.line_items.first }
  let(:calculator) { Spree::TaxRate.find_by(name: 'Tax').calculator }

  describe 'quotes' do
    it 'asks again when the exemption number of the user changes' do
      compute_tax
      order.user.exemption_number = 'FED-EX-12345'

      expect { 2.times { compute_tax } }.to change { posted_documents.count('SalesOrder') }.by(1)
    end

    it 'asks again when the entity use code of the user changes' do
      compute_tax
      order.user.avalara_entity_use_code = create(:avalara_entity_use_code)

      expect { 2.times { compute_tax } }.to change { posted_documents.count('SalesOrder') }.by(1)
    end

    it 'asks again when the VAT ID of the user changes' do
      compute_tax
      order.user.vat_id = 'IT12345678901'

      expect { 2.times { compute_tax } }.to change { posted_documents.count('SalesOrder') }.by(1)
    end
  end

  describe 'invoices' do
    before { pay(order) }

    it 'posts the invoice after document committing is turned on, even with a quote in the cache' do
      Spree::Avatax::Config.document_commit = false
      compute_tax
      Spree::Avatax::Config.document_commit = true

      expect { compute_tax }.to change { posted_documents.count('SalesInvoice') }.by(1)
    end

    it 'does not post the invoice again when the cache store has a default expiry' do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new(expires_in: 5.minutes))
      compute_tax

      travel(6.minutes) { compute_tax }

      expect(posted_documents.count('SalesInvoice')).to eq(1)
    end

    it 'does not post the invoice again when the user becomes exempt later' do
      compute_tax
      order.user.exemption_number = 'FED-EX-12345'
      travel(6.minutes) { compute_tax }

      expect(posted_documents.count('SalesInvoice')).to eq(1)
    end

    it 'posts the invoice again when an edited order goes back to its earlier content' do
      [1, 2, 1].each do |quantity|
        line_item.update_columns(quantity: quantity)
        compute_tax
      end

      expect(posted_documents.count('SalesInvoice')).to eq(3)
    end

    it 'posts the invoice again after going back to earlier content timed out' do
      time_out_going_back_to_earlier_content

      expect { compute_tax }.to change { posted_documents.count('SalesInvoice') }.by(1)
    end

    it 'posts the later content again after going back to earlier content timed out' do
      time_out_going_back_to_earlier_content
      line_item.update_columns(quantity: 2)

      expect { compute_tax }.to change { posted_documents.count('SalesInvoice') }.by(1)
    end
  end

  describe 'failed lookups' do
    before do
      order
      Rails.cache.clear
      stub_request(:post, /createoradjust/).to_timeout
    end

    it 'keeps the previous tax when AvaTax times out' do
      previous_tax = create(:adjustment, order: order, adjustable: line_item, source: calculator.calculable, amount: 0.1)

      expect(compute_tax).to eq(previous_tax.amount)
    end

    it 'raises RequestError when AvaTax times out and raise_exceptions is on' do
      Spree::Avatax::Config.raise_exceptions = true

      expect { compute_tax }.to raise_error(SolidusAvataxCertified::RequestError)
    end

    it 'leaves the tax of other rates out of the previous tax' do
      rate = calculator.calculable
      fee = create(:tax_rate, name: 'Recycling fee', tax_categories: rate.tax_categories, zone: rate.zone)
      create(:adjustment, order: order, adjustable: line_item, source: rate, amount: 0.4)
      create(:adjustment, order: order, adjustable: line_item, source: fee, amount: 1)
      line_item.update_columns(additional_tax_total: 1.4)

      expect(compute_tax).to eq(0.4)
    end
  end

  def time_out_going_back_to_earlier_content
    [1, 2].each do |quantity|
      line_item.update_columns(quantity: quantity)
      compute_tax
    end
    line_item.update_columns(quantity: 1)
    Spree::Avatax::Config.raise_exceptions = true
    stub_request(:post, /createoradjust/).to_timeout
    expect { compute_tax }.to raise_error(SolidusAvataxCertified::RequestError)
    stub_avatax_documents
  end

  def compute_tax
    order.line_items.reset
    item = order.line_items.first
    item.association(:order).target = order
    calculator.compute(item)
  end

  def pay(order)
    order.update_columns(state: 'complete', completed_at: Time.current)
    create(:credit_card_payment, order: order, amount: order.total).update_columns(state: 'completed')
    order.payments.reset
    Rails.cache.clear
    WebMock.reset_executed_requests!
  end
end
