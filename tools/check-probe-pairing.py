#!/usr/bin/env python3
"""Statická kontrola párování sondy CPU (`Probe.d_begin`/`d_end`, `Probe.begin`/`end`).

Použití (neinstaluje nic, nezapisuje, jen čte):

    python -I tools/check-probe-pairing.py <kořen-stromu> [soubor.gd ...]

Bez souborů projde <kořen>/scripts a <kořen>/experiments. Pro každou funkci
prochází řídicí tok (if/elif/else, match, for/while, break/continue, return,
implicitní konec funkce) a sleduje hloubku sdíleného zásobníku sondy. Běží ve
třech režimech: obě sondy zapnuty, jen hrubá (`enabled`), jen podrobná
(`detail_enabled`). Větve podmíněné jen `Probe.enabled`/`Probe.detail_enabled`
se řídí režimem; ostatní podmínky se berou jako libovolné (obě větve možné),
takže nález u nich je třeba ověřit ručně.

Hlášené druhy nálezů:
  end-bez-begin          end na některé cestě, kde není otevřený rámec funkce
                         (uzavře rámec volajícího, pokud je zásobník neprázdný)
  exit-hloubka           návrat/konec funkce s hloubkou různou od 0
  smycka-meni-hloubku    tělo smyčky na některé iteraci nechá rozpracovaný rámec
  break-v-rozpracovanem-ramci  break/continue s otevřeným rámcem
  await-v-ramci         čekání uprostřed rámce (rámec přežije snímek)
  lambda-s-sondou       sonda uvnitř lambda (analýza ji nesleduje)
  sonda-v-podmince      sonda v hlavičce if/for/while/match
  neznamy-blok, parse   konstrukce, kterou parser nezvládl (nutná ruční kontrola)

Ukončení: 0 bez nálezů, 1 s nálezy, 2 chyba použití.
"""

import re
import sys
from collections import Counter
from pathlib import Path

PROBE_CALL = re.compile(r'\bProbe\.(d_begin|d_end|begin|end)\s*\(')
BLOCK_KW = ('if', 'elif', 'else', 'for', 'while', 'match')
FUNC_DEF = re.compile(r'^(?:static\s+)?func\s+(\w+)')
MODES = (
    ('zapnuto-vse', True, True),    # (hrubá sonda, podrobná sonda)
    ('jen-hruba', True, False),
    ('jen-podrobna', False, True),
)


class ParseError(Exception):
    pass


def code_part(raw):
    """Kód řádku bez komentáře; obsah řetězců nahradí mezerami, aby se v něm nic nehledalo."""
    out = []
    quote = None
    i = 0
    while i < len(raw):
        c = raw[i]
        if quote:
            if c == '\\':
                out.append('  ')
                i += 2
                continue
            if c == quote:
                quote = None
                out.append(c)
            else:
                out.append(' ')
        elif c in '"\'':
            quote = c
            out.append(c)
        elif c == '#':
            break
        else:
            out.append(c)
        i += 1
    return ''.join(out)


def indent_of(raw):
    stripped = raw.lstrip(' \t')
    lead = raw[:len(raw) - len(stripped)]
    if '\t' in lead:
        return lead.count('\t')
    return len(lead) // 4


def bracket_delta(code):
    opens = sum(code.count(c) for c in '([{')
    closes = sum(code.count(c) for c in ')]}')
    return opens - closes


def logical_lines(text):
    """Seznam (řádek, odsazení, kód); spojuje řádky v závorkách a s pokračovacím `\\`."""
    out = []
    cur = None
    depth = 0
    for ln, raw in enumerate(text.split('\n'), 1):
        raw = raw.rstrip('\r')
        code = code_part(raw)
        if cur is None:
            if not code.strip():
                continue
            cur = [ln, indent_of(raw), '']
            depth = 0
        cont = code.rstrip()
        cur[2] = (cur[2] + ' ' + code.strip()).strip()
        depth += bracket_delta(code)
        if depth > 0 or cont.endswith('\\'):
            if cont.endswith('\\'):
                cur[2] = cur[2][:-1].rstrip()
            continue
        out.append((cur[0], cur[1], cur[2]))
        cur = None
    if cur is not None:
        out.append((cur[0], cur[1], cur[2]))
    return out


def first_word(code):
    m = re.match(r'\s*([A-Za-z_]\w*)', code)
    return m.group(1) if m else ''


def header_colon(code):
    """Index dvojtečky ukončující hlavičku (mimo závorky)."""
    depth = 0
    for k, c in enumerate(code):
        if c in '([{':
            depth += 1
        elif c in ')]}':
            depth -= 1
        elif c == ':' and depth == 0:
            return k
    return None


def cond_text(head):
    """Podmínka z hlavičky `if x` / `elif x`; None pro `else`."""
    w = first_word(head)
    if w == 'else':
        return None
    return head[len(w):].strip()


def parse_block(lines, i, ind, in_match=False):
    nodes = []
    while i < len(lines):
        ln, lind, _ = lines[i]
        if lind < ind:
            break
        if lind > ind:
            raise ParseError(f'řádek {ln}: neočekávané odsazení')
        node, i = parse_stmt(lines, i, ind, in_match)
        nodes.append(node)
    return nodes, i


def parse_body(lines, i, ind, child_in_match=False):
    """Tělo hlavičky: řádky s větším odsazením od `ind` začínající na lines[i]."""
    if i < len(lines) and lines[i][1] > ind:
        return parse_block(lines, i, lines[i][1], child_in_match)
    return [], i


def parse_header_body(lines, i, ind, code, col, ln, child_in_match=False):
    """Vrátí (head, body, další_index) pro hlavičku s dvojtečkou na řádku i."""
    head = code[:col].strip()
    inline = code[col + 1:].strip()
    if inline:
        return head, [('simple', ln, inline)], i + 1
    body, j = parse_body(lines, i + 1, ind, child_in_match)
    return head, body, j


def parse_stmt(lines, i, ind, in_match=False):
    ln, _, code = lines[i]
    col = header_colon(code)
    kw = first_word(code)

    if in_match and col is not None:
        head, body, j = parse_header_body(lines, i, ind, code, col, ln)
        return ('case', ln, head, body), j

    if kw in BLOCK_KW and col is not None:
        if kw == 'if':
            head, body, j = parse_header_body(lines, i, ind, code, col, ln)
            branches = [(cond_text(head), body)]
            while j < len(lines) and lines[j][1] == ind and first_word(lines[j][2]) in ('elif', 'else'):
                lnb, _, cb = lines[j]
                cc = header_colon(cb)
                if cc is None:
                    raise ParseError(f'řádek {lnb}: elif/else bez dvojtečky')
                hb, bb, j = parse_header_body(lines, j, ind, cb, cc, lnb)
                branches.append((cond_text(hb), bb))
            return ('if', ln, branches), j
        if kw in ('for', 'while'):
            head, body, j = parse_header_body(lines, i, ind, code, col, ln)
            return ('loop', ln, head, body), j
        if kw == 'match':
            head, cases, j = parse_header_body(lines, i, ind, code, col, ln, child_in_match=True)
            return ('match', ln, head, cases), j
        # elif/else bez předchozího if: chyba zápisu
        raise ParseError(f'řádek {ln}: {kw} bez if')

    if re.search(r'\bfunc\b', code) and code.rstrip().endswith(':'):
        j = i + 1
        children = []
        while j < len(lines) and lines[j][1] > ind:
            children.append(lines[j][2])
            j += 1
        return ('opaque', ln, code, children), j

    if col is not None and code.rstrip().endswith(':') and kw not in BLOCK_KW:
        j = i + 1
        children = []
        while j < len(lines) and lines[j][1] > ind:
            children.append(lines[j][2])
            j += 1
        return ('opaque', ln, code, children, 'neznamy-blok'), j

    return ('simple', ln, code), i + 1


def cond_value(cond, coarse_on, detail_on):
    """True/False, když podmínka závisí jen na Probe.enabled / Probe.detail_enabled; jinak None."""
    if cond is None:
        return True
    expr = cond.strip()
    if not re.search(r'\bProbe\.(enabled|detail_enabled)\b', expr):
        return None
    expr = re.sub(r'\bProbe\.detail_enabled\b', 'D', expr)
    expr = re.sub(r'\bProbe\.enabled\b', 'E', expr)
    if re.search(r'[=<>]', expr):
        return None
    expr = expr.replace('!', ' not ')
    tokens = re.findall(r'\w+|[()]', expr)
    if any(t not in ('D', 'E', 'not', 'and', 'or', '(', ')') for t in tokens):
        return None
    try:
        return bool(eval(expr, {'__builtins__': {}}, {'D': detail_on, 'E': coarse_on}))
    except Exception:
        return None


class Flow:
    def __init__(self, coarse_on, detail_on):
        self.coarse_on = coarse_on
        self.detail_on = detail_on
        self.issues = []
        self.returns = []
        self.loops = []

    def issue(self, ln, kind, text):
        self.issues.append((ln, kind, text))

    def run(self, nodes, states):
        for node in nodes:
            if not states:
                break
            states = self.step(node, states)
        return frozenset(states)

    def step(self, node, states):
        kind = node[0]
        if kind == 'simple':
            return self.simple(node[1], node[2], states)
        if kind == 'if':
            return self.branch(node[2], states)
        if kind == 'match':
            return self.match(node[2], node[3], states)
        if kind == 'loop':
            return self.loop(node[1], node[3], states)
        if kind == 'opaque':
            self.opaque(node)
            return states
        if kind == 'case':
            return self.run(node[3], states)
        return states

    def probe(self, ln, name, states):
        detail = name.startswith('d_')
        gate = self.detail_on if detail else self.coarse_on
        if not gate:
            return states
        if 'begin' in name:
            return frozenset(d + 1 for d in states)
        if any(d < 1 for d in states):
            self.issue(ln, 'end-bez-begin',
                       f'{name}() na cestě bez otevřeného rámce funkce (hloubka před ním {sorted(states)}); '
                       'uzavře rámec volajícího, je-li zásobník neprázdný')
        return frozenset(d - 1 for d in states)

    def simple(self, ln, code, states):
        for seg in code.split(';'):
            seg = seg.strip()
            if not seg:
                continue
            for m in PROBE_CALL.finditer(seg):
                states = self.probe(ln, m.group(1), states)
            if re.search(r'\bawait\b', seg) and any(d > 0 for d in states):
                self.issue(ln, 'await-v-ramci',
                           f'čekání uprostřed rámce (hloubka {sorted(states)}); rámec přežije snímek')
            word = first_word(seg)
            if word == 'return':
                self.returns.append((ln, states))
                return frozenset()
            if word in ('break', 'continue'):
                if self.loops:
                    self.loops[-1][word].update(states)
                return frozenset()
        return states

    def branch(self, branches, states):
        out = set()
        has_else = False
        for cond, body in branches:
            if cond is None:
                has_else = True
            v = cond_value(cond, self.coarse_on, self.detail_on)
            if v is False:
                continue
            out |= self.run(body, states)
            if v is True:
                return frozenset(out)
        if not has_else:
            out |= states
        return frozenset(out)

    def match(self, head, cases, states):
        out = set()
        catch_all = False
        for case in cases:
            pat = case[2].strip()
            if pat == '_' or re.fullmatch(r'var\s+\w+', pat):
                catch_all = True
            out |= self.run(case[3], states)
        if not catch_all:
            out |= states
        return frozenset(out)

    def loop(self, ln, body, states):
        ctx = {'break': set(), 'continue': set()}
        self.loops.append(ctx)
        after = self.run(body, states)
        self.loops.pop()
        iter_end = set(after) | ctx['continue']
        if any(d not in states for d in iter_end):
            self.issue(ln, 'smycka-meni-hloubku',
                       f'tělo smyčky mění hloubku (konec iterace {sorted(iter_end)}, vstup {sorted(states)})')
        if any(d not in states for d in ctx['break']):
            self.issue(ln, 'break-v-rozpracovanem-ramci',
                       f'break/continue smyčky s hloubkou {sorted(ctx["break"])} (vstup {sorted(states)})')
        return frozenset(set(states) | ctx['break'] | iter_end)

    def opaque(self, node):
        ln, code, children = node[1], node[2], node[3]
        if len(node) > 4:
            self.issue(ln, 'neznamy-blok', 'neznámý blok s dvojtečkou; ověřit ručně')
        for c in [code] + children:
            if PROBE_CALL.search(c):
                self.issue(ln, 'lambda-s-sondou',
                           'sonda uvnitř lambda nebo neznámého bloku; analýza ji nesleduje')
                break


def analyze_body(nodes, coarse_on, detail_on, last_ln):
    flow = Flow(coarse_on, detail_on)
    end_states = flow.run(nodes, frozenset({0}))
    exits = list(flow.returns)
    if end_states:
        exits.append((last_ln, end_states))
    for ln, st in exits:
        if any(d != 0 for d in st):
            flow.issue(ln, 'exit-hloubka', f'návrat s hloubkou {sorted(st)} (musí být 0)')
    return flow.issues


def scan_file(path):
    text = path.read_text(encoding='utf-8', errors='replace')
    lines = logical_lines(text)
    file_counts = Counter(m.group(1) for _, _, c in lines for m in PROBE_CALL.finditer(c))
    funcs = []
    for idx, (ln, ind, code) in enumerate(lines):
        if ind != 0:
            continue
        m = FUNC_DEF.match(code)
        if not m:
            continue
        j = idx + 1
        k = j
        while k < len(lines) and lines[k][1] > 0:
            k += 1
        body = lines[j:k]
        counts = Counter(mm.group(1) for _, _, c in body for mm in PROBE_CALL.finditer(c))
        rec = {'name': m.group(1), 'line': ln, 'counts': counts, 'issues': {}, 'error': None}
        if counts:
            last_ln = body[-1][0] if body else ln
            try:
                nodes, _ = parse_block(body, 0, body[0][1]) if body else ([], 0)
            except ParseError as e:
                rec['error'] = str(e)
                nodes = None
            if nodes is not None:
                for mode, coarse_on, detail_on in MODES:
                    for ln_i, kind, text in analyze_body(nodes, coarse_on, detail_on, last_ln):
                        key = (ln_i, kind, text)
                        rec['issues'].setdefault(key, []).append(mode)
        funcs.append(rec)
    return file_counts, funcs


def relpath(path, root):
    try:
        return path.relative_to(root).as_posix()
    except ValueError:
        return path.as_posix()


def collect_files(root, explicit):
    if explicit:
        return [Path(p) for p in explicit]
    files = []
    for sub in ('scripts', 'experiments'):
        base = root / sub
        if base.is_dir():
            files.extend(sorted(base.rglob('*.gd')))
    return [f for f in files if 'Probe.' in f.read_text(encoding='utf-8', errors='replace')]


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    root = Path(argv[1]).resolve()
    files = collect_files(root, argv[2:])
    total_issues = 0
    print(f'Kořen: {root}')
    print(f'Soubory se sondou: {len(files)}')
    print()
    summary = []
    for path in files:
        file_counts, funcs = scan_file(path)
        rel = relpath(path, root)
        nb = sum(file_counts[k] for k in ('d_begin', 'begin'))
        ne = sum(file_counts[k] for k in ('d_end', 'end'))
        summary.append((rel, file_counts, nb, ne))
        for rec in funcs:
            if not rec['counts']:
                continue
            c = rec['counts']
            cb = c['d_begin'] + c['begin']
            ce = c['d_end'] + c['end']
            if rec['error']:
                total_issues += 1
                print(f"{rel}:{rec['line']} {rec['name']} begin={cb} end={ce}  PARSE: {rec['error']}")
                continue
            if not rec['issues'] and cb == ce:
                continue
            print(f"{rel}:{rec['line']} {rec['name']} begin={cb} end={ce}")
            if cb != ce and not rec['issues']:
                print(f"    nesoulad počtu bez nálezu toku (ověřit): begin={cb} end={ce}")
                total_issues += 1
            for (ln_i, kind, text), modes in sorted(rec['issues'].items()):
                total_issues += 1
                print(f"    {rel}:{ln_i} [{kind}] ({', '.join(modes)}) {text}")
    print()

    print('Souhrn (počty volání v souboru, d_* i hrubé):')
    for rel, fc, nb, ne in summary:
        flag = '' if nb == ne else '  <-- nesoulad'
        print(f'  {rel}: begin={nb} end={ne}{flag}')
    print()
    print(f'Nálezů celkem: {total_issues}')
    return 1 if total_issues else 0


if __name__ == '__main__':
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
    sys.exit(main(sys.argv))
