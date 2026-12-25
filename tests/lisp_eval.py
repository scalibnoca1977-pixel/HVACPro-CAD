"""
Lightweight AutoLISP parser and evaluator for testing HVACPro pure-LISP functions
(math, geometry, XDATA codecs, GB standards tables, hydraulics, psychrometrics,
smoke control, and floor heating coil generators) without requiring AutoCAD runtime.
"""

from __future__ import annotations

import fnmatch
import math
import os
from dataclasses import dataclass
from typing import Any


@dataclass(frozen=True)
class Sym:
    name: str

    def __repr__(self) -> str:
        return self.name


@dataclass(frozen=True)
class DottedPair:
    car: Any
    cdr: Any


class Quote:
    def __init__(self, expr: Any) -> None:
        self.expr = expr


def tokenize(src: str) -> list[tuple[str, Any, int]]:
    tokens: list[tuple[str, Any, int]] = []
    i = 0
    n = len(src)
    line = 1
    while i < n:
        ch = src[i]
        if ch == "\n":
            line += 1
            i += 1
            continue
        if ch in " \t\r":
            i += 1
            continue
        if ch == ";":
            if i + 1 < n and src[i + 1] == "|":
                # Block comment ;| ... |;
                end = src.find("|;", i + 2)
                if end == -1:
                    raise SyntaxError(f"Unclosed block comment at line {line}")
                line += src[i : end + 2].count("\n")
                i = end + 2
            else:
                while i < n and src[i] != "\n":
                    i += 1
            continue
        if ch == "(":
            tokens.append(("(", "(", line))
            i += 1
            continue
        if ch == ")":
            tokens.append((")", ")", line))
            i += 1
            continue
        if ch == "'":
            tokens.append(("'", "'", line))
            i += 1
            continue
        if ch == '"':
            start_line = line
            i += 1
            buf: list[str] = []
            closed = False
            while i < n:
                c = src[i]
                if c == "\\":
                    if i + 1 >= n:
                        raise SyntaxError(f"Dangling escape at line {start_line}")
                    nxt = src[i + 1]
                    esc = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"'}.get(nxt, nxt)
                    buf.append(esc)
                    i += 2
                elif c == '"':
                    closed = True
                    i += 1
                    break
                else:
                    if c == "\n":
                        line += 1
                    buf.append(c)
                    i += 1
            if not closed:
                raise SyntaxError(f"Unclosed string literal starting at line {start_line}")
            tokens.append(("STR", "".join(buf), start_line))
            continue

        # Atom (symbol or number or dot)
        j = i
        while j < n and src[j] not in " \t\r\n();\"'":
            j += 1
        atom = src[i:j]
        if atom == ".":
            tokens.append((".", ".", line))
        else:
            tokens.append(("ATOM", atom, line))
        i = j
    return tokens


def parse_atom(atom: str) -> Any:
    up = atom.upper()
    if up == "NIL":
        return None
    if up == "T":
        return True
    try:
        return int(atom)
    except ValueError:
        pass
    try:
        return float(atom)
    except ValueError:
        pass
    return Sym(up)


def parse_all(src: str) -> list[Any]:
    tokens = tokenize(src)
    pos = 0
    n = len(tokens)

    def parse_expr() -> Any:
        nonlocal pos
        if pos >= n:
            raise SyntaxError("Unexpected EOF while parsing expression")
        kind, val, line = tokens[pos]
        if kind == "'":
            pos += 1
            return [Sym("QUOTE"), parse_expr()]
        if kind == "(":
            pos += 1
            items: list[Any] = []
            while True:
                if pos >= n:
                    raise SyntaxError(f"Unclosed '(' starting at line {line}")
                k2, _, l2 = tokens[pos]
                if k2 == ")":
                    pos += 1
                    return items
                if k2 == ".":
                    pos += 1
                    if len(items) != 1:
                        raise SyntaxError(f"Malformed dotted pair at line {l2}")
                    cdr_val = parse_expr()
                    if pos >= n or tokens[pos][0] != ")":
                        raise SyntaxError(f"Expected ')' after dotted pair at line {l2}")
                    pos += 1
                    return DottedPair(items[0], cdr_val)
                items.append(parse_expr())
        if kind == ")":
            raise SyntaxError(f"Unexpected ')' at line {line}")
        if kind == "STR":
            pos += 1
            return val
        if kind == "ATOM":
            pos += 1
            return parse_atom(val)
        raise SyntaxError(f"Unexpected token {kind} at line {line}")

    exprs: list[Any] = []
    while pos < n:
        exprs.append(parse_expr())
    return exprs


def is_truthy(val: Any) -> bool:
    return val is not None and val is not False and val != []


def to_list(val: Any) -> list[Any]:
    if val is None or val is False:
        return []
    if isinstance(val, list):
        return val
    raise TypeError(f"Expected list, got {val!r}")


class AutoLispEnv:
    def __init__(self) -> None:
        self.globals: dict[str, Any] = {"T": True, "NIL": None, "PI": math.pi}
        self.funcs: dict[str, Any] = {}
        self.sysvars: dict[str, Any] = {"LISPSYS": 1, "ACADVER": "25.1", "CLAYER": "0"}
        self._install_builtins()

    def _install_builtins(self) -> None:
        g = self.funcs

        def _car(x: Any) -> Any:
            if isinstance(x, DottedPair):
                return x.car
            if isinstance(x, list) and x:
                return x[0]
            return None

        def _cdr(x: Any) -> Any:
            if isinstance(x, DottedPair):
                return x.cdr
            if isinstance(x, list):
                return x[1:] if len(x) > 1 else None
            return None

        def _cons(a: Any, b: Any) -> Any:
            if b is None or b == []:
                return [a]
            if isinstance(b, list):
                return [a] + b
            return DottedPair(a, b)

        def _assoc(k: Any, al: Any) -> Any:
            for item in to_list(al):
                if _car(item) == k:
                    return item
            return None

        def _member(item: Any, lst: Any) -> Any:
            arr = to_list(lst)
            for idx, x in enumerate(arr):
                if x == item:
                    return arr[idx:]
            return None

        def _append(*lists: Any) -> Any:
            res: list[Any] = []
            for lst in lists:
                res.extend(to_list(lst))
            return res if res else None

        def _angle(p1: list[float], p2: list[float]) -> float:
            ang = math.atan2(p2[1] - p1[1], p2[0] - p1[0])
            if ang < 0:
                ang += 2.0 * math.pi
            return ang

        def _distance(p1: list[float], p2: list[float]) -> float:
            dx = p2[0] - p1[0]
            dy = p2[1] - p1[1]
            dz = (p2[2] if len(p2) > 2 else 0.0) - (p1[2] if len(p1) > 2 else 0.0)
            return math.sqrt(dx * dx + dy * dy + dz * dz)

        def _polar(pt: list[float], ang: float, dist: float) -> list[float]:
            z = pt[2] if len(pt) > 2 else 0.0
            return [pt[0] + dist * math.cos(ang), pt[1] + dist * math.sin(ang), z]

        def _inters(p1: list[float], p2: list[float], p3: list[float], p4: list[float], onseg: Any = True) -> Any:
            x1, y1 = p1[0], p1[1]
            x2, y2 = p2[0], p2[1]
            x3, y3 = p3[0], p3[1]
            x4, y4 = p4[0], p4[1]
            denom = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
            if abs(denom) < 1e-12:
                return None
            t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / denom
            u = -((x1 - x2) * (y1 - y3) - (y1 - y2) * (x1 - x3)) / denom
            if is_truthy(onseg) and not (0.0 <= t <= 1.0 and 0.0 <= u <= 1.0):
                return None
            return [x1 + t * (x2 - x1), y1 + t * (y2 - y1), 0.0]

        def _plus(*args: Any) -> Any:
            if not args:
                return 0
            return sum(args)

        def _minus(*args: Any) -> Any:
            if len(args) == 1:
                return -args[0]
            res = args[0]
            for a in args[1:]:
                res -= a
            return res

        def _mul(*args: Any) -> Any:
            res: Any = 1
            for a in args:
                res *= a
            return res

        def _div(*args: Any) -> Any:
            if len(args) == 1:
                return args[0]
            res = args[0]
            for a in args[1:]:
                if isinstance(res, int) and isinstance(a, int):
                    res = int(res / a)
                else:
                    res = res / a
            return res

        def _rtos(num: float, mode: int = 2, prec: int = 4) -> str:
            return f"{float(num):.{int(prec)}f}"

        def _substr(s: str, start: int, length: int | None = None) -> str:
            idx = max(0, int(start) - 1)
            if length is None:
                return s[idx:]
            return s[idx : idx + int(length)]

        def _type(v: Any) -> Sym | None:
            if v is None:
                return None
            if isinstance(v, bool):
                return Sym("SYM")
            if isinstance(v, int):
                return Sym("INT")
            if isinstance(v, float):
                return Sym("REAL")
            if isinstance(v, str):
                return Sym("STR")
            if isinstance(v, (list, DottedPair)):
                return Sym("LIST")
            return Sym("SYM")

        def _atof(s: str) -> float:
            try:
                return float(s.strip())
            except ValueError:
                return 0.0

        def _atoi(s: str) -> int:
            try:
                return int(float(s.strip()))
            except ValueError:
                return 0

        def _atan(*args: float) -> float:
            if len(args) == 1:
                return math.atan(args[0])
            return math.atan2(args[0], args[1])

        def _mapcar(fn: Any, *lists: Any) -> Any:
            fn_obj = self._resolve_callable(fn)
            arrs = [to_list(lst) for lst in lists]
            if not arrs:
                return None
            out = [fn_obj(*vals) for vals in zip(*arrs)]
            return out if out else None

        def _apply(fn: Any, arglist: Any) -> Any:
            fn_obj = self._resolve_callable(fn)
            return fn_obj(*to_list(arglist))

        g.update(
            {
                "+": _plus,
                "-": _minus,
                "*": _mul,
                "/": _div,
                "1+": lambda x: x + 1,
                "1-": lambda x: x - 1,
                "=": lambda a, b: True if a == b else None,
                "/=": lambda a, b: True if a != b else None,
                "<": lambda a, b: True if a < b else None,
                "<=": lambda a, b: True if a <= b else None,
                ">": lambda a, b: True if a > b else None,
                ">=": lambda a, b: True if a >= b else None,
                "ABS": abs,
                "SQRT": math.sqrt,
                "EXPT": lambda b, e: b**e,
                "EXP": math.exp,
                "LOG": math.log,
                "SIN": math.sin,
                "COS": math.cos,
                "ATAN": _atan,
                "REM": lambda a, b: math.fmod(a, b) if isinstance(a, float) or isinstance(b, float) else a % b,
                "FIX": lambda x: int(x),
                "FLOAT": float,
                "MAX": max,
                "MIN": min,
                "CAR": _car,
                "CDR": _cdr,
                "CADR": lambda x: _car(_cdr(x)),
                "CADDR": lambda x: _car(_cdr(_cdr(x))),
                "CADDDR": lambda x: _car(_cdr(_cdr(_cdr(x)))),
                "CONS": _cons,
                "LIST": lambda *args: list(args) if args else None,
                "APPEND": _append,
                "REVERSE": lambda x: list(reversed(to_list(x))) or None,
                "LENGTH": lambda x: len(to_list(x)),
                "NTH": lambda idx, x: to_list(x)[int(idx)] if 0 <= int(idx) < len(to_list(x)) else None,
                "LAST": lambda x: to_list(x)[-1] if to_list(x) else None,
                "ASSOC": _assoc,
                "MEMBER": _member,
                "NULL": lambda x: True if (x is None or x == []) else None,
                "NOT": lambda x: True if not is_truthy(x) else None,
                "NUMBERP": lambda x: True if (isinstance(x, (int, float)) and not isinstance(x, bool)) else None,
                "LISTP": lambda x: True if (x is None or isinstance(x, (list, DottedPair))) else None,
                "TYPE": _type,
                "STRLEN": lambda s: len(s),
                "SUBSTR": _substr,
                "STRCAT": lambda *args: "".join(args),
                "STRCASE": lambda s, low=None: s.lower() if is_truthy(low) else s.upper(),
                "ASCII": lambda s: ord(s[0]) if s else 0,
                "CHR": lambda n: chr(int(n)),
                "ITOA": lambda n: str(int(n)),
                "ATOI": _atoi,
                "ATOF": _atof,
                "RTOS": _rtos,
                "WCMATCH": lambda s, pat: True if fnmatch.fnmatch(s, pat) else None,
                "DISTANCE": _distance,
                "ANGLE": _angle,
                "POLAR": _polar,
                "INTERS": _inters,
                "MAPCAR": _mapcar,
                "APPLY": _apply,
                "GETVAR": lambda k: self.sysvars.get(k.upper()),
                "SETVAR": lambda k, v: self.sysvars.__setitem__(k.upper(), v) or v,
                "PRINC": lambda *args: args[0] if args else None,
                "REGAPP": lambda name: name,
                "FINDFILE": lambda p: p if (isinstance(p, str) and os.path.isfile(p)) else None,
                "OPEN": lambda p, mode="r": open(p, mode, encoding="utf-8") if (mode != "r" or os.path.isfile(p)) else None,
                "READ-LINE": lambda f: (None if f is None else (lambda ln: None if ln == "" else ln.rstrip("\r\n"))(f.readline())),
                "WRITE-LINE": lambda s, f=None: (f.write(str(s) + "\n") if f is not None else None) or str(s),
                "CLOSE": lambda f: (f.close() if f is not None else None),
            }
        )

    def _make_lambda(self, raw_params: list[Any], body: list[Any]) -> Any:
        params: list[str] = []
        loc_names: list[str] = []
        in_locals = False
        for p in raw_params:
            assert isinstance(p, Sym)
            if p.name == "/":
                in_locals = True
            elif in_locals:
                loc_names.append(p.name)
            else:
                params.append(p.name)

        def lam_fn(*args: Any, _params=params, _locs=loc_names, _body=body) -> Any:
            scope: dict[str, Any] = {}
            for pname, arg in zip(_params, args):
                scope[pname] = arg
            for pname in _params[len(args) :]:
                scope[pname] = None
            for lname in _locs:
                scope[lname] = None
            out = None
            for sub in _body:
                out = self.eval(sub, scope)
            return out

        return lam_fn

    def _resolve_callable(self, fn: Any) -> Any:
        if isinstance(fn, Sym):
            if fn.name in self.funcs:
                return self.funcs[fn.name]
            raise NameError(f"Undefined function: {fn.name}")
        if isinstance(fn, list) and len(fn) >= 2 and isinstance(fn[0], Sym) and fn[0].name == "LAMBDA":
            raw_params = fn[1] if isinstance(fn[1], list) else []
            return self._make_lambda(raw_params, fn[2:])
        if callable(fn):
            return fn
        raise TypeError(f"Not callable: {fn!r}")

    def eval(self, expr: Any, locals_map: dict[str, Any] | None = None) -> Any:
        if expr is None or isinstance(expr, (bool, int, float, str, DottedPair)):
            return expr
        if isinstance(expr, Sym):
            if locals_map is not None and expr.name in locals_map:
                return locals_map[expr.name]
            return self.globals.get(expr.name, None)
        if not isinstance(expr, list):
            return expr
        if not expr:
            return None

        head = expr[0]
        if isinstance(head, Sym):
            op = head.name
            if op == "QUOTE":
                return expr[1]
            if op == "SETQ":
                val = None
                for k in range(1, len(expr), 2):
                    sym = expr[k]
                    assert isinstance(sym, Sym)
                    val = self.eval(expr[k + 1], locals_map)
                    if locals_map is not None and sym.name in locals_map:
                        locals_map[sym.name] = val
                    else:
                        self.globals[sym.name] = val
                return val
            if op == "IF":
                cond_val = self.eval(expr[1], locals_map)
                if is_truthy(cond_val):
                    return self.eval(expr[2], locals_map)
                return self.eval(expr[3], locals_map) if len(expr) > 3 else None
            if op == "PROGN":
                res = None
                for sub in expr[1:]:
                    res = self.eval(sub, locals_map)
                return res
            if op == "COND":
                for clause in expr[1:]:
                    test_val = self.eval(clause[0], locals_map)
                    if is_truthy(test_val):
                        res = test_val
                        for sub in clause[1:]:
                            res = self.eval(sub, locals_map)
                        return res
                return None
            if op == "AND":
                res: Any = True
                for sub in expr[1:]:
                    res = self.eval(sub, locals_map)
                    if not is_truthy(res):
                        return None
                return res
            if op == "OR":
                for sub in expr[1:]:
                    res = self.eval(sub, locals_map)
                    if is_truthy(res):
                        return res
                return None
            if op == "WHILE":
                res = None
                guard = 0
                while is_truthy(self.eval(expr[1], locals_map)):
                    guard += 1
                    if guard > 50000:
                        raise RuntimeError("Infinite loop guard triggered in WHILE")
                    for sub in expr[2:]:
                        res = self.eval(sub, locals_map)
                return res
            if op == "FOREACH":
                var_sym = expr[1]
                assert isinstance(var_sym, Sym)
                lst = to_list(self.eval(expr[2], locals_map))
                res = None
                child = dict(locals_map) if locals_map is not None else {}
                for item in lst:
                    child[var_sym.name] = item
                    for sub in expr[3:]:
                        res = self.eval(sub, child)
                if locals_map is not None:
                    for k in locals_map:
                        if k != var_sym.name and k in child:
                            locals_map[k] = child[k]
                return res
            if op == "DEFUN":
                fn_sym = expr[1]
                assert isinstance(fn_sym, Sym)
                raw_params = expr[2] if isinstance(expr[2], list) else []
                body = expr[3:]
                params: list[str] = []
                loc_names: list[str] = []
                in_locals = False
                for p in raw_params:
                    assert isinstance(p, Sym)
                    if p.name == "/":
                        in_locals = True
                    elif in_locals:
                        loc_names.append(p.name)
                    else:
                        params.append(p.name)

                def user_fn(*args: Any, _params=params, _locs=loc_names, _body=body) -> Any:
                    scope: dict[str, Any] = {}
                    for pname, arg in zip(_params, args):
                        scope[pname] = arg
                    for pname in _params[len(args) :]:
                        scope[pname] = None
                    for lname in _locs:
                        scope[lname] = None
                    out = None
                    for sub in _body:
                        out = self.eval(sub, scope)
                    return out

                self.funcs[fn_sym.name] = user_fn
                return fn_sym

            fn_obj = self._resolve_callable(head)
            evaled_args = [self.eval(a, locals_map) for a in expr[1:]]
            return fn_obj(*evaled_args)

        raise TypeError(f"Unsupported head expression: {head!r}")

    def load_file(self, path: str) -> None:
        with open(path, "r", encoding="utf-8") as f:
            code = f.read()
        for form in parse_all(code):
            self.eval(form)

    def run(self, code: str) -> Any:
        out = None
        for form in parse_all(code):
            out = self.eval(form)
        return out
