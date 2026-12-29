# frozen_string_literal: true

module AvataxStubs
  def stub_avatax_documents(total_tax: 0.0)
    stub_request(:post, %r{/transactions/createoradjust}).to_return do |request|
      document = JSON.parse(request.body)['createTransactionModel']
      lines = document['lines'].map { |line| { 'lineNumber' => line['number'], 'taxCalculated' => total_tax } }
      avatax_json('type' => document['type'], 'totalTax' => total_tax, 'lines' => lines)
    end
    stub_request(:post, %r{/void}).to_return { avatax_json('status' => 'Cancelled') }
  end

  def posted_documents
    posted_transactions.pluck('type')
  end

  def returned_amounts
    posted_transactions.select { |document| document['type'] == 'ReturnInvoice' }.map { |document| document['lines'].sum { |line| line['amount'] } }
  end

  def posted_transactions
    WebMock::RequestRegistry.instance.requested_signatures.hash.flat_map do |signature, times|
      next [] unless signature.uri.path.end_with?('/createoradjust')

      [JSON.parse(signature.body)['createTransactionModel']] * times
    end
  end

  def void_requests
    a_request(:post, %r{/void})
  end

  def avatax_json(body)
    { status: 200, headers: { 'Content-Type' => 'application/json' }, body: body.to_json }
  end
end

RSpec.configure do |config|
  config.include AvataxStubs, :avatax_stubs

  config.around(:each, :avatax_stubs) do |example|
    VCR.turned_off { example.run }
  end

  config.before(:each, :avatax_stubs) do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    stub_avatax_documents
  end
end
