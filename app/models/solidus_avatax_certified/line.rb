# frozen_string_literal: true

module SolidusAvataxCertified
  class Line
    attr_reader :order, :lines

    include ::Spree::Tax::TaxHelpers

    def initialize(order, invoice_type, refund = nil)
      @order = order
      @invoice_type = invoice_type
      @lines = []
      @refund = refund
      @refunds = []
      build_lines
    end

    def build_lines
      if %w[ReturnInvoice ReturnOrder].include?(@invoice_type)
        refund_lines
      else
        item_lines_array
        shipment_lines_array
      end
    end

    def item_line(line_item)
      {
        number: "#{line_item.id}-LI",
        description: line_item.name[0..255],
        taxCode: line_item.tax_category.try(:tax_code) || '',
        itemCode: truncate_line(line_item.variant.sku),
        quantity: line_item.quantity,
        amount: line_item.total_before_tax.to_f,
        discounted: discounted?(line_item),
        taxIncluded: tax_included_in_price?(line_item),
        addresses: addresses_from(get_stock_location(line_item))
      }.merge(base_line_hash)
    end

    def item_lines_array
      order.line_items.each do |line_item|
        lines << item_line(line_item)
      end
    end

    def shipment_lines_array
      order.shipments.each do |shipment|
        next unless invoiced?(shipment)

        lines << shipment_line(shipment)
      end
    end

    def shipment_line(shipment)
      {
        number: "#{shipment.id}-FR",
        itemCode: truncate_line(shipment.shipping_method.name),
        quantity: 1,
        amount: shipment.total_before_tax.to_f,
        description: 'Shipping Charge',
        taxCode: shipment.shipping_method_tax_code,
        discounted: false,
        taxIncluded: tax_included_in_price?(shipment),
        addresses: addresses_from(shipment.stock_location.to_avatax_hash)
      }.merge(base_line_hash)
    end

    def refund_lines
      return unreimbursed_refund_lines if @refund.reimbursement.nil?

      return_items = @refund.reimbursement.return_items.includes(inventory_unit: :line_item)
      items_by_line_item = return_items.group_by { |return_item| return_item.inventory_unit.line_item }
      shares = split_amount(refunded_amount(return_items), items_by_line_item.values.map { |items| items.sum(&:amount) })

      items_by_line_item.zip(shares).each do |(line_item, items), share|
        lines << return_item_line(line_item, items.count, share)
      end
    end

    def refund_line
      {
        number: "#{@refund.id}-RA",
        itemCode: truncate_line(@refund.transaction_id) || 'Refund',
        quantity: 1,
        amount: -@refund.amount.to_f,
        description: 'Refund',
        taxIncluded: true,
        addresses: addresses_from(default_ship_from)
      }.merge(base_line_hash)
    end

    def return_item_line(line_item, quantity, amount)
      {
        number: "#{line_item.id}-LI",
        description: line_item.name[0..255],
        taxCode: line_item.tax_category.try(:tax_code) || '',
        itemCode: truncate_line(line_item.variant.sku),
        quantity: quantity,
        amount: -amount.to_f,
        taxIncluded: tax_included_in_price?(line_item),
        addresses: addresses_from(get_stock_location(line_item))
      }.merge(base_line_hash)
    end

    def get_stock_location(line_item)
      inventory_units = line_item.inventory_units

      return default_ship_from if inventory_units.blank?

      stock_loc = inventory_units.first.try(:shipment).try(:stock_location)

      stock_loc.nil? ? {} : stock_loc.to_avatax_hash
    end

    def ship_to
      order.ship_address.to_avatax_hash
    end

    def default_ship_from
      ::Spree::StockLocation.order_default.first.to_avatax_hash
    end

    def truncate_line(line)
      return if line.nil?

      line.truncate(50)
    end

    private

    def base_line_hash
      @base_line_hash ||= {
        customerUsageType: order.customer_usage_type,
        businessIdentificationNo: business_id_no,
        exemptionCode: order.user.try(:exemption_number)
      }
    end

    def business_id_no
      order.user.try(:vat_id)
    end

    def addresses_from(ship_from)
      { shipFrom: ship_from, shipTo: ship_to }.merge(origin)
    end

    def origin
      @origin ||= SolidusAvataxCertified::Address.new(order).addresses.slice(:pointOfOrderAcceptance)
    end

    def unreimbursed_refund_lines
      weights = refund_weights
      return lines << refund_line if weights.empty?

      weights.keys.zip(split_amount(@refund.amount, weights.values)).each do |charge, share|
        lines << charge_refund_line(charge, share) if invoiced?(charge)
      end
    end

    def refund_weights
      item_weights = order.line_items.index_with { |line_item| line_item.total - order_discount_share(line_item) }

      item_weights.merge(order.shipments.index_with(&:total)).select { |_charge, weight| weight.positive? }
    end

    def order_discount_share(line_item)
      return 0 if order.item_total_before_tax.zero?

      order.avatax_discount_total * line_item.total_before_tax / order.item_total_before_tax
    end

    def invoiced?(charge)
      charge.is_a?(::Spree::LineItem) || charge.tax_category.present?
    end

    def split_amount(amount, weights)
      ::Spree::Money.new(amount, currency: order.currency).money.allocate(weights)
    end

    def charge_refund_line(charge, share)
      line = charge.is_a?(::Spree::Shipment) ? shipment_line(charge) : return_item_line(charge, 1, share)

      line.merge(amount: -share.to_f, taxIncluded: true)
    end

    def refunded_amount(return_items)
      items_total = return_items.sum(&:amount)
      total = @refund.reimbursement.total
      return items_total unless total.positive?

      refunded_before = earlier_refunds_total
      refunded_after = refunded_before + @refund.amount

      (items_total * refunded_after / total).round(2) - (items_total * refunded_before / total).round(2)
    end

    def earlier_refunds_total
      @refund.reimbursement.refunds.where(id: ...@refund.id).sum(:amount)
    end

    def discounted?(_line_item)
      order.avatax_discount_total.positive?
    end

    def tax_included_in_price?(item)
      !!rates_for_item(item).try(:first)&.included_in_price
    end
  end
end
