# frozen_string_literal: true

module GraphQL
  module Toolbelt
    module Adapters
      module JsonSchema
        module_function

        def to_anthropic(tools)
          tools.map do |tool|
            {
              "name" => tool.name,
              "description" => tool.description,
              "input_schema" => tool.input_schema
            }
          end
        end

        def to_openai(tools)
          tools.map do |tool|
            {
              "type" => "function",
              "function" => {
                "name" => tool.name,
                "description" => tool.description,
                "parameters" => tool.input_schema
              }
            }
          end
        end
      end
    end
  end
end
