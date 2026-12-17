# frozen_string_literal: true

require "graphql"

module DummyGraphQL
  CANDIDATES = [
    {
      id: "1",
      full_name: "Asad Ullah",
      years_of_experience: 7,
      status: "ACTIVE",
      skills: %w[Ruby Rails GraphQL React],
      private_notes: "Strong Backend Lead"
    },
    {
      id: "2",
      full_name: "Sara Khan",
      years_of_experience: 4,
      status: "INTERVIEWING",
      skills: %w[Ruby TypeScript PostgreSQL],
      private_notes: "Great communicator"
    },
    {
      id: "3",
      full_name: "Bilal Ahmed",
      years_of_experience: 2,
      status: "ARCHIVED",
      skills: %w[Python FastAPI],
      private_notes: "Looking for ML roles"
    }
  ].freeze

  class CandidateStatusEnum < GraphQL::Schema::Enum
    description "Current recruiting pipeline status"
    value "ACTIVE", "Actively open to roles"
    value "INTERVIEWING", "Currently interviewing"
    value "ARCHIVED", "No longer active"
  end

  class CandidateFilterInput < GraphQL::Schema::InputObject
    description "Filter criteria for searching candidates"
    argument :skill, String, required: false, description: "Required skill name"
    argument :min_years, Integer, required: false, default_value: 0, description: "Minimum years of experience"
    argument :statuses, [CandidateStatusEnum], required: false, description: "Allowed pipeline statuses"
    argument :nested_and, [CandidateFilterInput], required: false, description: "Recursive AND filters"
  end

  class CandidateType < GraphQL::Schema::Object
    field :id, GraphQL::Types::ID, null: false
    field :full_name, String, null: false
    field :years_of_experience, Integer, null: false
    field :status, CandidateStatusEnum, null: false
    field :skills, [String], null: false
    field :private_notes, String, null: true

    def private_notes
      raise GraphQL::ExecutionError, "Unauthorized to view private notes" unless context[:role] == :admin

      object[:private_notes]
    end
  end

  class UpdateCandidateStatusMutation < GraphQL::Schema::Mutation
    argument :id, GraphQL::Types::ID, required: true
    argument :status, CandidateStatusEnum, required: true

    field :candidate, CandidateType, null: true
    field :errors, [String], null: false

    def resolve(id:, status:)
      return { candidate: nil, errors: ["Admin role required"] } unless context[:role] == :admin

      candidate = CANDIDATES.find { |c| c[:id] == id.to_s }
      return { candidate: nil, errors: ["Candidate not found"] } unless candidate

      { candidate: candidate.merge(status: status), errors: [] }
    end
  end

  class QueryType < GraphQL::Schema::Object
    field :candidate, CandidateType, null: true do
      argument :id, GraphQL::Types::ID, required: true
    end

    field :candidates, [CandidateType], null: false do
      argument :filter, CandidateFilterInput, required: false
      argument :limit, Integer, required: false, default_value: 10
    end

    def candidate(id:)
      CANDIDATES.find { |c| c[:id] == id.to_s }
    end

    def candidates(filter: nil, limit: 10)
      results = CANDIDATES.dup
      if filter
        results.select! { |c| c[:skills].include?(filter[:skill]) } if filter[:skill]
        results.select! { |c| c[:years_of_experience] >= filter[:min_years] } if filter[:min_years]
        results.select! { |c| filter[:statuses].include?(c[:status]) } if filter[:statuses]
      end
      results.first(limit)
    end
  end

  class MutationType < GraphQL::Schema::Object
    field :update_candidate_status, mutation: UpdateCandidateStatusMutation
  end

  class Schema < GraphQL::Schema
    query QueryType
    mutation MutationType
  end
end
