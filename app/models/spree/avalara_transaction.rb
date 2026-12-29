# frozen_string_literal: true

module Spree
  class AvalaraTransaction < Spree::Base
    belongs_to :order
    validates :order, presence: true
    validates :order_id, uniqueness: true

    def lookup_avatax
      post_order_to_avalara(false, 'SalesOrder')
    end

    def commit_avatax(invoice_dt = nil, refund = nil)
      post_document(false, invoice_dt, refund)
    end

    def commit_avatax_final(invoice_dt = nil, refund = nil)
      return post_document(true, invoice_dt, refund) if document_committing_enabled?

      logger.info 'Avalara Document Committing Disabled'
      'Avalara Document Committing Disabled'
    end

    def cancel_order
      return unless tax_calculation_enabled?

      Spree::Calculator::AvalaraTransaction.new.forget_invoice(order)
      cancel_order_to_avalara.tap { |result| @voided = result.is_a?(Hash) && result['status'] == 'Cancelled' }
    end

    def voided?
      @voided.present?
    end

    def return_payment(voided_payment)
      result = commit_avatax_final('ReturnInvoice', voided_payment)
      @returned_payments_total = returned_payments_total + voided_payment.amount if result.is_a?(Hash)
      result
    end

    def returned_payments_total
      @returned_payments_total || 0
    end

    private

    def post_document(commit, doc_type, refund)
      return { 'totalTax' => 0.0 } unless tax_calculation_enabled?

      if %w[ReturnInvoice ReturnOrder].include?(doc_type)
        post_return_to_avalara(commit, doc_type, refund)
      else
        post_order_to_avalara(commit, doc_type)
      end
    end

    def cancel_order_to_avalara
      logger.info "Begin cancel order #{order.number} to avalara..."

      TaxSvc.new.cancel_tax(order.number).tax_result
    rescue Faraday::Error => e
      logger.error(e, 'AvaTax connection error')
      raise SolidusAvataxCertified::RequestError, e.message
    end

    def post_order_to_avalara(commit = false, doc_type = nil)
      logger.info "Begin post order #{order.number} to avalara"

      request = SolidusAvataxCertified::Request::GetTax.new(order, commit: commit, doc_type: doc_type).generate

      request_tax(request).tap { |result| @voided = false if commit && doc_type == 'SalesInvoice' && result.is_a?(Hash) }
    end

    def post_return_to_avalara(commit = false, doc_type = nil, refund = nil)
      logger.info "Begin post return order #{order.number} to avalara"

      request = SolidusAvataxCertified::Request::ReturnTax.new(order, commit: commit, doc_type: doc_type, refund: refund).generate

      request_tax(request)
    end

    def request_tax(request)
      response = TaxSvc.new.get_tax(request)

      response.tax_result unless response.error?
    rescue Faraday::Error => e
      handle_connection_error(e)
    end

    def handle_connection_error(error)
      logger.error(error, 'AvaTax connection error')
      raise SolidusAvataxCertified::RequestError, error.message if Spree::Avatax::Config.raise_exceptions
    end

    def document_committing_enabled?
      Spree::Avatax::Config.document_commit
    end

    def tax_calculation_enabled?
      Spree::Avatax::Config.tax_calculation
    end

    def logger
      @logger ||= SolidusAvataxCertified::AvataxLog.new('Spree::AvalaraTransaction class')
    end
  end
end
