# frozen_string_literal: true

require "json"

module GraphQL
  module Toolbelt
    class Result
      attr_reader :tool_name, :data, :errors

      def initialize(tool_name:, data: nil, errors: [], truncated: false)
        @tool_name = tool_name.to_s
        @data = data
        @errors = Array(errors)
        @truncated = truncated
      end

      def success?
        errors.empty?
      end

      def error?
        !success?
      end

      def truncated?
        @truncated
      end

      def to_h
        payload = {}
        payload["data"] = data unless data.nil?
        payload["errors"] = errors unless errors.empty?
        payload["truncated"] = true if truncated?
        payload
      end

      def to_json(*)
        JSON.generate(to_h, *)
      end

      def to_llm_text(max_bytes: nil)
        json = to_json
        return json if max_bytes.nil? || json.bytesize <= max_bytes

        notice = "\n... [truncated: response exceeded #{max_bytes} bytes; refine filters or reduce limit]"
        slice_limit = [max_bytes - notice.bytesize, 0].max
        "#{json.byteslice(0, slice_limit).scrub}#{notice}"
      end
    end
  end
end
