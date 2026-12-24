type
        TokenKind = enum
                tkEnd
                tkAtom
                tkOpen
                tkClose
                tkNot
                tkAnd
                tkOr

        InstructionKind = enum
                opAtom
                opNot
                opAnd
                opOr

        Instruction = object
                case kind: InstructionKind
                of opAtom:
                        tag: string
                of opAnd, opOr:
                        target: int
                of opNot:
                        discard

        TagExpression* = object
                code: seq[Instruction]

        OperatorKind = enum
                pendingGroup
                pendingOr
                pendingAnd
                pendingNot # Increasing precedence.

        Operator = object
                kind: OperatorKind
                mark: int
                        # Source offset for a group, instruction index for a binary operator.

        Parser = object
                source: string
                offset, tokenStart: int
                token: TokenKind
                atom: string

const Whitespace = {' ', '\t', '\n', '\r', '\v', '\f'}

proc syntaxError(offset: int, message: string) {.noreturn.} =
        raise newException(
                ValueError,
                "Invalid tag expression at byte " & $(offset + 1) & ": " & message,
        )

proc advance(parser: var Parser) =
        while parser.offset < parser.source.len and
                        parser.source[parser.offset] in Whitespace:
                inc parser.offset
        parser.tokenStart = parser.offset
        if parser.offset == parser.source.len:
                parser.token = tkEnd
                return

        case parser.source[parser.offset]
        of '(':
                parser.token = tkOpen
                inc parser.offset
        of ')':
                parser.token = tkClose
                inc parser.offset
        else:
                var atom: string
                while parser.offset < parser.source.len:
                        let c = parser.source[parser.offset]
                        if c in Whitespace + {'(', ')'}:
                                break
                        if c == '\\':
                                let escapeStart = parser.offset
                                inc parser.offset
                                if parser.offset == parser.source.len:
                                        syntaxError(escapeStart, "incomplete escape")
                                let escaped = parser.source[parser.offset]
                                if escaped notin Whitespace + {'(', ')', '\\'}:
                                        syntaxError(escapeStart, "illegal escape")
                                atom.add(escaped)
                        else:
                                atom.add(c)
                        inc parser.offset
                case atom
                of "not":
                        parser.token = tkNot
                of "and":
                        parser.token = tkAnd
                of "or":
                        parser.token = tkOr
                else:
                        parser.token = tkAtom
                        parser.atom = move(atom)

proc finishOperator(expression: var TagExpression, op: Operator) =
        case op.kind
        of pendingGroup:
                syntaxError(op.mark, "unmatched '('")
        of pendingNot:
                expression.code.add(Instruction(kind: opNot))
        of pendingAnd, pendingOr:
                # If the left operand decides the result, jump past the right operand.
                expression.code[op.mark].target = expression.code.len

proc compileTagExpression*(expression: string): TagExpression =
        ## Parse and validate an expression once for use with any number of tag sets.
        var parser = Parser(source: expression)
        parser.advance()
        if parser.token == tkEnd:
                return
        var pending: seq[Operator]
        var needsOperand = true
        while true:
                if parser.token != tkEnd and
                                needsOperand != (
                                        parser.token in {tkAtom, tkNot, tkOpen}
                                ):
                        if needsOperand:
                                syntaxError(
                                        parser.tokenStart,
                                        "expected a tag, 'not', or '('",
                                )
                        syntaxError(parser.tokenStart, "expected an operator")

                case parser.token
                of tkAtom:
                        result.code.add(
                                Instruction(kind: opAtom, tag: move(parser.atom))
                        )
                of tkNot:
                        pending.add(Operator(kind: pendingNot))
                of tkOpen:
                        pending.add(
                                Operator(kind: pendingGroup, mark: parser.tokenStart)
                        )
                of tkClose:
                        while pending.len > 0 and pending[^1].kind != pendingGroup:
                                result.finishOperator(pending.pop())
                        if pending.len == 0:
                                syntaxError(parser.tokenStart, "unmatched ')'")
                        discard pending.pop()
                of tkAnd, tkOr:
                        let op = if parser.token == tkAnd: pendingAnd else: pendingOr
                        while pending.len > 0 and pending[^1].kind >= op:
                                result.finishOperator(pending.pop())
                        pending.add(Operator(kind: op, mark: result.code.len))
                        result.code.add(
                                Instruction(
                                        kind: (if op == pendingAnd: opAnd else: opOr)
                                )
                        )
                of tkEnd:
                        if needsOperand:
                                syntaxError(
                                        parser.tokenStart,
                                        "expected a tag, 'not', or '('",
                                )
                        break

                needsOperand = parser.token notin {tkAtom, tkClose}
                parser.advance()

        while pending.len > 0:
                result.finishOperator(pending.pop())

proc evaluate*(expression: TagExpression, tags: openArray[string]): bool =
        ## Evaluate against exact tag names. An empty expression matches every tag set.
        if expression.code.len == 0:
                return true
        var pc = 0
        while pc < expression.code.len:
                case expression.code[pc].kind
                of opAtom:
                        result = expression.code[pc].tag in tags
                of opNot:
                        result = not result
                of opAnd:
                        if not result:
                                pc = expression.code[pc].target
                                continue
                of opOr:
                        if result:
                                pc = expression.code[pc].target
                                continue
                inc pc

proc matchesTags*(expression: string, tags: openArray[string]): bool =
        compileTagExpression(expression).evaluate(tags)
