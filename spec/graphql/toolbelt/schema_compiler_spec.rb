# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::SchemaCompiler do
  subject(:compiler) { described_class.new(DummyGraphQL::Schema) }

  let(:loader) { GraphQL::Toolbelt::Loader.new }

  it "compiles nested InputObjects, Enums, Lists, defaults, and protects against recursive InputObject cycles" do
    op = loader.load_file(
      File.expand_path("../../support/fixtures/valid/search_candidates.graphql", __dir__)
    ).first

    schema = compiler.compile(op.operation_node)

    expect(schema["type"]).to eq("object")
    expect(schema["additionalProperties"]).to be(false)
    expect(schema).not_to have_key("required")

    limit_prop = schema["properties"]["limit"]
    expect(limit_prop).to eq("type" => "integer", "default" => 10)

    filter_prop = schema["properties"]["filter"]
    expect(filter_prop["type"]).to eq("object")
    expect(filter_prop["description"]).to eq("Filter criteria for searching candidates")
    expect(filter_prop["properties"]["skill"]).to eq("type" => "string", "description" => "Required skill name")
    expect(filter_prop["properties"]["minYears"]).to eq(
      "type" => "integer",
      "default" => 0,
      "description" => "Minimum years of experience"
    )

    statuses_prop = filter_prop["properties"]["statuses"]
    expect(statuses_prop["type"]).to eq("array")
    expect(statuses_prop["items"]["type"]).to eq("string")
    expect(statuses_prop["items"]["enum"]).to eq(%w[ACTIVE INTERVIEWING ARCHIVED])

    recursive_prop = filter_prop["properties"]["nestedAnd"]
    expect(recursive_prop["type"]).to eq("array")
    expect(recursive_prop["items"]["type"]).to eq("object")
  end

  it "marks NonNull variables without default values as required" do
    op = loader.load_file(
      File.expand_path("../../support/fixtures/mutations/update_candidate_status.graphql", __dir__)
    ).first

    schema = compiler.compile(op.operation_node)

    expect(schema["required"]).to eq(%w[id status])
    expect(schema["properties"]["id"]).to eq("type" => "string")
    expect(schema["properties"]["status"]["enum"]).to eq(%w[ACTIVE INTERVIEWING ARCHIVED])
  end
end
