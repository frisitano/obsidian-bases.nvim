--- Bounded AST parser/evaluator. User text is never compiled as Lua.
local values = require "obsidian_bases.functions"
local M = {}
local precedence = {
  ["||"] = 1,
  ["&&"] = 2,
  ["=="] = 3,
  ["!="] = 3,
  ["<"] = 3,
  [">"] = 3,
  ["<="] = 3,
  [">="] = 3,
  ["+"] = 4,
  ["-"] = 4,
  ["*"] = 5,
  ["/"] = 5,
  ["%"] = 5,
}

---@return never
function M.fail(code, location, message, offset)
  -- Lua permits structured error objects; preserve them at the API boundary.
  -- selene: allow(incorrect_standard_library_use)
  error({ code = code, location = location, message = message, offset = offset }, 0)
end
M.truth = values.truth

function M.parse(source, location)
  if type(source) ~= "string" or #source > 16384 then
    M.fail("expression", location, "Expected expression of at most 16384 bytes")
  end
  local tokens, pos = {}, 1
  while pos <= #source do
    local c, start = source:sub(pos, pos), pos
    if c:match "%s" then
      pos = pos + 1
    elseif c == '"' or c == "'" then
      local quote, chars = c, {}
      pos = pos + 1
      while pos <= #source and source:sub(pos, pos) ~= quote do
        c = source:sub(pos, pos)
        if c == "\\" then
          pos = pos + 1
          c = ({ n = "\n", t = "\t", r = "\r", ['"'] = '"', ["'"] = "'", ["\\"] = "\\" })[source:sub(pos, pos)]
          if not c then
            M.fail("expression", location, "Unsupported string escape", pos)
          end
        end
        chars[#chars + 1] = c
        pos = pos + 1
      end
      if pos > #source then
        M.fail("expression", location, "Unterminated string", start)
      end
      pos = pos + 1
      tokens[#tokens + 1] = { kind = "literal", value = table.concat(chars), offset = start }
    else
      local tail = source:sub(pos)
      local word = tail:match "^[%a_][%w_]*"
      local number = tail:match "^%d+%.?%d*[eE][+-]?%d+" or tail:match "^%d+%.?%d*"
      local op = tail:sub(1, 2)
      if word then
        tokens[#tokens + 1] = { kind = "word", value = word, offset = start }
        pos = pos + #word
      elseif number then
        local n = tonumber(number)
        if not n or n == math.huge then
          M.fail("type", location, "Number outside finite range", start)
        end
        tokens[#tokens + 1] = { kind = "literal", value = n, offset = start }
        pos = pos + #number
      elseif precedence[op] then
        tokens[#tokens + 1] = { kind = op, offset = start }
        pos = pos + 2
      elseif c:match "[()%[%]{},.:!+<>*/%%%-]" then
        tokens[#tokens + 1] = { kind = c, offset = start }
        pos = pos + 1
      else
        M.fail("expression", location, "Unsupported token", pos)
      end
    end
    if #tokens > 2048 then
      M.fail("expression", location, "Expression token limit exceeded", pos)
    end
  end
  tokens[#tokens + 1] = { kind = "end", offset = #source + 1 }
  local index, depth = 1, 0
  local function peek()
    return tokens[index] or { kind = "end", offset = #source + 1 }
  end
  local function take(kind)
    local t = peek()
    if kind and t.kind ~= kind then
      M.fail("expression", location, "Expected " .. kind, t.offset)
    end
    index = index + 1
    return t
  end
  ---@type fun(minimum: integer): table
  local parse
  local function arguments()
    take "("
    local args = {}
    if peek().kind ~= ")" then
      args[1] = parse(1)
      while peek().kind == "," do
        take ","
        args[#args + 1] = parse(1)
      end
    end
    take ")"
    return args
  end
  parse = function(minimum)
    depth = depth + 1
    if depth > 64 then
      M.fail("expression", location, "Expression nesting limit exceeded", peek().offset)
    end
    local t, node = take(), nil
    if t.kind == "literal" then
      node = { kind = "literal", value = t.value }
    elseif t.kind == "!" or t.kind == "-" or t.kind == "+" then
      node = { kind = "unary", op = t.kind, right = parse(6) }
    elseif t.kind == "(" then
      node = parse(1)
      take ")"
    elseif t.kind == "[" then
      local items = {}
      if peek().kind ~= "]" then
        items[1] = parse(1)
        while peek().kind == "," do
          take ","
          items[#items + 1] = parse(1)
        end
      end
      take "]"
      node = { kind = "list", items = items }
    elseif t.kind == "{" then
      local items, seen = {}, {}
      while peek().kind ~= "}" do
        local key = take()
        if (key.kind ~= "word" and key.kind ~= "literal") or type(key.value) ~= "string" then
          M.fail("expression", location, "Expected object key", key.offset)
        end
        if seen[key.value] then
          M.fail("expression", location, "Duplicate object key", key.offset)
        end
        seen[key.value] = true
        take ":"
        items[#items + 1] = { key = key.value, value = parse(1) }
        if peek().kind ~= "," then
          break
        end
        take ","
      end
      take "}"
      node = { kind = "object", items = items }
    elseif t.kind == "word" then
      local name = t.value
      if name == "true" or name == "false" or name == "null" then
        node = { kind = "literal", value = name == "true" }
        if name == "null" then
          node.value = nil
        end
      elseif peek().kind == "(" then
        if not values.globals[name] then
          M.fail("unsupported", location, "Unsupported function: " .. name, t.offset)
        end
        local args = arguments()
        if name == "if" and (#args < 2 or #args > 3) then
          M.fail("expression", location, "if expects two or three arguments", t.offset)
        end
        node = { kind = "call", name = name, args = args }
      else
        node = { kind = "field", parts = { name } }
      end
    else
      M.fail("expression", location, "Expected literal, field or function", t.offset)
    end
    ---@cast node table
    while peek().kind == "." or peek().kind == "[" do
      if peek().kind == "." then
        take "."
        local member = take "word"
        if peek().kind == "(" then
          if not values.methods[member.value] then
            M.fail("unsupported", location, "Unsupported method: " .. member.value, member.offset)
          end
          node = { kind = "method", receiver = node, name = member.value, args = arguments() }
        elseif node.kind == "field" then
          node.parts[#node.parts + 1] = member.value
        else
          node = { kind = "access", receiver = node, key = { kind = "literal", value = member.value } }
        end
      else
        take "["
        local key = parse(1)
        take "]"
        node = { kind = "access", receiver = node, key = key }
      end
    end
    while (precedence[peek().kind] or 0) >= minimum do
      local op = take().kind
      node = { kind = "binary", op = op, left = node, right = parse(precedence[op] + 1) }
    end
    depth = depth - 1
    return node
  end
  local root = parse(1)
  take "end"
  return root
end

function M.field(parts, env)
  local first, value, start = parts[1], env.note, 1
  if env.locals and env.locals[first] ~= nil then
    value, start = env.locals[first], 2
  elseif first == "this" then
    value, start = env.this, 2
  elseif first == "note" then
    start = 2
  elseif first == "file" then
    value, start = env.file, 2
  elseif first == "formula" then
    if #parts ~= 2 then
      M.fail("unsupported", env.location, "Expected formula.name")
    end
    if not env.formula then
      M.fail("unsupported", env.location, "Formula references unavailable in this scope")
    end
    return env.formula(parts[2])
  end
  for i = start, #parts do
    value = values.property(value, parts[i])
  end
  if value ~= vim.NIL then
    return value
  end
end

function M.evaluate(node, env)
  env.steps = (env.steps or 0) + 1
  if env.steps > 100000 then
    M.fail("resource", env.location, "Expression work budget exceeded")
  end
  local function fail(code, message)
    M.fail(code, env.location, message)
  end
  local function eval(n)
    if n then
      return M.evaluate(n, env)
    end
  end
  local kind = node.kind
  if kind == "literal" then
    return node.value
  end
  if kind == "field" then
    return M.field(node.parts, env)
  end
  if kind == "access" then
    local key = eval(node.key)
    if type(key) ~= "string" and (type(key) ~= "number" or key < 0 or key % 1 ~= 0) then
      fail("type", "Expected property name or nonnegative list index")
    end
    return values.property(eval(node.receiver), key)
  end
  if kind == "list" or kind == "object" then
    local out, add = values.builder(env, fail, kind)
    for i, item in ipairs(node.items) do
      local v = eval(kind == "list" and item or item.value)
      add(kind == "list" and i or item.key, v == nil and vim.NIL or v)
    end
    return out
  end
  if kind == "call" or kind == "method" then
    if kind == "call" and node.name == "if" then
      if M.truth(eval(node.args[1])) then
        return eval(node.args[2])
      end
      return eval(node.args[3])
    end
    local receiver
    if kind == "method" then
      receiver = eval(node.receiver)
    end
    if kind == "method" and (node.name == "map" or node.name == "filter" or node.name == "reduce") then
      if values.kind(receiver) ~= "list" or #node.args ~= (node.name == "reduce" and 2 or 1) then
        fail("type", "Invalid list transformation")
      end
      local saved, acc = env.locals, eval(node.args[2])
      local out, add = values.builder(env, fail, "list")
      for i, item in ipairs(receiver) do
        env.locals =
          vim.tbl_extend("force", saved or {}, { value = item, index = i - 1, acc = acc == nil and vim.NIL or acc })
        local v = eval(node.args[1])
        if node.name == "reduce" then
          acc = v
        elseif node.name == "map" then
          add(#out + 1, v == nil and vim.NIL or v)
        elseif M.truth(v) then
          add(#out + 1, item)
        end
      end
      env.locals = saved
      if node.name == "reduce" then
        return values.bound(acc, env, fail)
      end
      return values.bound(out, env, fail)
    end
    local args = {}
    for i, arg in ipairs(node.args) do
      local v = eval(arg)
      args[i] = v == nil and vim.NIL or v
    end
    if kind == "call" then
      for _, arg in ipairs(args) do
        values.bound(arg, env, fail)
      end
      return values.bound(values.global(node.name, args, env, fail), env, fail)
    end
    values.bound(receiver, env, fail)
    for _, arg in ipairs(args) do
      values.bound(arg, env, fail)
    end
    return values.bound(values.method(receiver, node.name, args, env, fail), env, fail)
  end
  if kind == "unary" then
    local b = eval(node.right)
    if node.op == "!" then
      return not M.truth(b)
    end
    if type(b) ~= "number" then
      fail("type", "Unary arithmetic expects number")
    end
    return node.op == "-" and -b or b
  end
  local op = node.op
  if op == "&&" then
    return M.truth(eval(node.left)) and M.truth(eval(node.right))
  end
  if op == "||" then
    return M.truth(eval(node.left)) or M.truth(eval(node.right))
  end
  local a, b = eval(node.left), eval(node.right)
  local ka, kb = values.kind(a), values.kind(b)
  if type(a) == "table" then
    values.bound(a, env, fail)
  end
  if type(b) == "table" then
    values.bound(b, env, fail)
  end
  if op == "==" then
    return values.equal(a, b)
  end
  if op == "!=" then
    return not values.equal(a, b)
  end
  if op == "<" or op == ">" or op == "<=" or op == ">=" then
    if ka == "null" or kb == "null" then
      return false
    end
    if ka ~= kb then
      fail("type", "Ordered comparison expects matching types")
    end
    local c = values.compare(a, b, fail)
    if op == "<" then
      return c < 0
    elseif op == ">" then
      return c > 0
    elseif op == "<=" then
      return c <= 0
    else
      return c >= 0
    end
  end
  if ka == "date" and (op == "+" or op == "-") then
    if kb == "date" and op == "-" then
      return values.quantity("duration", a.timestamp - b.timestamp, fail)
    end
    local duration = values.duration(b, fail)
    return values.quantity("date", a.timestamp + duration.seconds * (op == "-" and -1 or 1), fail)
  end
  if ka == "duration" then
    if kb == "duration" and (op == "+" or op == "-") then
      return values.quantity("duration", a.seconds + b.seconds * (op == "-" and -1 or 1), fail)
    end
    if kb == "number" and (op == "*" or (op == "/" and b ~= 0)) then
      return values.quantity("duration", op == "*" and a.seconds * b or a.seconds / b, fail)
    end
  end
  if op == "+" and ka == "string" and kb == "string" then
    if #a + #b > 1048576 then
      fail("resource", "String output limit exceeded")
    end
    return a .. b
  end
  if ka ~= "number" or kb ~= "number" then
    fail("type", "Arithmetic expects two numbers, or + with two strings")
  end
  if (op == "/" or op == "%") and b == 0 then
    fail("type", "Division by zero")
  end
  local result
  if op == "+" then
    result = a + b
  elseif op == "-" then
    result = a - b
  elseif op == "*" then
    result = a * b
  elseif op == "/" then
    result = a / b
  elseif op == "%" then
    result = a - math.modf(a / b) * b
  end
  if not result or result ~= result or math.abs(result) == math.huge then
    fail("type", "Arithmetic outside finite range")
  end
  return result
end

return M
