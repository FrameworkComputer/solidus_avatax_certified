# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'AvaTax document payload', :avatax_stubs do
  include ActiveSupport::Testing::TimeHelpers

  describe SolidusAvataxCertified::Request::GetTax do
    let(:order) { create(:avalara_order, line_items_count: 2) }

    it 'does not commit a completed and paid order unless asked to' do
      expect(document(create(:completed_avalara_order))[:commit]).to be false
    end

    it 'dates the document in the time zone of the store' do
      order

      Time.use_zone('Pacific/Kiritimati') do
        travel_to Time.utc(2026, 6, 1, 12) do
          expect(document(order)[:date]).to eq('2026-06-02')
        end
      end
    end

    it 'sends the origin with every line as the point of order acceptance' do
      addresses = document(order)[:lines].pluck(:addresses)

      expect(addresses.pluck(:pointOfOrderAcceptance)).to all(include(line1: '915 S Jackson St', postalCode: '36104'))
    end

    it 'sends no point of order acceptance when the origin is not configured' do
      Spree::Avatax::Config.origin = '{}'

      expect(document(order)[:lines].flat_map { |line| line[:addresses].keys }.uniq).to eq([:shipFrom, :shipTo])
    end

    it 'subtracts the discounts of a line item from its own line', :aggregate_failures do
      create(:adjustment, order: order, adjustable: order.line_items.first, source: nil, amount: -4)

      expect(amounts(order)).to eq([6.0, 10.0, 5.0])
      expect(document(order)[:discount]).to eq('0.0')
    end

    it 'counts a shipping discount once', :aggregate_failures do
      create(:adjustment, order: order, adjustable: order.shipments.first, source: nil, amount: -5)

      expect(amounts(order)).to eq([10.0, 10.0, 0.0])
      expect(document(order)[:discount]).to eq('0.0')
    end

    it 'spreads an order discount over the line items', :aggregate_failures do
      create(:adjustment, order: order, adjustable: order, source: nil, amount: -2)

      expect(document(order)[:discount]).to eq('2.0')
      expect(document(order)[:lines].pluck(:discounted)).to eq([true, true, false])
    end

    def document(order)
      described_class.new(order.reload, commit: false, doc_type: 'SalesOrder').generate[:createTransactionModel]
    end

    def amounts(order)
      document(order)[:lines].pluck(:amount)
    end
  end

  describe SolidusAvataxCertified::Request::ReturnTax do
    it 'leaves out the returned items that belong to no reimbursement' do
      reimbursement = create(:reimbursement, return_items_count: 2)
      reimbursed_item, rejected_item = reimbursement.return_items.to_a
      rejected_item.update_columns(reimbursement_id: nil)

      lines = return_lines(reimbursement.reload, amount: reimbursed_item.amount)

      expect(lines.pluck(:number)).to eq(["#{reimbursed_item.inventory_unit.line_item_id}-LI"])
    end

    it 'splits the returned amount without its tax between the refunds of one reimbursement' do
      reimbursement = create(:reimbursement)
      reimbursement.return_items.first.update!(additional_tax_total: 1)
      reimbursement.update!(total: 11)

      amounts = [4.4, 6.6].map { |amount| return_lines(reimbursement, amount: amount).pluck(:amount) }

      expect(amounts).to eq([[-4.0], [-6.0]])
    end

    it 'returns every cent of a reimbursement paid with several refunds' do
      reimbursement = create(:reimbursement, return_items_count: 2)
      reimbursement.return_items.each { |return_item| return_item.update!(amount: 5) }
      reimbursement.update!(total: 10)

      lines = [3.33, 3.33, 3.34].flat_map { |amount| return_lines(reimbursement, amount: amount) }

      expect(lines.sum { |line| (line[:amount] * 100).round }).to eq(-1000)
    end

    it 'returns every cent of a taxed reimbursement paid with uneven refunds' do
      reimbursement = create(:reimbursement)
      reimbursement.return_items.first.update!(additional_tax_total: 1)
      reimbursement.update!(total: 11)
      reimbursement.order.create_avalara_transaction!
      payment = create(:payment, order: reimbursement.order, amount: 11, state: 'completed')

      [3.33, 3.33, 4.34].each { |amount| create(:refund, payment: payment, reimbursement: reimbursement, amount: amount) }

      expect(returned_amounts.sum { |amount| (amount * 100).round }).to eq(-1000)
    end

    it 'marks the returned amount as tax included when the price includes tax' do
      reimbursement = create(:reimbursement)
      line_item = reimbursement.return_items.first.inventory_unit.line_item
      create(:tax_rate, tax_categories: [line_item.tax_category], included_in_price: true, zone: create(:global_zone))

      expect(return_lines(reimbursement, amount: 10).pluck(:taxIncluded)).to eq([true])
    end

    it 'splits a refund without a reimbursement over the order, each line with its own tax code', :aggregate_failures do
      order = create(:avalara_order, line_items_count: 2)
      taxed_item, exempt_item = order.line_items.to_a
      exempt_item.update!(tax_category: create(:tax_category, tax_code: 'NT'))

      lines = refund_lines(order, amount: 5)

      expect(lines.pluck(:number)).to eq(["#{taxed_item.id}-LI", "#{exempt_item.id}-LI", "#{order.shipments.first.id}-FR"])
      expect(lines.pluck(:taxCode)).to eq([taxed_item.tax_category.tax_code, 'NT', 'FR000000'])
      expect(lines.pluck(:amount)).to eq([-2.0, -2.0, -1.0])
      expect(lines.pluck(:taxIncluded)).to all(be true)
    end

    it 'takes the order discount off the items when it splits a refund without a reimbursement' do
      order = create(:avalara_order, line_items_count: 2)
      create(:adjustment, order: order, adjustable: order, source: nil, amount: -10)

      expect(refund_lines(order, amount: 15).pluck(:amount)).to eq([-5.0, -5.0, -5.0])
    end

    it 'returns every cent of a refund that does not split evenly' do
      order = create(:avalara_order, line_items_count: 2)

      cents = refund_lines(order, amount: 0.99).sum { |line| (line[:amount] * 100).round }

      expect(cents).to eq(-99)
    end

    it 'leaves out the share of a shipment that the invoice does not include' do
      order = create(:avalara_order, line_items_count: 2)
      order.shipments.first.shipping_method.update!(tax_category: nil)
      order.shipments.first.selected_shipping_rate.taxes.destroy_all

      expect(refund_lines(order, amount: 5).pluck(:amount)).to eq([-2.0, -2.0])
    end

    it 'returns the share of an item that has no tax category' do
      order = create(:avalara_order, line_items_count: 2)
      order.line_items.first.update_columns(tax_category_id: nil)
      Spree::Product.update_all(tax_category_id: nil)
      Spree::TaxCategory.update_all(is_default: false)

      expect(refund_lines(order, amount: 5).pluck(:amount)).to eq([-2.0, -2.0, -1.0])
    end

    def refund_lines(order, amount:)
      order.update_columns(completed_at: Time.current)
      lines_for(order.reload, Spree::Refund.new(amount: amount))
    end

    def return_lines(reimbursement, amount:)
      lines_for(reimbursement.order, Spree::Refund.new(reimbursement: reimbursement, amount: amount))
    end

    def lines_for(order, refund)
      request = described_class.new(order, commit: true, doc_type: 'ReturnInvoice', refund: refund)
      request.generate[:createTransactionModel][:lines]
    end
  end
end
