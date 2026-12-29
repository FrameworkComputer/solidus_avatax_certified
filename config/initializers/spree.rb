# frozen_string_literal: true

Rails.application.reloader.to_prepare do
  avatax_user_attributes = [:avalara_entity_use_code_id, :exemption_number, :vat_id]
  Spree::PermittedAttributes.user_attributes.push(*(avatax_user_attributes - Spree::PermittedAttributes.user_attributes))
  Rails.application.config.spree.calculators.tax_rates << Spree::Calculator::AvalaraTransaction
  Spree::Config.tax_adjuster_class = SolidusAvataxCertified::OrderAdjuster
end
