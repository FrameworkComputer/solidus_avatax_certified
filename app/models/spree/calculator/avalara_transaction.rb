# frozen_string_literal: true

module Spree
  class Calculator::AvalaraTransaction < Calculator::DefaultTax
    LOOKUP_FAILED = 'Avalara lookup failed'
    INVOICE_VOIDED = 'Avalara invoice voided'

    def self.description
      'Avalara Transaction Calculator'
    end

    def compute_order(_order)
      raise 'Spree::AvalaraTransaction is designed to calculate taxes at the shipment and line-item levels.'
    end

    def compute_shipment_or_line_item(item)
      order = item.order

      if can_calculate_tax?(order)
        avalara_response = get_avalara_response(order)
        tax_for_item(item, avalara_response)
      else
        prev_tax_amount(item)
      end
    end

    alias_method :compute_shipment, :compute_shipment_or_line_item
    alias_method :compute_line_item, :compute_shipment_or_line_item

    def compute_shipping_rate(_shipping_rate)
      0
    end

    def commit_invoice(order)
      return order.avalara_capture_finalize unless Spree::Avatax::Config.document_commit

      key = invoice_cache_key(order)
      cached = read_invoice(order, key)
      return cached if cached.is_a?(Hash)

      post_invoice(order, key)
    end

    def forget_invoice(order)
      Rails.cache.write(last_invoice_cache_key(order), INVOICE_VOIDED, expires_in: nil)
    end

    private

    def prev_tax_amount(item)
      taxes = item.adjustments.select(&:tax?)
      previous = taxes.select { |tax| tax.source_id == rate.id }
      previous = taxes.select { |tax| tax.source&.calculator.is_a?(self.class) } if previous.empty?
      previous.sum(&:amount)
    end

    # Tax Adjustments are not created or calculated until on payment page.
    # 1. We do not want to calculate tax until address is filled in and shipment type has been selected.
    # 2. VAT tax adjustments set included on adjustment creation, if the tax initially returns 0, included is set to false causing incorrect calculations.
    def can_calculate_tax?(order)
      address = order.tax_address

      return false unless Spree::Avatax::Config.tax_calculation
      return false if %w[address cart delivery].include?(order.state)
      return false if address.nil?
      return false unless calculable.zone.include?(address)

      true
    end

    def get_avalara_response(order)
      key = cache_key(order)

      if invoiced?(order)
        read_invoice(order, key) || post_invoice(order, key)
      else
        Rails.cache.read(key) || cache_response(key, order.avalara_capture, expires_in: 5.minutes)
      end
    end

    def invoiced?(order)
      order.can_commit? && !order.canceled? && Spree::Avatax::Config.document_commit
    end

    def read_invoice(order, key)
      last_key = Rails.cache.read(last_invoice_cache_key(order))
      return unless last_key.nil? || last_key == key

      Rails.cache.read(key)
    end

    def post_invoice(order, key)
      Rails.cache.delete(key)
      Rails.cache.write(last_invoice_cache_key(order), key, expires_in: nil)
      cache_response(key, order.avalara_capture_finalize, expires_in: nil)
    end

    def cache_response(key, response, **options)
      if response
        Rails.cache.write(key, response, **options)
        response
      else
        Rails.cache.write(key, LOOKUP_FAILED, expires_in: 1.minute)
        LOOKUP_FAILED
      end
    end

    def long_cache_key(order)
      key = order.avatax_cache_key
      key << order.tax_address.try(:cache_key)
      order.line_items.each do |line_item|
        key << line_item.avatax_cache_key
      end
      order.shipments.each do |shipment|
        key << shipment.avatax_cache_key
      end
      order.all_adjustments.non_tax.each do |adj|
        key << adj.avatax_cache_key
      end
      key
    end

    def cache_key(order)
      invoiced?(order) ? invoice_cache_key(order) : quote_cache_key(order)
    end

    def invoice_cache_key(order)
      short_cache_key(long_cache_key(order))
    end

    def quote_cache_key(order)
      shipping_tax_category_ids = order.shipments.map { |shipment| shipment.tax_category&.id }
      short_cache_key([long_cache_key(order), *customer_cache_keys(order), *shipping_tax_category_ids].join('-'))
    end

    def customer_cache_keys(order)
      user = order.user
      [order.customer_usage_type, user.try(:exemption_number), user.try(:vat_id), order.user_id, order.email]
    end

    def last_invoice_cache_key(order)
      "avtx_last_invoice_#{order.number}"
    end

    # long keys blow up in dev with the default ActiveSupport::Cache::FileStore
    # This transparently shrinks 'em
    def short_cache_key(long_key)
      "avtx_v2_#{Digest::SHA1.hexdigest(long_key)}"
    end

    def tax_for_item(item, avalara_response)
      return prev_tax_amount(item) unless avalara_response.is_a?(Hash)
      return 0 if avalara_response['totalTax'] == 0.0
      return prev_tax_amount(item) if avalara_response['lines'].nil?

      avalara_response['lines'].each do |line|
        if line['lineNumber'] == "#{item.id}-#{item.avatax_line_code}"
          return line['taxCalculated']
        end
      end
      0
    end
  end
end
