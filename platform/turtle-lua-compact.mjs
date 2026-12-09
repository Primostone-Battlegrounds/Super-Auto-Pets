// Deterministic, zero-dependency Lua 5.3/5.4 lexer, scope-aware local/parameter
// renamer, and line-preserving token compactor for native Miliastra bundles.

const LUA_KEYWORDS = new Set([
  'and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for',
  'function', 'goto', 'if', 'in', 'local', 'nil', 'not', 'or',
  'repeat', 'return', 'then', 'true', 'until', 'while',
]);

const DEFAULT_PINNED = new Set(['_ENV', '_G', 'self']);

const FIRST_CHARS = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
const NEXT_CHARS = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_';

function makeIdentifier(index) {
  if (index < FIRST_CHARS.length) return FIRST_CHARS[index];
  let n = index - FIRST_CHARS.length;
  let len = 2;
  let span = FIRST_CHARS.length * NEXT_CHARS.length;
  while (n >= span) {
    n -= span;
    len += 1;
    span *= NEXT_CHARS.length;
  }
  const restSpan = span / FIRST_CHARS.length;
  let out = FIRST_CHARS[Math.floor(n / restSpan)];
  let rem = n % restSpan;
  for (let i = len - 2; i >= 0; i--) {
    const base = NEXT_CHARS.length ** i;
    out += NEXT_CHARS[Math.floor(rem / base)];
    rem %= base;
  }
  return out;
}

function isIdentStart(ch) {
  return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch === '_';
}

function isIdentPart(ch) {
  return isIdentStart(ch) || (ch >= '0' && ch <= '9');
}

function isDigit(ch) {
  return ch >= '0' && ch <= '9';
}

function isHexDigit(ch) {
  return isDigit(ch) || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F');
}

function countLineBreaks(text) {
  let count = 0;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (c === '\n') {
      count += 1;
      if (text[i + 1] === '\r') i += 1;
    } else if (c === '\r') {
      count += 1;
      if (text[i + 1] === '\n') i += 1;
    }
  }
  return count;
}

function matchLongBracketOpen(source, pos) {
  if (source[pos] !== '[') return -1;
  let i = pos + 1;
  while (source[i] === '=') i += 1;
  return source[i] === '[' ? i - pos - 1 : -1;
}

function scanLongBracket(source, pos, eqCount) {
  const n = source.length;
  let i = pos + 2 + eqCount;
  const close = `]${'='.repeat(eqCount)}]`;
  const idx = source.indexOf(close, i);
  if (idx === -1) {
    throw new SyntaxError(`Unterminated Lua long bracket at offset ${pos}`);
  }
  return idx + close.length;
}

export function tokenizeLua(source) {
  const tokens = [];
  const n = source.length;
  let i = 0;
  let line = 1;

  // Optional shebang on line 1.
  if (source.startsWith('#!')) {
    while (i < n && source[i] !== '\n' && source[i] !== '\r') i += 1;
  }

  while (i < n) {
    const ch = source[i];

    // Whitespace
    if (ch === ' ' || ch === '\t' || ch === '\v' || ch === '\f') {
      i += 1;
      continue;
    }
    if (ch === '\n' || ch === '\r') {
      if ((ch === '\r' && source[i + 1] === '\n') || (ch === '\n' && source[i + 1] === '\r')) {
        i += 2;
      } else {
        i += 1;
      }
      line += 1;
      continue;
    }

    // Comments
    if (ch === '-' && source[i + 1] === '-') {
      const eqCount = matchLongBracketOpen(source, i + 2);
      if (eqCount >= 0) {
        const end = scanLongBracket(source, i + 2, eqCount);
        line += countLineBreaks(source.slice(i, end));
        i = end;
      } else {
        i += 2;
        while (i < n && source[i] !== '\n' && source[i] !== '\r') i += 1;
      }
      continue;
    }

    const start = i;
    const startLine = line;

    // Long string literal
    const eqCount = matchLongBracketOpen(source, i);
    if (eqCount >= 0) {
      const end = scanLongBracket(source, i, eqCount);
      const raw = source.slice(start, end);
      line += countLineBreaks(raw);
      tokens.push({ type: 'string', value: raw, line: startLine, endLine: line, start, end, long: true });
      i = end;
      continue;
    }

    // Short string literal
    if (ch === '"' || ch === "'") {
      const quote = ch;
      i += 1;
      while (i < n && source[i] !== quote) {
        const c = source[i];
        if (c === '\\') {
          i += 1;
          if (i >= n) throw new SyntaxError(`Unterminated escape in Lua string at line ${startLine}`);
          if (source[i] === '\r' && source[i + 1] === '\n') {
            i += 2;
            line += 1;
          } else if (source[i] === '\n' && source[i + 1] === '\r') {
            i += 2;
            line += 1;
          } else if (source[i] === '\n' || source[i] === '\r') {
            i += 1;
            line += 1;
          } else if (source[i] === 'z') {
            i += 1;
            while (i < n && (source[i] === ' ' || source[i] === '\t' || source[i] === '\v'
              || source[i] === '\f' || source[i] === '\n' || source[i] === '\r')) {
              if (source[i] === '\r' && source[i + 1] === '\n') {
                i += 2;
                line += 1;
              } else if (source[i] === '\n' && source[i + 1] === '\r') {
                i += 2;
                line += 1;
              } else if (source[i] === '\n' || source[i] === '\r') {
                i += 1;
                line += 1;
              } else {
                i += 1;
              }
            }
          } else {
            i += 1;
          }
          continue;
        }
        if (c === '\n' || c === '\r') {
          throw new SyntaxError(`Unescaped newline in Lua string at line ${startLine}`);
        }
        i += 1;
      }
      if (i >= n) throw new SyntaxError(`Unterminated Lua string at line ${startLine}`);
      i += 1;
      const raw = source.slice(start, i);
      tokens.push({ type: 'string', value: raw, line: startLine, endLine: line, start, end: i, long: false });
      continue;
    }

    // Numeric literal
    if (isDigit(ch) || (ch === '.' && isDigit(source[i + 1]))) {
      if (ch === '0' && (source[i + 1] === 'x' || source[i + 1] === 'X')) {
        i += 2;
        while (i < n && isHexDigit(source[i])) i += 1;
        if (source[i] === '.') {
          i += 1;
          while (i < n && isHexDigit(source[i])) i += 1;
        }
        if (source[i] === 'p' || source[i] === 'P') {
          i += 1;
          if (source[i] === '+' || source[i] === '-') i += 1;
          while (i < n && isDigit(source[i])) i += 1;
        }
      } else {
        while (i < n && isDigit(source[i])) i += 1;
        if (source[i] === '.') {
          i += 1;
          while (i < n && isDigit(source[i])) i += 1;
        }
        if (source[i] === 'e' || source[i] === 'E') {
          i += 1;
          if (source[i] === '+' || source[i] === '-') i += 1;
          while (i < n && isDigit(source[i])) i += 1;
        }
      }
      tokens.push({ type: 'number', value: source.slice(start, i), line: startLine, endLine: line, start, end: i });
      continue;
    }

    // Identifier / Keyword
    if (isIdentStart(ch)) {
      i += 1;
      while (i < n && isIdentPart(source[i])) i += 1;
      const value = source.slice(start, i);
      const type = LUA_KEYWORDS.has(value) ? 'keyword' : 'ident';
      tokens.push({ type, value, line: startLine, endLine: line, start, end: i });
      continue;
    }

    // Multi-character operators & punctuators
    const three = source.slice(i, i + 3);
    if (three === '...') {
      i += 3;
      tokens.push({ type: 'punct', value: '...', line: startLine, endLine: line, start, end: i });
      continue;
    }
    const two = source.slice(i, i + 2);
    if (two === '..' || two === '==' || two === '~=' || two === '<=' || two === '>='
      || two === '//' || two === '<<' || two === '>>' || two === '::') {
      i += 2;
      tokens.push({ type: 'punct', value: two, line: startLine, endLine: line, start, end: i });
      continue;
    }

    // Single-character punctuators / operators
    if ('+-*/%^#&~|<>=(){}[];:,.'.includes(ch)) {
      i += 1;
      tokens.push({ type: 'punct', value: ch, line: startLine, endLine: line, start, end: i });
      continue;
    }

    throw new SyntaxError(`Unexpected character ${JSON.stringify(ch)} at Lua line ${startLine}`);
  }

  tokens.push({ type: 'eof', value: '', line, endLine: line, start: n, end: n });
  return tokens;
}

const BINARY_OP_PRECEDENCE = {
  or: [1, 1],
  and: [2, 2],
  '<': [3, 3], '>': [3, 3], '<=': [3, 3], '>=': [3, 3], '~=': [3, 3], '==': [3, 3],
  '|': [4, 4],
  '~': [5, 5],
  '&': [6, 6],
  '<<': [7, 7], '>>': [7, 7],
  '..': [9, 8],
  '+': [10, 10], '-': [10, 10],
  '*': [11, 11], '/': [11, 11], '//': [11, 11], '%': [11, 11],
  '^': [14, 13],
};

const UNARY_PRECEDENCE = 12;
const BLOCK_FOLLOW = new Set(['else', 'elseif', 'end', 'until']);

function createScope(parent) {
  const scope = {
    parent,
    children: [],
    env: new Map(),
    bindings: [],
    usedBindings: new Set(),
    freeGlobals: new Set(),
    subtreeGlobals: new Set(),
    subtreeOuterBindings: new Set(),
  };
  if (parent) parent.children.push(scope);
  return scope;
}

function analyzeLuaScopes(tokens, pinnedSet) {
  let pos = 0;
  const rootScope = createScope(null);
  let scope = rootScope;

  const peek = (offset = 0) => tokens[pos + offset] ?? tokens[tokens.length - 1];
  const next = () => tokens[pos++];
  const isKw = (kw, offset = 0) => {
    const t = peek(offset);
    return t.type === 'keyword' && t.value === kw;
  };
  const isPunct = (val, offset = 0) => {
    const t = peek(offset);
    return t.type === 'punct' && t.value === val;
  };
  const expectKw = kw => {
    const t = next();
    if (t.type !== 'keyword' || t.value !== kw) {
      throw new SyntaxError(`Expected Lua keyword '${kw}', got ${t.type} '${t.value}' at line ${t.line}`);
    }
    return t;
  };
  const expectPunct = val => {
    const t = next();
    if (t.type !== 'punct' || t.value !== val) {
      throw new SyntaxError(`Expected Lua '${val}', got ${t.type} '${t.value}' at line ${t.line}`);
    }
    return t;
  };
  const expectIdent = () => {
    const t = next();
    if (t.type !== 'ident') {
      throw new SyntaxError(`Expected Lua identifier, got ${t.type} '${t.value}' at line ${t.line}`);
    }
    return t;
  };

  function pushScope() {
    scope = createScope(scope);
    return scope;
  }
  function popScope() {
    scope = scope.parent;
  }

  function declareLocal(nameToken) {
    const binding = {
      name: nameToken.value,
      declToken: nameToken,
      refTokens: [],
      scope,
      pinned: pinnedSet.has(nameToken.value),
      renamed: null,
    };
    scope.bindings.push(binding);
    scope.env.set(nameToken.value, binding);
    return binding;
  }

  function declareImplicitPinned(name) {
    const binding = {
      name,
      declToken: null,
      refTokens: [],
      scope,
      pinned: true,
      renamed: name,
    };
    scope.bindings.push(binding);
    scope.env.set(name, binding);
    return binding;
  }

  function referenceIdent(nameToken) {
    const name = nameToken.value;
    let cur = scope;
    while (cur) {
      const binding = cur.env.get(name);
      if (binding) {
        binding.refTokens.push(nameToken);
        scope.usedBindings.add(binding);
        return;
      }
      cur = cur.parent;
    }
    scope.freeGlobals.add(name);
  }

  function parseBlock() {
    while (peek().type !== 'eof' && !(peek().type === 'keyword' && BLOCK_FOLLOW.has(peek().value))) {
      if (isKw('return')) {
        parseReturnStat();
        break;
      }
      parseStatement();
    }
  }

  function parseReturnStat() {
    expectKw('return');
    if (peek().type !== 'eof' && !isPunct(';') && !(peek().type === 'keyword' && BLOCK_FOLLOW.has(peek().value))) {
      parseExpList();
    }
    if (isPunct(';')) next();
  }

  function parseExpList() {
    parseExp(0);
    while (isPunct(',')) {
      next();
      parseExp(0);
    }
  }

  function parseFuncBody(isMethod) {
    pushScope();
    if (isMethod) declareImplicitPinned('self');
    expectPunct('(');
    if (!isPunct(')')) {
      while (true) {
        if (isPunct('...')) {
          next();
          break;
        }
        declareLocal(expectIdent());
        if (isPunct(',')) {
          next();
        } else {
          break;
        }
      }
    }
    expectPunct(')');
    parseBlock();
    expectKw('end');
    popScope();
  }

  function parseTableConstructor() {
    expectPunct('{');
    while (!isPunct('}')) {
      if (isPunct('[')) {
        next();
        parseExp(0);
        expectPunct(']');
        expectPunct('=');
        parseExp(0);
      } else if (peek().type === 'ident' && isPunct('=', 1)) {
        // Table key identifier: never rename or resolve as variable.
        next();
        next();
        parseExp(0);
      } else {
        parseExp(0);
      }
      if (isPunct(',') || isPunct(';')) {
        next();
      } else {
        break;
      }
    }
    expectPunct('}');
  }

  function parseCallArgs() {
    if (isPunct('(')) {
      next();
      if (!isPunct(')')) parseExpList();
      expectPunct(')');
      return;
    }
    if (isPunct('{')) {
      parseTableConstructor();
      return;
    }
    if (peek().type === 'string') {
      next();
      return;
    }
    const t = peek();
    throw new SyntaxError(`Expected function call arguments, got ${t.type} '${t.value}' at line ${t.line}`);
  }

  function parsePrefixExp() {
    let isCall = false;
    if (isPunct('(')) {
      next();
      parseExp(0);
      expectPunct(')');
    } else {
      referenceIdent(expectIdent());
    }
    while (true) {
      if (isPunct('.')) {
        next();
        expectIdent(); // Field member name: never rename.
        isCall = false;
      } else if (isPunct('[')) {
        next();
        parseExp(0);
        expectPunct(']');
        isCall = false;
      } else if (isPunct(':')) {
        next();
        expectIdent(); // Method name: never rename.
        parseCallArgs();
        isCall = true;
      } else if (isPunct('(') || isPunct('{') || peek().type === 'string') {
        parseCallArgs();
        isCall = true;
      } else {
        break;
      }
    }
    return isCall;
  }

  function parseSimpleExp() {
    const t = peek();
    if (t.type === 'number' || t.type === 'string') {
      next();
      return;
    }
    if (t.type === 'keyword' && (t.value === 'nil' || t.value === 'false' || t.value === 'true')) {
      next();
      return;
    }
    if (isPunct('...')) {
      next();
      return;
    }
    if (isKw('function')) {
      next();
      parseFuncBody(false);
      return;
    }
    if (isPunct('{')) {
      parseTableConstructor();
      return;
    }
    parsePrefixExp();
  }

  function isUnaryOp(tok) {
    if (tok.type === 'keyword' && tok.value === 'not') return true;
    return tok.type === 'punct' && (tok.value === '-' || tok.value === '#' || tok.value === '~');
  }

  function getBinaryOp(tok) {
    if (tok.type === 'keyword' && (tok.value === 'and' || tok.value === 'or')) {
      return BINARY_OP_PRECEDENCE[tok.value];
    }
    if (tok.type === 'punct') return BINARY_OP_PRECEDENCE[tok.value] ?? null;
    return null;
  }

  function parseExp(minPrec) {
    if (isUnaryOp(peek())) {
      next();
      parseExp(UNARY_PRECEDENCE);
    } else {
      parseSimpleExp();
    }
    while (true) {
      const prec = getBinaryOp(peek());
      if (!prec || prec[0] < minPrec) break;
      next();
      parseExp(prec[1]);
    }
  }

  function parseLocalStat() {
    expectKw('local');
    if (isKw('function')) {
      next();
      const fnName = expectIdent();
      // Recursive local functions are visible inside their own body.
      declareLocal(fnName);
      parseFuncBody(false);
      return;
    }
    const decls = [];
    while (true) {
      decls.push(expectIdent());
      // Lua 5.4 optional <const> / <close> attribute
      if (isPunct('<')) {
        next();
        expectIdent();
        expectPunct('>');
      }
      if (isPunct(',')) {
        next();
      } else {
        break;
      }
    }
    // Initializer expressions resolve in enclosing scope BEFORE new locals are visible.
    if (isPunct('=')) {
      next();
      parseExpList();
    }
    for (const tok of decls) declareLocal(tok);
  }

  function parseFunctionStat() {
    expectKw('function');
    referenceIdent(expectIdent());
    while (isPunct('.')) {
      next();
      expectIdent();
    }
    let isMethod = false;
    if (isPunct(':')) {
      next();
      expectIdent();
      isMethod = true;
    }
    parseFuncBody(isMethod);
  }

  function parseIfStat() {
    expectKw('if');
    parseExp(0);
    expectKw('then');
    pushScope();
    parseBlock();
    popScope();
    while (isKw('elseif')) {
      next();
      parseExp(0);
      expectKw('then');
      pushScope();
      parseBlock();
      popScope();
    }
    if (isKw('else')) {
      next();
      pushScope();
      parseBlock();
      popScope();
    }
    expectKw('end');
  }

  function parseWhileStat() {
    expectKw('while');
    parseExp(0);
    expectKw('do');
    pushScope();
    parseBlock();
    popScope();
    expectKw('end');
  }

  function parseRepeatStat() {
    expectKw('repeat');
    pushScope();
    parseBlock();
    expectKw('until');
    // Lua rule: `until` condition sees locals declared inside the `repeat` body.
    parseExp(0);
    popScope();
  }

  function parseForStat() {
    expectKw('for');
    const first = expectIdent();
    if (isPunct('=')) {
      next();
      parseExp(0);
      expectPunct(',');
      parseExp(0);
      if (isPunct(',')) {
        next();
        parseExp(0);
      }
      expectKw('do');
      pushScope();
      declareLocal(first);
      parseBlock();
      popScope();
      expectKw('end');
      return;
    }
    const vars = [first];
    while (isPunct(',')) {
      next();
      vars.push(expectIdent());
    }
    expectKw('in');
    parseExpList();
    expectKw('do');
    pushScope();
    for (const tok of vars) declareLocal(tok);
    parseBlock();
    popScope();
    expectKw('end');
  }

  function parseStatement() {
    if (isPunct(';')) {
      next();
      return;
    }
    if (isPunct('::')) {
      next();
      expectIdent(); // Label name: never rename.
      expectPunct('::');
      return;
    }
    if (isKw('break')) {
      next();
      return;
    }
    if (isKw('goto')) {
      next();
      expectIdent(); // Label target: never rename.
      return;
    }
    if (isKw('do')) {
      next();
      pushScope();
      parseBlock();
      popScope();
      expectKw('end');
      return;
    }
    if (isKw('while')) {
      parseWhileStat();
      return;
    }
    if (isKw('repeat')) {
      parseRepeatStat();
      return;
    }
    if (isKw('if')) {
      parseIfStat();
      return;
    }
    if (isKw('for')) {
      parseForStat();
      return;
    }
    if (isKw('function')) {
      parseFunctionStat();
      return;
    }
    if (isKw('local')) {
      parseLocalStat();
      return;
    }

    // Assignment or function call statement
    const isCall = parsePrefixExp();
    if (isPunct(',') || isPunct('=')) {
      while (isPunct(',')) {
        next();
        parsePrefixExp();
      }
      expectPunct('=');
      parseExpList();
      return;
    }
    if (!isCall) {
      const t = peek();
      throw new SyntaxError(`Unexpected token ${t.type} '${t.value}' after expression at line ${t.line}`);
    }
  }

  parseBlock();
  if (peek().type !== 'eof') {
    const t = peek();
    throw new SyntaxError(`Unexpected trailing Lua token ${t.type} '${t.value}' at line ${t.line}`);
  }
  return rootScope;
}

function isStrictAncestor(ancestor, descendant) {
  let cur = descendant.parent;
  while (cur) {
    if (cur === ancestor) return true;
    cur = cur.parent;
  }
  return false;
}

function computeSubtreeInfo(scope) {
  for (const g of scope.freeGlobals) scope.subtreeGlobals.add(g);
  for (const b of scope.usedBindings) {
    if (isStrictAncestor(b.scope, scope)) scope.subtreeOuterBindings.add(b);
  }
  for (const child of scope.children) {
    computeSubtreeInfo(child);
    for (const g of child.subtreeGlobals) scope.subtreeGlobals.add(g);
    for (const b of child.subtreeOuterBindings) {
      if (isStrictAncestor(b.scope, scope)) scope.subtreeOuterBindings.add(b);
    }
  }
}

function assignScopeNames(scope, pinnedSet) {
  const forbidden = new Set(LUA_KEYWORDS);
  for (const p of pinnedSet) forbidden.add(p);
  for (const g of scope.subtreeGlobals) forbidden.add(g);
  for (const outer of scope.subtreeOuterBindings) {
    if (outer.renamed) forbidden.add(outer.renamed);
  }

  // Reserve pinned bindings in this scope first.
  const renameable = [];
  for (let idx = 0; idx < scope.bindings.length; idx++) {
    const b = scope.bindings[idx];
    if (b.pinned) {
      b.renamed = b.name;
      forbidden.add(b.name);
    } else {
      renameable.push({ binding: b, order: idx, refs: 1 + b.refTokens.length });
    }
  }

  // Assign shortest names to most frequently referenced locals in this scope.
  renameable.sort((a, b) => (b.refs - a.refs) || (a.order - b.order));

  let seq = 0;
  for (const { binding } of renameable) {
    let candidate = '';
    while (true) {
      const nextName = makeIdentifier(seq++);
      if (!forbidden.has(nextName)) {
        candidate = nextName;
        break;
      }
    }
    if (binding.name.length < candidate.length && !forbidden.has(binding.name)) {
      candidate = binding.name;
    }
    binding.renamed = candidate;
    forbidden.add(candidate);
    if (binding.declToken) binding.declToken.value = candidate;
    for (const ref of binding.refTokens) ref.value = candidate;
  }

  for (const child of scope.children) assignScopeNames(child, pinnedSet);
}

function needsSpace(prev, next) {
  const prevWord = prev.type === 'ident' || prev.type === 'keyword';
  const nextWord = next.type === 'ident' || next.type === 'keyword';
  const prevNum = prev.type === 'number';
  const nextNum = next.type === 'number';

  if ((prevWord || prevNum) && (nextWord || nextNum)) return true;

  const p = prev.value;
  const n = next.value;
  const pLast = p[p.length - 1];
  const nFirst = n[0];

  if (prevNum && nFirst === '.') return true;
  if (pLast === '.' && (nFirst === '.' || nextNum)) return true;
  if (pLast === '-' && nFirst === '-') return true;
  if (pLast === '/' && nFirst === '/') return true;
  if (pLast === '[' && (nFirst === '[' || nFirst === '=')) return true;
  if (pLast === '<' && (nFirst === '<' || nFirst === '=')) return true;
  if (pLast === '>' && (nFirst === '>' || nFirst === '=')) return true;
  if ((pLast === '=' || pLast === '~') && nFirst === '=') return true;
  if (pLast === ':' && nFirst === ':') return true;
  if (prevNum && (pLast === 'e' || pLast === 'E' || pLast === 'p' || pLast === 'P') && (nFirst === '+' || nFirst === '-')) {
    return true;
  }
  return false;
}

function emitCompactLua(tokens) {
  const parts = [];
  let prev = null;
  for (const tok of tokens) {
    const lineGap = tok.line - (prev?.endLine ?? 1);
    if (lineGap > 0) {
      parts.push('\n'.repeat(lineGap));
    } else if (prev && tok.type !== 'eof' && needsSpace(prev, tok)) {
      parts.push(' ');
    }
    if (tok.type === 'eof') break;
    parts.push(tok.value);
    prev = tok;
  }
  return parts.join('');
}

export function compactLua(source, { pinned = [] } = {}) {
  const tokens = tokenizeLua(source);
  const pinnedSet = new Set(DEFAULT_PINNED);
  for (const name of pinned) pinnedSet.add(name);
  const rootScope = analyzeLuaScopes(tokens, pinnedSet);
  computeSubtreeInfo(rootScope);
  assignScopeNames(rootScope, pinnedSet);
  return emitCompactLua(tokens);
}
