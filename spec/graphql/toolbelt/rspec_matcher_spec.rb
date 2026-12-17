# frozen_string_literal: true

require "spec_helper"
require "graphql/toolbelt/rspec"

RSpec.describe "have_valid_toolbelt_operations RSpec matcher" do
  let(:valid_dir) { File.expand_path("../../support/fixtures/valid", __dir__) }
  let(:invalid_dir) { File.expand_path("../../support/fixtures/invalid", __dir__) }
  let(:mutations_dir) { File.expand_path("../../support/fixtures/mutations", __dir__) }

  it "passes when all operations are valid against the schema" do
    expect(DummyGraphQL::Schema).to have_valid_toolbelt_operations(valid_dir)
  end

  it "fails with helpful diagnostics when operations have schema drift or invalid structure" do
    expect do
      expect(DummyGraphQL::Schema).to have_valid_toolbelt_operations(invalid_dir)
    end.to raise_error(RSpec::Expectations::ExpectationNotMetError, /nonExistentField/)
  end

  it "respects allow_mutations and allowed_mutations options" do
    expect(DummyGraphQL::Schema).not_to have_valid_toolbelt_operations(mutations_dir)
    expect(DummyGraphQL::Schema).to have_valid_toolbelt_operations(
      mutations_dir,
      allowed_mutations: ["UpdateCandidateStatus"]
    )
  end
end
