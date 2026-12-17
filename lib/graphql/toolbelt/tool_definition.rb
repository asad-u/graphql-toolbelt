# frozen_string_literal: true

module GraphQL
  module Toolbelt
    class ToolDefinition
      attr_reader :name,
                  :title,
                  :operation_name,
                  :operation_type,
                  :description,
                  :param_descriptions,
                  :meta,
                  :document,
                  :query_string,
                  :input_schema,
                  :annotations,
                  :source_path

      def initialize(
        name:,
        operation_name:,
        operation_type:,
        description:,
        document:,
        query_string:,
        input_schema:,
        title: nil,
        param_descriptions: {},
        meta: {},
        annotations: {},
        source_path: nil
      )
        @name = name.to_s.freeze
        @title = title&.to_s&.freeze
        @operation_name = operation_name.to_s.freeze
        @operation_type = operation_type.to_s.freeze
        @description = description.to_s.freeze
        @param_descriptions = param_descriptions.transform_keys(&:to_s).freeze
        @meta = normalize_meta(meta).freeze
        @document = document
        @query_string = query_string.to_s.freeze
        @input_schema = input_schema
        @annotations = default_annotations.merge(annotations).freeze
        @source_path = source_path&.to_s&.freeze
        freeze
      end

      def query?
        operation_type == "query"
      end

      def mutation?
        operation_type == "mutation"
      end

      def meta_values(key)
        @meta[key.to_s] || []
      end

      def meta_value(key)
        meta_values(key).first
      end

      private

      def normalize_meta(raw_meta)
        raw_meta.each_with_object({}) do |(key, values), acc|
          acc[key.to_s] = Array(values).map(&:to_s).freeze
        end
      end

      def default_annotations
        if mutation?
          {
            read_only_hint: false,
            destructive_hint: true,
            idempotent_hint: false,
            open_world_hint: false
          }
        else
          {
            read_only_hint: true,
            destructive_hint: false,
            idempotent_hint: true,
            open_world_hint: false
          }
        end
      end
    end
  end
end
