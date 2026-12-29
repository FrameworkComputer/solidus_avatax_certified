# frozen_string_literal: true

require 'spec_helper'

describe Spree::AvalaraEntityUseCode do
  it { is_expected.to have_many :users }
end
