# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::Validator do
  let(:loader) { GraphQL::Toolbelt::Loader.new }
  let(:valid_dir) { File.expand_path("../../support/fixtures/valid", __dir__) }
  let(:mutations_dir) { File.expand_path("../../support/fixtures/mutations", __dir__) }
  let(:invalid_dir) { File.expand_path("../../support/fixtures/invalid", __dir__) }

  it "accepts valid query operations" do
    ops = loader.load_directory(valid_dir)
    validator = described_class.new(schema: DummyGraphQL::Schema)

    expect(validator.validate_all(ops)).to be_empty
    expect(validator.validate_all!(ops)).to be(true)
  end

  it "reports unknown fields and anonymous operations" do
    ops = loader.load_directory(invalid_dir)
    validator = described_class.new(schema: DummyGraphQL::Schema)
    errors = validator.validate_all(ops)

    messages = errors.map { |e| e[:message] }
    expect(messages).to include(a_string_matching(/anonymous operations are not supported/i))
    expect(messages).to include(a_string_matching(/nonExistentField/))
  end

  it "rejects mutations by default unless explicitly allowed" do
    ops = loader.load_directory(mutations_dir)

    strict_validator = described_class.new(schema: DummyGraphQL::Schema)
    expect { strict_validator.validate_all!(ops) }.to raise_error(
      GraphQL::Toolbelt::ValidationError,
      /Mutation 'UpdateCandidateStatus' is not allowed/
    )

    allowlisted_validator = described_class.new(
      schema: DummyGraphQL::Schema,
      allowed_mutations: ["UpdateCandidateStatus"]
    )
    expect(allowlisted_validator.validate_all(ops)).to be_empty
  end

  it "detects duplicate tool names" do
    op1 = loader.load_string("query GetCandidate($id: ID!) { candidate(id: $id) { id } }")
    op2 = loader.load_string("query GetCandidate($id: ID!) { candidate(id: $id) { fullName } }")
    validator = described_class.new(schema: DummyGraphQL::Schema)

    errors = validator.validate_all(op1 + op2)
    expect(errors.map { |e| e[:message] }).to include(a_string_matching(/Duplicate tool name 'get_candidate'/))
  end
end
