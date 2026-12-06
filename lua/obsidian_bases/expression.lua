--- Public expression API. User text is tokenized and interpreted, never compiled.
local parser = require "obsidian_bases.expression.parser"
local evaluator = require "obsidian_bases.expression.evaluator"
local errors = require "obsidian_bases.expression.errors"
local values = require "obsidian_bases.functions"

return {
  parse = parser.parse,
  evaluate = evaluator.evaluate,
  field = evaluator.field,
  truth = values.truth,
  fail = errors.fail,
}
