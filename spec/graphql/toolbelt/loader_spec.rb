# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::Loader do
  subject(:loader) { described_class.new }

  let(:valid_dir) { File.expand_path("../../support/fixtures/valid", __dir__) }

  describe "#load_directory" do
    it "loads all .graphql files sorted by path and extracts comments and metadata tags" do
      ops = loader.load_directory(valid_dir)

      expect(ops.map(&:operation_name)).to eq(%w[GetCandidate SearchCandidates])
      expect(ops.map(&:tool_name)).to eq(%w[fetch_candidate_by_id search_candidates])

      get_op = ops.first
      expect(get_op.description).to eq("Fetch a single candidate by ID.")
      expect(get_op.annotations).to eq(open_world_hint: false)
      expect(get_op.operation_type).to eq("query")

      search_op = ops.last
      expect(search_op.description).to eq(
        "Search candidates using structured filters and an optional result limit.\nReturns public profile details only."
      )
    end

    it "raises LoadError when the directory does not exist" do
      expect { loader.load_directory("/non/existent/path") }.to raise_error(
        GraphQL::Toolbelt::LoadError,
        /does not exist/
      )
    end
  end

  describe "#load_string" do
    it "raises LoadError on invalid GraphQL syntax" do
      expect { loader.load_string("query Broken {") }.to raise_error(
        GraphQL::Toolbelt::LoadError,
        /syntax error/i
      )
    end

    it "raises LoadError when no operations are present" do
      expect { loader.load_string("fragment OnlyFrag on Candidate { id }") }.to raise_error(
        GraphQL::Toolbelt::LoadError,
        /No GraphQL operation found/
      )
    end

    it "parses @title, @param, and repeated @meta tags cleanly" do
      source = <<~GRAPHQL
        # Fetch candidate summary with review details.
        # @title Get Candidate Summary
        # @param id Numeric ID or UUID.
        # @meta resource Candidate
        # @meta ability read:Candidate
        # @meta ability read:Review
        query GetSummary($id: ID!) {
          candidate(id: $id) { id }
        }
      GRAPHQL

      op = loader.load_string(source).first
      expect(op.title).to eq("Get Candidate Summary")
      expect(op.description).to eq("Fetch candidate summary with review details.")
      expect(op.param_descriptions).to eq("id" => "Numeric ID or UUID.")
      expect(op.meta).to eq(
        "resource" => ["Candidate"],
        "ability" => %w[read:Candidate read:Review]
      )
    end
  end
end
